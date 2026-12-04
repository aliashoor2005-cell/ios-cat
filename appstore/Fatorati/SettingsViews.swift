import SwiftUI

struct InvoiceSettingsView: View {
    @EnvironmentObject var m: AppModel
    @State private var showPicker = false

    var body: some View {
        Form {
            Section(header: Text(m.t("shopDetails"))) {
                field("shopName", $m.s.settings.shopName)
                field("phone", $m.s.settings.phone).keyboardType(.phonePad)
                field("address", $m.s.settings.address)
                field("footer", $m.s.settings.footer)
            }

            Section(header: Text(m.t("logoFont"))) {
                HStack(spacing: 14) {
                    ZStack {
                        Color.white
                        if let l = m.image(m.s.settings.logo) { Image(uiImage: l).resizable().scaledToFit() }
                        else { Text("🍴").font(.system(size: 30)) }
                    }
                    .frame(width: 84, height: 84)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    VStack(alignment: .leading, spacing: 10) {
                        Button(m.t("chooseLogo")) { showPicker = true }
                        if m.s.settings.logo != nil {
                            Button(m.t("remove"), role: .destructive) { m.setLogo(nil) }
                        }
                    }
                    .buttonStyle(.borderless)
                }
                VStack(alignment: .leading) {
                    Text("\(m.t("logoSize")): \(Int(m.s.settings.logoSize))%")
                    Slider(value: $m.s.settings.logoSize, in: 50...200, step: 10)
                }
                VStack(alignment: .leading) {
                    Text("\(m.t("fontSize")): \(Int(m.s.settings.fontSize))")
                    Slider(value: $m.s.settings.fontSize, in: 16...40, step: 1)
                }
                Toggle(m.t("bold"), isOn: $m.s.settings.bold)
            }

            Section(header: Text(m.t("printerSettings"))) {
                Stepper("\(m.t("depth")): \(m.s.settings.depth)", value: $m.s.settings.depth, in: 1...7)
                HStack {
                    Text(m.t("currency"))
                    TextField("د.ع", text: $m.s.settings.currency).multilineTextAlignment(.trailing)
                }
                Button(m.t("testPrint")) { m.testPrint() }.disabled(m.printing)
            }
        }
        .navigationTitle(m.t("invoiceSettings"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPicker) { PhotoPicker(maxSide: 384) { m.setLogo($0) } }
    }

    private func field(_ key: String, _ b: Binding<String>) -> some View {
        TextField(m.t(key), text: b)
    }
}

struct HomeSettingsView: View {
    @EnvironmentObject var m: AppModel

    var body: some View {
        Form {
            Picker(m.t("homeSettings"), selection: $m.s.layout) {
                Text(m.t("layoutDefault")).tag(HomeLayout.list)
                Text(m.t("layoutText")).tag(HomeLayout.text)
                Text(m.t("layoutImage")).tag(HomeLayout.image)
            }
            .pickerStyle(.inline)
        }
        .navigationTitle(m.t("homeSettings"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct AboutView: View {
    @EnvironmentObject var m: AppModel
    static let policyURL = URL(string: "https://aliashoor2005-cell.github.io/ios-cat/privacy.html")!

    var body: some View {
        Form {
            Section(header: Text(m.t("aboutPrivacy"))) {
                Text(m.t("privacyText")).font(.subheadline)
                Link(m.t("privacyLink"), destination: AboutView.policyURL)
            }
            Section(header: Text(m.t("bluetoothUse"))) {
                Text(m.t("bluetoothText")).font(.subheadline)
            }
            Section(header: Text(m.t("deleteData"))) {
                Text(m.t("deleteDataText")).font(.subheadline)
            }
            Section {
                HStack { Text(m.t("version")); Spacer(); Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0").foregroundColor(.secondary) }
            }
        }
        .navigationTitle(m.t("aboutPrivacy"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct LogView: View {
    @EnvironmentObject var m: AppModel

    var body: some View {
        List {
            if m.s.log.isEmpty {
                Text(m.t("logEmpty")).foregroundColor(.secondary)
            }
            ForEach(m.s.log.reversed()) { e in
                HStack(alignment: .top, spacing: 8) {
                    Text(e.t).font(.caption.monospacedDigit()).foregroundColor(.secondary)
                    Text(e.i)
                    Text(e.m).font(.subheadline)
                }
            }
        }
        .navigationTitle(m.t("log"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(m.t("clearLog")) { m.s.log = [] }.disabled(m.s.log.isEmpty)
            }
        }
    }
}
