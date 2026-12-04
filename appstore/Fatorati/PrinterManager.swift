import Foundation
import CoreBluetooth
import UIKit

// Cat Printer (GB01/GB02/GB03/GT01/MX...) over BLE: service AE30 (some models
// AF30), write characteristic AE01, notifications on AE02. Same logic as the
// iPad 4 build and the Android app.

struct FoundDevice: Identifiable, Equatable {
    let id: String
    var name: String
    var rssi: Int
    var likely: Bool
}

enum PrinterState { case none, connecting, connected }

final class PrinterManager: NSObject, ObservableObject {
    @Published private(set) var state: PrinterState = .none
    @Published private(set) var name = ""
    @Published private(set) var currentId = ""
    @Published private(set) var bluetoothOn = false
    @Published private(set) var scanning = false
    @Published private(set) var devices: [FoundDevice] = []
    @Published private(set) var diagText = ""     // what the printer broadcasts / exposes (to look for a MAC or serial number)
    private var advInfo: [String: String] = [:]

    // set by AppModel
    var onEvent: ((_ code: String, _ extra: [String: String]) -> Void)?
    var onProgress: ((Int) -> Void)?
    var lastId: (() -> String?)?
    var setLastId: ((String?) -> Void)?

    private var central: CBCentralManager?
    private var peripherals: [String: CBPeripheral] = [:]
    private var peripheral: CBPeripheral?
    private var writeChar: CBCharacteristic?
    private var pending: Data?
    private var printDone: ((Bool, String) -> Void)?
    private var offset = 0
    private var sending = false
    private var scanToken = 0
    private var scanCallbacks = 0
    private var wantScan = false
    private var connectWhenReady: String?

    private static let services = [CBUUID(string: "AE30"), CBUUID(string: "AF30")]
    private static let writeUUID = CBUUID(string: "AE01")

    /// Bluetooth is only switched on (and permission asked) when it is needed:
    /// the first search, or at launch when a printer was used before.
    func start() {
        if lastId?() != nil { ensureCentral() }
    }

    private func ensureCentral() {
        if central == nil { central = CBCentralManager(delegate: self, queue: nil) }
    }

    private func event(_ code: String, _ extra: [String: String] = [:]) {
        onEvent?(code, extra)
    }

    private func refreshState() {
        if let p = peripheral {
            state = (p.state == .connected && writeChar != nil) ? .connected : .connecting
            currentId = p.identifier.uuidString
        } else {
            state = .none
            currentId = ""
        }
        bluetoothOn = central?.state == .poweredOn
    }

    private func ready() -> Bool {
        guard let c = central else { return false }
        switch c.state {
        case .poweredOn: return true
        case .unsupported: event("bt_unsupported")
        case .unauthorized: event("bt_unauthorized")
        case .unknown, .resetting: event("bt_init")
        default: event("bt_off")
        }
        return false
    }

    private func finish(_ ok: Bool, _ code: String) {
        let cb = printDone
        printDone = nil
        pending = nil
        sending = false
        cb?(ok, code)
    }

    // MARK: search

    func startScan() {
        ensureCentral()
        guard let c = central else { return }
        if c.state == .unknown || c.state == .resetting {   // first use: wait for the permission answer
            wantScan = true
            scanning = true
            return
        }
        guard ready() else { scanning = false; return }
        if scanning { c.stopScan() }
        scanning = true
        scanCallbacks = 0
        devices = []
        peripherals = [:]
        if let p = peripheral { peripherals[p.identifier.uuidString] = p }
        event("scanning")

        // A printer already connected to this device stops advertising.
        for p in c.retrieveConnectedPeripherals(withServices: PrinterManager.services) {
            report(p, name: p.name, rssi: -50, likely: true)
        }
        c.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        scanToken += 1
        let token = scanToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            guard let s = self, s.scanning, s.scanToken == token else { return }
            c.stopScan()
            c.scanForPeripherals(withServices: PrinterManager.services, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 16) { [weak self] in
            guard let s = self, s.scanning, s.scanToken == token else { return }
            s.stopScan()
            if s.devices.isEmpty { s.event("scan_none") } else { s.event("scan_done", ["count": "\(s.devices.count)"]) }
            s.event("diag", ["text": "Bluetooth: \(s.scanCallbacks) signals, \(s.devices.count) devices, iOS \(UIDevice.current.systemVersion)"])
        }
    }

