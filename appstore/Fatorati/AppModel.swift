import SwiftUI
import UIKit

final class AppModel: ObservableObject {
    @Published var s: SavedState { didSet { scheduleSave() } }
    @Published var toast: String?
    @Published var printing = false
    @Published var showPrinter = false

    let printer = PrinterManager()
    private var imageCache: [String: UIImage] = [:]
    private var saveWork: DispatchWorkItem?
    private var toastToken = 0
    private let ioQueue = DispatchQueue(label: "fatorati.save")

    static let orange = Color(red: 1, green: 0.596, blue: 0)
    static let green = Color(red: 0.133, green: 0.773, blue: 0.369)

    // MARK: files

    private static var docs: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    private static var stateURL: URL { docs.appendingPathComponent("fatorati.json") }
    private static var imagesDir: URL {
        let u = docs.appendingPathComponent("images", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    init() {
        if let d = try? Data(contentsOf: AppModel.stateURL), let st = try? JSONDecoder().decode(SavedState.self, from: d) {
            s = st
        } else {
            s = SavedState.firstLaunch
        }
        printer.lastId = { [weak self] in self?.s.lastPrinterId }
        printer.setLastId = { [weak self] id in self?.s.lastPrinterId = id }
        printer.onEvent = { [weak self] code, extra in self?.handleEvent(code, extra) }
        printer.onProgress = { [weak self] p in
            guard let self = self else { return }
            self.showToast(self.t("printing") + " \(p)%", seconds: 3)
        }
        printer.start()
    }

    private func scheduleSave() {
        saveWork?.cancel()
        let snapshot = s
        let w = DispatchWorkItem { [ioQueue] in
            ioQueue.async {
                if let d = try? JSONEncoder().encode(snapshot) { try? d.write(to: AppModel.stateURL, options: .atomic) }
            }
        }
        saveWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: w)
    }

    func image(_ name: String?) -> UIImage? {
        guard let n = name, !n.isEmpty else { return nil }
        if let i = imageCache[n] { return i }
        guard let i = UIImage(contentsOfFile: AppModel.imagesDir.appendingPathComponent(n).path) else { return nil }
        imageCache[n] = i
        return i
    }

    /// Stores a (resized) picture and returns its file name.
    func storeImage(_ img: UIImage?) -> String? {
        guard let img = img, let jpg = img.jpegData(compressionQuality: 0.8) else { return nil }
        let n = "img_\(uid()).jpg"
        try? jpg.write(to: AppModel.imagesDir.appendingPathComponent(n), options: .atomic)
        imageCache[n] = img
        return n
    }

    private func removeImage(_ name: String?) {
        guard let n = name, !n.isEmpty else { return }
        imageCache[n] = nil
        try? FileManager.default.removeItem(at: AppModel.imagesDir.appendingPathComponent(n))
    }

    // MARK: language & formatting

    var rtl: Bool { s.lang != "en" }

    func t(_ key: String, _ vars: [String: String] = [:]) -> String {
        let idx = ["ar", "en", "ku"].firstIndex(of: s.lang) ?? 0
        var out = STRINGS[key].map { $0.indices.contains(idx) ? $0[idx] : $0[0] } ?? key
        for (k, v) in vars { out = out.replacingOccurrences(of: "{\(k)}", with: v) }
        return out
    }

    private static let numFmt: NumberFormatter = {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.numberStyle = .decimal
        f.usesGroupingSeparator = true
        f.groupingSeparator = ","
        f.maximumFractionDigits = 2
        return f
    }()

    func num(_ n: Double) -> String { AppModel.numFmt.string(from: NSNumber(value: n)) ?? "\(n)" }
    func money(_ n: Double) -> String { num(n) + (s.settings.currency.isEmpty ? "" : " " + s.settings.currency) }

    /// Accepts Arabic-Indic / Persian digits and "," or "٫" as the decimal mark.
    static func parseNumber(_ text: String) -> Double? {
        var t = ""
        for ch in text.trimmingCharacters(in: .whitespaces) {
            if let v = "٠١٢٣٤٥٦٧٨٩".firstIndex(of: ch) { t.append(String("٠١٢٣٤٥٦٧٨٩".distance(from: "٠١٢٣٤٥٦٧٨٩".startIndex, to: v))) }
            else if let v = "۰۱۲۳۴۵۶۷۸۹".firstIndex(of: ch) { t.append(String("۰۱۲۳۴۵۶۷۸۹".distance(from: "۰۱۲۳۴۵۶۷۸۹".startIndex, to: v))) }
            else if ch == "٫" || ch == "," { t.append(".") }
            else { t.append(ch) }
        }
        return Double(t)
    }

    func uid() -> String { String(UUID().uuidString.prefix(12)).replacingOccurrences(of: "-", with: "").lowercased() }

    // MARK: toast & log

    func showToast(_ msg: String, seconds: Double = 2.6) {
        toastToken += 1
        let token = toastToken
        withAnimation(.easeOut(duration: 0.15)) { toast = msg }
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self = self, self.toastToken == token else { return }
            withAnimation { self.toast = nil }
        }
    }

