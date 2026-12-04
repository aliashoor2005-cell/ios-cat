import SwiftUI

enum Route: Hashable { case invoice, items, homeSettings, about, log }

struct HomeView: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var p: PrinterManager
    @State private var search = ""
    @State private var cat = "all"
    @State private var route: Route?
    @State private var showAdd = false
    @State private var showCart = false
    @State private var editing: Item?
    @State private var deleting: Item?

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width >= 700
            let side: CGFloat = geo.size.width >= 960 ? 340 : 300
            if wide {
                HStack(spacing: 0) {
                    products(width: geo.size.width - side, compact: false)
                    Divider()
                    CartPanel().frame(width: side)
                }
            } else {
                ZStack(alignment: .bottom) {
                    products(width: geo.size.width, compact: true)
                    compactBar
                }
            }
        }
        .navigationTitle(m.t("appName"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) { menu }
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                Button { m.showPrinter = true } label: {
                    HStack(spacing: 6) {
                        Circle().fill(dotColor).frame(width: 9, height: 9)
                        Text(p.state == .connected && !p.name.isEmpty ? p.name : m.t("searchPrinter")).lineLimit(1)
                    }
                }
                Button { showAdd = true } label: { Text("+ " + m.t("addItemBtn")).bold() }
            }
        }
        .background(links)
        .sheet(isPresented: $m.showPrinter) { PrinterSheet().appEnvironment(m) }
        .sheet(isPresented: $showAdd) { ItemForm(editing: nil, defaultCat: cat == "all" ? nil : cat).appEnvironment(m) }
        .sheet(item: $editing) { it in ItemForm(editing: it, defaultCat: nil).appEnvironment(m) }
        .sheet(isPresented: $showCart) { CartSheet().appEnvironment(m) }
        .alert(m.t("confirmDelete"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button(m.t("delete"), role: .destructive) { if let d = deleting { m.deleteItem(d.id) }; deleting = nil }
            Button(m.t("cancel"), role: .cancel) { deleting = nil }
        } message: { Text(deleting?.name ?? "") }
    }

    private var dotColor: Color {
        switch p.state {
        case .connected: return AppModel.green
        case .connecting: return .yellow
        case .none: return .red
        }
    }

    private var menu: some View {
        Menu {
            Button { route = .invoice } label: { Label(m.t("invoiceSettings"), systemImage: "doc.text") }
            Button { route = .items } label: { Label(m.t("items"), systemImage: "list.bullet") }
            Button { route = .homeSettings } label: { Label(m.t("homeSettings"), systemImage: "square.grid.2x2") }
            Button { route = .log } label: { Label(m.t("log"), systemImage: "clock.arrow.circlepath") }
            Button { route = .about } label: { Label(m.t("aboutPrivacy"), systemImage: "hand.raised") }
            Divider()
            Picker(selection: $m.s.lang) {
                Text("عربي").tag("ar")
                Text("English").tag("en")
                Text("کوردی").tag("ku")
            } label: { Label(m.t("language"), systemImage: "globe") }
            Toggle(isOn: $m.s.dark) { Label(m.t("dark"), systemImage: "moon") }
        } label: {
            Image(systemName: "line.3.horizontal").font(.system(size: 20, weight: .semibold))
        }
    }

    // Hidden links (iOS 15 has no NavigationStack).
    private var links: some View {
        VStack {
            link(.invoice, InvoiceSettingsView())
            link(.items, ItemsView())
            link(.homeSettings, HomeSettingsView())
            link(.about, AboutView())
            link(.log, LogView())
        }
        .hidden()
    }

    private func link<V: View>(_ r: Route, _ v: V) -> some View {
        NavigationLink(destination: v, tag: r, selection: $route) { EmptyView() }
    }

    // MARK: products

    private func products(width: CGFloat, compact: Bool) -> some View {
        let layout = m.s.layout
        let pad: CGFloat = 10
        let usable = width - pad * 2
        let n = layout == .list ? max(1, Int(usable / 250)) : max(2, min(6, Int(usable / 150)))
        let cols = Array(repeating: GridItem(.flexible(), spacing: 6), count: n)
        if cat != "all" && cat != "" && m.cat(cat) == nil { DispatchQueue.main.async { cat = "all" } }
        let groups = m.groups(search: search, only: cat == "all" ? nil : cat)
        let hasCats = !m.s.cats.isEmpty

        return ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                searchField
                if hasCats { chips }
                if groups.isEmpty {
                    Text(m.s.items.isEmpty ? m.t("noItems") : m.t("noMatch"))
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 30)
                } else {
                    LazyVGrid(columns: cols, spacing: 6) {
                        ForEach(groups) { g in
                            Section(header: hasCats ? AnyView(sectionHeader(g)) : AnyView(EmptyView())) {
                                ForEach(g.items) { it in tile(it, layout) }
                            }
                        }
                    }
                }
            }
            .padding(pad)
            .padding(.bottom, compact ? 90 : 20)
        }
    }

    private var searchField: some View {
        HStack {
            Image(systemName: "magnifyingglass").foregroundColor(.secondary)
            TextField(m.t("searchItem"), text: $search).disableAutocorrection(true)
            if !search.isEmpty {
                Button { search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(.secondary) }
            }
        }
        .padding(11)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(.secondarySystemBackground)))
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chip("all", m.t("allCats"))
                if m.catCount("") > 0 { chip("", m.t("general")) }
                ForEach(m.s.cats) { c in chip(c.id, c.name) }
            }
        }
    }

    private func chip(_ id: String, _ title: String) -> some View {
        let on = cat == id
        return Button { cat = id } label: {
            Text(title)
                .font(.system(size: 14, weight: on ? .bold : .regular))
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .foregroundColor(on ? .black : .primary)
                .background(Capsule().fill(on ? AppModel.orange : Color.clear))
                .overlay(Capsule().stroke(on ? AppModel.orange : Color.secondary.opacity(0.6), lineWidth: 1.5))
        }
        .buttonStyle(PressStyle())
    }

    private func sectionHeader(_ g: ItemGroup) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Text(g.name).font(.headline).foregroundColor(AppModel.orange)
                Text("(\(g.items.count))").font(.footnote).foregroundColor(.secondary)
                Spacer()
            }
            Divider()
        }
        .padding(.top, 10)
    }

    private func tile(_ it: Item, _ layout: HomeLayout) -> some View {
        let q = m.qty(it.id)
        return Button {
            m.addToCart(it.id)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } label: {
            Group {
                if layout == .list {
                    HStack(spacing: 10) {
                        ItemThumb(image: m.image(it.img), size: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(it.name).font(.system(size: 15, weight: .bold)).lineLimit(1)
                            Text(m.money(it.price)).font(.system(size: 14, weight: .bold)).foregroundColor(AppModel.orange)
                        }
                        Spacer(minLength: 0)
                        if q > 0 { Badge(n: q) }
                    }
                    .padding(8)
                } else {
                    VStack(spacing: 2) {
                        if layout == .image {
                            Color(.tertiarySystemFill)
                                .aspectRatio(1.6, contentMode: .fit)
                                .overlay(Group {
                                    if let img = m.image(it.img) { Image(uiImage: img).resizable().scaledToFill() }
                                    else { Text("🍽").font(.system(size: 26)) }
                                })
                                .clipped()
                        }
                        Text(it.name).font(.system(size: 14, weight: .bold)).lineLimit(1).padding(.top, layout == .text ? 14 : 6).padding(.horizontal, 4)
                        Text(m.money(it.price)).font(.system(size: 13, weight: .bold)).foregroundColor(AppModel.orange)
                            .padding(.bottom, layout == .text ? 14 : 8)
                    }
                    .frame(maxWidth: .infinity)
                    .overlay(Group { if q > 0 { Badge(n: q).padding(5) } }, alignment: .topLeading)
                }
            }
            .foregroundColor(.primary)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color(.secondarySystemBackground)))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(PressStyle())
        .contextMenu {
            Button { editing = it } label: { Label(m.t("edit"), systemImage: "pencil") }
            Button(role: .destructive) { deleting = it } label: { Label(m.t("delete"), systemImage: "trash") }
        }
    }

    // iPhone: the invoice opens from a bar at the bottom.
    private var compactBar: some View {
        Button { showCart = true } label: {
            HStack {
                Image(systemName: "cart.fill")
                Text("\(m.t("currentInvoice")) (\(m.cartCount))").bold()
                Spacer()
                Text(m.money(m.cartTotal)).bold()
            }
            .foregroundColor(.white)
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 16).fill(AppModel.green))
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
        .buttonStyle(PressStyle())
    }
}