    func stopScan() {
        if scanning { central?.stopScan() }
        scanning = false
        wantScan = false
    }

    private func report(_ p: CBPeripheral, name: String?, rssi: Int, likely: Bool) {
        let pid = p.identifier.uuidString
        peripherals[pid] = p
        let n = name ?? ""
        let r = (rssi == 127 || rssi == 0) ? -100 : rssi
        if let i = devices.firstIndex(where: { $0.id == pid }) {
            if !n.isEmpty && devices[i].name.isEmpty { devices[i].name = n }
            if likely { devices[i].likely = true }
            return
        }
        devices.append(FoundDevice(id: pid, name: n, rssi: r, likely: likely))
    }

    private func hex(_ d: Data) -> String { d.map { String(format: "%02X", $0) }.joined(separator: " ") }

    private func describe(_ adv: [String: Any], name: String?) -> String {
        var out = "name: \(name ?? "-")\n"
        if let m = adv[CBAdvertisementDataManufacturerDataKey] as? Data { out += "manufacturer data: \(hex(m))\n" }
        if let u = adv[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] { out += "services: \(u.map { $0.uuidString }.joined(separator: ", "))\n" }
        if let sd = adv[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data] {
            for (k, v) in sd { out += "service data \(k.uuidString): \(hex(v))\n" }
        }
        if let tx = adv[CBAdvertisementDataTxPowerLevelKey] { out += "tx power: \(tx)\n" }
        return out
    }

    private func looksLikeCatPrinter(_ name: String?, _ adv: [String: Any]) -> Bool {
        if let uuids = adv[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID],
           uuids.contains(where: { PrinterManager.services.contains($0) }) { return true }
        guard let n = name?.uppercased(), !n.isEmpty else { return false }
        return ["GT", "GB", "MX", "PRINT", "CAT", "LABEL", "THERMAL"].contains { n.contains($0) }
    }

    // MARK: connection

    func connect(_ pid: String) {
        ensureCentral()
        guard let c = central else { return }
        if c.state == .unknown || c.state == .resetting { connectWhenReady = pid; return }
        guard ready() else { return }
        var p = peripherals[pid]
        if p == nil, let uuid = UUID(uuidString: pid) {
            p = c.retrievePeripherals(withIdentifiers: [uuid]).first
        }
        guard let target = p else {
            event("not_found")
            if pending != nil { finish(false, "not_found") }
            return
        }
        if let old = peripheral, old != target { c.cancelPeripheralConnection(old) }
        stopScan()
        peripheral = target
        target.delegate = self
        writeChar = nil
        name = (target.name?.isEmpty == false) ? target.name! : "Printer"
        event("connecting", ["name": name])
        refreshState()
        c.connect(target, options: nil)

        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
            guard let s = self, s.peripheral == target, s.writeChar == nil else { return }
            c.cancelPeripheralConnection(target)
            s.peripheral = nil
            if s.pending != nil { s.finish(false, "connect_timeout") }
            s.event("connect_timeout")
            s.refreshState()
        }
    }

    func disconnect() {
        if let p = peripheral { central?.cancelPeripheralConnection(p) }
        peripheral = nil
        writeChar = nil
        if pending != nil { finish(false, "print_lost") }
        setLastId?(nil)
        event("disconnected")
        refreshState()
    }

    // MARK: printing (paced like the Android app: 4 × 20 bytes every 20 ms)

    var isBusy: Bool { sending || pending != nil }

    func print(_ data: Data, done: @escaping (Bool, String) -> Void) {
        if isBusy { done(false, "busy"); return }
        if data.isEmpty { done(false, "bad_data"); return }
        pending = data
        printDone = done
        if let p = peripheral, writeChar != nil, p.state == .connected { beginSending(); return }
        if peripheral != nil { return }                  // connecting now: prints once ready
        if let last = lastId?() { connect(last); return }
        finish(false, "no_printer")
    }

    private func beginSending() {
        guard pending != nil, !sending else { return }
        sending = true
        offset = 0
        event("sending")
        sendNext()
    }

    private func sendNext() {
        guard sending else { return }
        guard let p = peripheral, let ch = writeChar, let data = pending else { finish(false, "print_lost"); return }
        let chunk = 20, perTick = 4
        var i = 0
        while i < perTick && offset < data.count {
            let n = min(chunk, data.count - offset)
            p.writeValue(data.subdata(in: offset..<(offset + n)), for: ch, type: .withoutResponse)
            offset += n
            i += 1
        }
        if offset < data.count {
            if offset % 1600 < chunk * perTick { onProgress?(offset * 100 / data.count) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [weak self] in self?.sendNext() }
        } else {
            finish(true, "printed")
        }
    }
}