    func addLog(_ icon: String, _ msg: String) {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm:ss"
        s.log.append(LogEntry(t: f.string(from: Date()), i: icon, m: msg))
        if s.log.count > 300 { s.log.removeFirst(s.log.count - 300) }
    }

    private static let icons: [String: String] = [
        "bt_ready": "🔵", "scanning": "🔍", "scan_done": "🔍", "connecting": "⏳", "connected": "✅", "printed": "🖨️",
        "sending": "📤", "disconnected": "⚪", "bt_off": "🛑", "bt_unauthorized": "🛑", "bt_init": "⏳", "bt_unsupported": "🛑",
        "scan_none": "⚠️", "connect_fail": "🛑", "connect_timeout": "🛑", "connection_lost": "🛑", "not_printer": "🛑",
        "no_channel": "🛑", "not_found": "⚠️", "print_lost": "🛑", "busy": "⚠️", "bad_data": "🛑", "no_printer": "⚠️"
    ]

    private func handleEvent(_ code: String, _ extra: [String: String]) {
        if code == "diag" { addLog("🔧", extra["text"] ?? ""); return }
        let msg = t("ev_" + code, ["name": extra["name"] ?? "", "count": extra["count"] ?? "0"])
        if msg != s.log.last?.m { addLog(AppModel.icons[code] ?? "ℹ️", msg) }
        if code != "bt_ready" && code != "sending" { showToast(msg) }
    }

    // MARK: sections & items

    func cat(_ id: String) -> Category? { s.cats.first { $0.id == id } }
    func itemCat(_ it: Item) -> String { cat(it.catId) != nil ? it.catId : "" }