// MARK: - current invoice

struct CartPanel: View {
    @EnvironmentObject var m: AppModel
    @State private var confirmClear = false

    var body: some View {
        let lines = m.cartLines
        VStack(spacing: 0) {
            HStack {
                Text("\(m.t("currentInvoice")) (\(m.cartCount))").font(.headline)
                Spacer()
                if !lines.isEmpty {
                    Button(m.t("clearBtn")) { confirmClear = true }.foregroundColor(.red).font(.system(size: 16, weight: .bold))
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 52)
            Divider()
            if lines.isEmpty {
                Spacer()
                Text(m.t("cartEmpty")).foregroundColor(.secondary)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(lines) { l in
                            row(l)
                            Divider()
                        }
                    }
                    .padding(.horizontal, 12)
                }
            }
            Divider()
            footer
        }
        .background(Color(.secondarySystemBackground).opacity(0.5))
        .alert(m.t("confirmClear"), isPresented: $confirmClear) {
            Button(m.t("clearBtn"), role: .destructive) { m.s.cart = [] }
            Button(m.t("cancel"), role: .cancel) {}
        }
    }

    private func row(_ l: CartLine) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(l.name).font(.system(size: 15, weight: .bold)).lineLimit(2)
                (Text("\(m.money(l.price)) × \(l.qty) = ") + Text(m.money(l.total)).bold().foregroundColor(AppModel.orange))
                    .font(.system(size: 12)).foregroundColor(.secondary)
            }
            Spacer(minLength: 4)
            qtyButton("minus") { m.changeQty(l.id, -1) }
            Text("\(l.qty)").bold().frame(minWidth: 24)
            qtyButton("plus") { m.changeQty(l.id, 1) }
        }
        .padding(.vertical, 10)
    }

    private func qtyButton(_ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(AppModel.orange)
                .frame(width: 32, height: 32)
                .background(Circle().fill(Color(.tertiarySystemFill)))
        }
        .buttonStyle(PressStyle())
    }

    private var footer: some View {
        VStack(spacing: 12) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(m.t("invoiceNo")).font(.caption).foregroundColor(.secondary)
                    TextField("1", value: $m.s.invoiceNo, format: .number)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.center)
                        .font(.system(size: 18, weight: .bold))
                        .frame(width: 100, height: 40)
                        .background(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.5)))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(m.t("grandTotal")).font(.subheadline).foregroundColor(.secondary)
                    Text(m.money(m.cartTotal)).font(.system(size: 26, weight: .bold)).foregroundColor(AppModel.orange)
                        .lineLimit(1).minimumScaleFactor(0.5)
                }
            }
            Button { m.printInvoice() } label: {
                HStack {
                    if m.printing { ProgressView().tint(.white) }
                    Text(m.t("print")).bold()
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .foregroundColor(.white)
                .background(RoundedRectangle(cornerRadius: 26).fill(AppModel.green))
            }
            .buttonStyle(PressStyle())
            .disabled(m.printing)
        }
        .padding(14)
    }
}