extension PrinterManager: CBCentralManagerDelegate, CBPeripheralDelegate {
    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        if c.state == .poweredOn {
            event("bt_ready")
            if wantScan { wantScan = false; scanning = false; startScan() }
            if let pid = connectWhenReady { connectWhenReady = nil; connect(pid) }
            else if peripheral == nil, let last = lastId?() { connect(last) }
        } else if c.state != .unknown && c.state != .resetting {
            scanning = false
            peripheral = nil
            writeChar = nil
            if pending != nil { finish(false, "print_lost") }
            switch c.state {
            case .poweredOff: event("bt_off")
            case .unauthorized: event("bt_unauthorized")
            case .unsupported: event("bt_unsupported")
            default: break
            }
            wantScan = false
        }
        refreshState()
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData adv: [String: Any], rssi RSSI: NSNumber) {
        scanCallbacks += 1
        let n = (adv[CBAdvertisementDataLocalNameKey] as? String) ?? p.name
        let pid = p.identifier.uuidString
        if looksLikeCatPrinter(n, adv) { advInfo[pid] = describe(adv, name: n) }
        if let d = devices.first(where: { $0.id == pid }), !(d.name.isEmpty && n?.isEmpty == false) { return }
        report(p, name: n, rssi: RSSI.intValue, likely: looksLikeCatPrinter(n, adv))
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        guard p == peripheral else { return }
        p.discoverServices(nil)
    }

    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        guard p == peripheral else { return }
        peripheral = nil
        writeChar = nil
        if pending != nil { finish(false, "connect_fail") }
        event("connect_fail")
        refreshState()
    }

    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        guard p == peripheral else { return }
        let wasSending = sending || pending != nil
        writeChar = nil
        peripheral = nil
        if wasSending { finish(false, "print_lost") }
        event("connection_lost")
        refreshState()
    }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        let found = (p.services ?? []).filter { PrinterManager.services.contains($0.uuid) }
        diagText = "id: \(p.identifier.uuidString)\n" + (advInfo[p.identifier.uuidString] ?? "") +
            "gatt services: \((p.services ?? []).map { $0.uuid.uuidString }.joined(separator: ", "))\n"
        if found.isEmpty {
            central?.cancelPeripheralConnection(p)
            peripheral = nil
            if pending != nil { finish(false, "not_printer") }
            event("not_printer")
            refreshState()
            return
        }
        for s in p.services ?? [] { p.discoverCharacteristics(nil, for: s) }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        if !PrinterManager.services.contains(service.uuid) {
            // other services (e.g. Device Information 180A): read what is readable for the diagnostics
            for ch in service.characteristics ?? [] where ch.properties.contains(.read) { p.readValue(for: ch) }
            return
        }
        for ch in service.characteristics ?? [] {
            if ch.uuid == PrinterManager.writeUUID { writeChar = ch }
            else if ch.properties.contains(.notify) { p.setNotifyValue(true, for: ch) }
        }
        guard writeChar != nil else { event("no_channel"); return }
        guard state != .connected else { return }    // AE30 and AF30 both found
        setLastId?(p.identifier.uuidString)
        event("connected", ["name": name])
        refreshState()
        if pending != nil { beginSending() }
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
        guard let d = ch.value, !PrinterManager.services.contains(ch.service?.uuid ?? CBUUID()) || ch.uuid != PrinterManager.writeUUID else { return }
        let text = String(data: d, encoding: .utf8)?.trimmingCharacters(in: .controlCharacters) ?? ""
        diagText += "\(ch.uuid.uuidString): \(hex(d))" + (text.isEmpty ? "" : "  \"\(text)\"") + "\n"
    }
}