    /// "General" first, then the sections in the order they were created.
    func groups(search: String = "", only: String? = nil, keepEmpty: Bool = false) -> [ItemGroup] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        var all = [Category(id: "", name: t("general"))] + s.cats
        if let o = only { all = all.filter { $0.id == o } }
        return all.compactMap { c in
            let items = s.items.filter { itemCat($0) == c.id && (q.isEmpty || $0.name.lowercased().contains(q)) }
            return (items.isEmpty && !keepEmpty) ? nil : ItemGroup(id: c.id, name: c.name, items: items)
        }
    }

    @discardableResult
    func newCat(_ name: String) -> Category? {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { showToast(t("enterCatName")); return nil }
        let c = Category(id: "c" + uid(), name: n)
        s.cats.append(c)
        return c
    }

    func renameCat(_ id: String, _ name: String) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, let i = s.cats.firstIndex(where: { $0.id == id }) else { return }
        s.cats[i].name = n
    }

    func deleteCat(_ id: String) {
        s.cats.removeAll { $0.id == id }
        for i in s.items.indices where s.items[i].catId == id { s.items[i].catId = "" }
    }

    func catCount(_ id: String) -> Int { s.items.filter { itemCat($0) == id }.count }

    @discardableResult
    func addItem(name: String, price: String, image: UIImage?, catId: String) -> Bool {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, let p = AppModel.parseNumber(price), p >= 0 else { showToast(t("enterNamePrice")); return false }
        s.items.append(Item(id: "i" + uid(), name: n, price: p, img: storeImage(image), catId: catId))
        return true
    }

    @discardableResult
    func updateItem(_ id: String, name: String, price: String, image: UIImage?, imageChanged: Bool, catId: String) -> Bool {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, let p = AppModel.parseNumber(price), p >= 0 else { showToast(t("enterNamePrice")); return false }
        guard let i = s.items.firstIndex(where: { $0.id == id }) else { return false }
        var it = s.items[i]
        it.name = n
        it.price = p
        it.catId = catId
        if imageChanged {
            removeImage(it.img)
            it.img = storeImage(image)
        }
        s.items[i] = it
        return true
    }

    func deleteItem(_ id: String) {
        if let it = s.items.first(where: { $0.id == id }) { removeImage(it.img) }
        s.items.removeAll { $0.id == id }
        s.cart.removeAll { $0.id == id }
    }

    func setLogo(_ img: UIImage?) {
        removeImage(s.settings.logo)
        s.settings.logo = storeImage(img)
    }

    // MARK: cart

    func qty(_ id: String) -> Int { s.cart.first { $0.id == id }?.qty ?? 0 }

    func addToCart(_ id: String) {
        if let i = s.cart.firstIndex(where: { $0.id == id }) { s.cart[i].qty += 1 }
        else { s.cart.append(CartEntry(id: id, qty: 1)) }
    }

    func changeQty(_ id: String, _ d: Int) {
        guard let i = s.cart.firstIndex(where: { $0.id == id }) else { return }
        s.cart[i].qty += d
        if s.cart[i].qty <= 0 { s.cart.remove(at: i) }
    }

    var cartLines: [CartLine] {
        s.cart.compactMap { c in
            guard let it = s.items.first(where: { $0.id == c.id }) else { return nil }
            return CartLine(id: it.id, name: it.name, price: it.price, qty: c.qty)
        }
    }

    var cartCount: Int { cartLines.reduce(0) { $0 + $1.qty } }
    var cartTotal: Double { cartLines.reduce(0) { $0 + $1.total } }

    // MARK: printing

    private func dateStr(_ fmt: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = fmt
        return f.string(from: Date())
    }

    private func headerBlocks(_ logo: UIImage?) -> [Block] {
        let st = s.settings, base = CGFloat(st.fontSize), bold = st.bold
        var b: [Block] = []
        if let l = logo { b.append(.image(l, width: round(120 * CGFloat(st.logoSize) / 100))) }
        if !st.shopName.isEmpty { b.append(.text(st.shopName, size: round(base * 1.35), bold: true, center: true)) }
        if !st.address.isEmpty { b.append(.text(st.address, size: round(base * 0.85), bold: bold, center: true)) }
        if !st.phone.isEmpty { b.append(.text(st.phone, size: round(base * 0.85), bold: bold, center: true)) }
        return b
    }

    private func footerBlocks() -> [Block] {
        let st = s.settings
        return [.line, .text(st.footer.isEmpty ? t("defaultFooter") : st.footer, size: round(CGFloat(st.fontSize) * 0.9), bold: st.bold, center: true)]
    }

    private func invoiceBlocks(_ logo: UIImage?) -> [Block] {
        let st = s.settings, base = CGFloat(st.fontSize), small = round(base * 0.85)
        var b = headerBlocks(logo)
        b.append(.line)
        b.append(.row(t("invoice") + " #\(s.invoiceNo)", dateStr("yyyy/MM/dd  HH:mm"), size: small, bold: st.bold))
        b.append(.line)
        for l in cartLines {
            b.append(.row(l.name, num(l.total), size: base, bold: st.bold))
            b.append(.text("\(l.qty) × " + num(l.price), size: small, bold: false, center: false))
            b.append(.space(4))
        }
        b.append(.line)
        b.append(.row(t("grandTotal"), money(cartTotal), size: round(base * 1.25), bold: true))
        return b + footerBlocks()
    }

    private func testBlocks(_ logo: UIImage?) -> [Block] {
        let st = s.settings, base = CGFloat(st.fontSize)
        var b = headerBlocks(logo)
        b.append(.line)
        b.append(.text(t("testLine"), size: base, bold: true, center: true))
        b.append(.row(t("sampleItem") + " 1", money(1000), size: base, bold: st.bold))
        b.append(.row(t("sampleItem") + " 2", money(2500), size: base, bold: st.bold))
        b.append(.text(dateStr("yyyy/MM/dd  HH:mm"), size: round(base * 0.85), bold: false, center: true))
        return b + footerBlocks()
    }

    static let companies: [(key: String, prefix: String, suffix: String)] = [
        ("zain", "*101#", "#"), ("asia", "*133*", "#"), ("korek", "*221*", "#")
    ]

    private func rechargeBlocks(_ company: String, _ code: String, _ amount: String) -> [Block] {
        guard let c = AppModel.companies.first(where: { $0.key == company }) else { return [] }
        var b: [Block] = [.space(12)]
        b.append(.text(t(c.key), size: 40, bold: true, center: true))
        b.append(.text(num(AppModel.parseNumber(amount) ?? 0), size: 36, bold: true, center: true))
        if !s.settings.shopName.isEmpty { b.append(.text(s.settings.shopName, size: 32, bold: true, center: true)) }
        b.append(.space(10))
        b.append(.text("DATE", size: 20, bold: true, center: true))
        b.append(.text(dateStr("yyyy-MM-dd HH:mm:ss"), size: 26, bold: true, center: true))
        b.append(.space(16))
        b.append(.text(t("secretNo"), size: 20, bold: true, center: true))
        b.append(.text(code, size: 28, bold: true, center: true))
        b.append(.space(12))
        b.append(.text(t("howToTop", ["p": c.prefix, "s": c.suffix]), size: 22, bold: true, center: true))
        b.append(.space(16))
        b.append(.qr(c.prefix + code + c.suffix, size: 250))
        b.append(.space(30))
        return b
    }

    private func send(_ make: @escaping (UIImage?) -> [Block], onSuccess: (() -> Void)? = nil) {
        if printing || printer.isBusy { showToast(t("ev_busy")); return }
        if printer.state == .none && s.lastPrinterId == nil {
            showToast(t("ev_no_printer"), seconds: 4)
            showPrinter = true
            return
        }
        printing = true
        showToast(t("preparing"))
        DispatchQueue.main.async { [self] in
            guard let r = Receipt.render(make(image(s.settings.logo)), rtl: rtl),
                  let data = CatProtocol.job(r.0, pictures: r.1, depth: s.settings.depth) else {
                printing = false
                showToast(t("ev_bad_data"), seconds: 4.5)
                return
            }
            printer.print(data) { [weak self] ok, code in
                guard let self = self else { return }
                self.printing = false
                let msg = self.t("ev_" + code)
                self.addLog(ok ? "🖨️" : "🛑", msg)
                self.showToast(msg, seconds: ok ? 2.6 : 4.5)
                if ok { onSuccess?() }
                if code == "no_printer" { self.showPrinter = true }
            }
        }
    }

    func printInvoice() {
        guard !cartLines.isEmpty else { showToast(t("cartIsEmpty")); return }
        send({ [unowned self] logo in self.invoiceBlocks(logo) }) { [weak self] in
            guard let self = self else { return }
            self.s.invoiceNo += 1
            self.s.cart = []
        }
    }

    func testPrint() { send({ [unowned self] logo in self.testBlocks(logo) }) }

    func printRecharge(code: String, amount: String, onSuccess: @escaping () -> Void) {
        let company = s.company
        send({ [unowned self] _ in self.rechargeBlocks(company, code, amount) }, onSuccess: onSuccess)
    }
}