struct CartSheet: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.presentationMode) private var presentation

    var body: some View {
        NavigationView {
            CartPanel()
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button(m.t("done")) { presentation.wrappedValue.dismiss() } } }
        }
        .navigationViewStyle(.stack)
    }
}

// MARK: - printers

struct PrinterSheet: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var p: PrinterManager
    @Environment(\.presentationMode) private var presentation

    var body: some View {
        NavigationView {
            List {
                Section {
                    HStack {
                        Circle().fill(color).frame(width: 10, height: 10)
                        Text(statusText)
                    }
                    Button { p.scanning ? p.stopScan() : p.startScan() } label: {
                        HStack {
                            Text(p.scanning ? m.t("stopScan") : m.t("scanPrinters")).bold()
                            if p.scanning { Spacer(); ProgressView() }
                        }
                    }
                    if p.state != .none {
                        Button(m.t("disconnect"), role: .destructive) { p.disconnect() }
                    }
                } footer: {
                    Text(p.scanning ? m.t("hintSearching") : m.t("hintStart"))
                }
                if !p.diagText.isEmpty {
                    Section(header: Text(m.t("diagnostics"))) {
                        Text(p.diagText).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                        Button(m.t("copy")) { UIPasteboard.general.string = p.diagText }
                    }
                }
                if !sorted.isEmpty {
                    Section(header: Text(m.t("devices"))) {
                        ForEach(sorted) { d in device(d) }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(m.t("printers"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(m.t("done")) { presentation.wrappedValue.dismiss() } }
            }
        }
        .navigationViewStyle(.stack)
        .onChange(of: p.state) { st in
            if st == .connected {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { presentation.wrappedValue.dismiss() }
            }
        }
        .onDisappear { if p.scanning { p.stopScan() } }
    }

    private var color: Color {
        switch p.state { case .connected: return AppModel.green; case .connecting: return .yellow; case .none: return .red }
    }

    private var statusText: String {
        let label: String
        switch p.state {
        case .connected: label = m.t("connectedTo")
        case .connecting: label = m.t("connectingTo")
        case .none: label = (p.bluetoothOn || m.s.lastPrinterId == nil) ? m.t("notConnected") : m.t("btOff")
        }
        return p.name.isEmpty || p.state == .none ? label : "\(p.name) · \(label)"
    }

    private var sorted: [FoundDevice] {
        p.devices.sorted { a, b in
            if a.likely != b.likely { return a.likely }
            if a.name.isEmpty != b.name.isEmpty { return !a.name.isEmpty }
            return a.rssi > b.rssi
        }
    }

    private func signal(_ rssi: Int) -> String {
        rssi >= -60 ? m.t("sigStrong") : rssi >= -80 ? m.t("sigMid") : m.t("sigWeak")
    }

    private func device(_ d: FoundDevice) -> some View {
        let current = d.id == p.currentId
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(d.name.isEmpty ? "\(m.t("unnamed")) (\(d.id.prefix(4)))" : d.name).bold()
                Text((d.likely ? m.t("likelyPrinter") + " · " : "") + signal(d.rssi)).font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            if current && p.state == .connected {
                Text(m.t("connectedBtn")).foregroundColor(AppModel.green).bold()
            } else if current && p.state == .connecting {
                ProgressView()
            } else {
                Button(m.t("connectBtn")) { p.connect(d.id) }
                    .buttonStyle(.borderedProminent)
            }
        }
        .listRowBackground(d.likely ? AppModel.orange.opacity(0.12) : nil)
    }
}
