import SwiftUI

// Add or edit one item: picture, name, price and section.
struct ItemForm: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.presentationMode) private var presentation
    let editing: Item?
    let defaultCat: String?

    @State private var name = ""
    @State private var price = ""
    @State private var image: UIImage?
    @State private var imageChanged = false
    @State private var catId = ""
    @State private var newCatName = ""
    @State private var showPicker = false
    @State private var loaded = false

    var body: some View {
        NavigationView {
            Form {
                Section {
                    HStack(spacing: 14) {
                        Button { showPicker = true } label: {
                            ZStack {
                                Color(.tertiarySystemFill)
                                if let i = image { Image(uiImage: i).resizable().scaledToFill() }
                                else { Image(systemName: "camera.fill").font(.system(size: 24)).foregroundColor(.secondary) }
                            }
                            .frame(width: 76, height: 76)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                        VStack(alignment: .leading, spacing: 10) {
                            Button(m.t("chooseImage")) { showPicker = true }
                            if image != nil {
                                Button(m.t("removeImage"), role: .destructive) { image = nil; imageChanged = true }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section {
                    TextField(m.t("itemName"), text: $name)
                    TextField(m.t("price"), text: $price).keyboardType(.decimalPad)
                }
                Section(header: Text(m.t("category"))) {
                    Picker(m.t("category"), selection: $catId) {
                        Text(m.t("general")).tag("")
                        ForEach(m.s.cats) { c in Text(c.name).tag(c.id) }
                    }
                    .pickerStyle(.menu)
                    HStack {
                        TextField(m.t("newSectionName"), text: $newCatName)
                        Button(m.t("add")) {
                            if let c = m.newCat(newCatName) { catId = c.id; newCatName = "" }
                        }
                        .disabled(newCatName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                if editing == nil {
                    Section {
                        Button(m.t("saveAndNew")) {
                            if m.addItem(name: name, price: price, image: image, catId: catId) {
                                name = ""; price = ""; image = nil
                                m.showToast(m.t("saved"), seconds: 1.2)
                            }
                        }
                    }
                }
            }
            .navigationTitle(editing == nil ? m.t("addItemBtn") : m.t("editItem"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(m.t("cancel")) { presentation.wrappedValue.dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(m.t("save")) { save() }.font(.body.bold()) }
            }
            .sheet(isPresented: $showPicker) {
                PhotoPicker { img in image = img; imageChanged = true }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let it = editing {
                    name = it.name
                    price = m.num(it.price).replacingOccurrences(of: ",", with: "")
                    image = m.image(it.img)
                    catId = m.itemCat(it)
                } else {
                    catId = defaultCat.flatMap { m.cat($0)?.id } ?? ""
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private func save() {
        let ok: Bool
        if let it = editing {
            ok = m.updateItem(it.id, name: name, price: price, image: image, imageChanged: imageChanged, catId: catId)
        } else {
            ok = m.addItem(name: name, price: price, image: image, catId: catId)
        }
        if ok { presentation.wrappedValue.dismiss() }
    }
}

// Sections (categories) and items.
struct ItemsView: View {
    @EnvironmentObject var m: AppModel
    @State private var newCat = ""
    @State private var search = ""
    @State private var showAdd = false
    @State private var editing: Item?
    @State private var renaming: Category?
    @State private var deletingCat: Category?
    @State private var deletingItem: Item?

    var body: some View {
        List {
            Section(header: Text(m.t("categories")), footer: Text(m.t("catHint"))) {
                HStack {
                    TextField(m.t("categoryName"), text: $newCat)
                    Button { if m.newCat(newCat) != nil { newCat = "" } } label: {
                        Image(systemName: "plus.circle.fill").font(.title2).foregroundColor(AppModel.green)
                    }
                    .buttonStyle(.plain)
                    .disabled(newCat.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                if m.s.cats.isEmpty {
                    Text(m.t("noCats")).font(.footnote).foregroundColor(.secondary)
                }
                ForEach(m.s.cats) { c in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(c.name).bold()
                            Text(m.t("itemsCount", ["count": "\(m.catCount(c.id))"])).font(.caption).foregroundColor(.secondary)
                        }
                        Spacer()
                        Button { renaming = c } label: { Image(systemName: "pencil").foregroundColor(AppModel.orange) }
                            .buttonStyle(.borderless)
                        Button { deletingCat = c } label: { Image(systemName: "trash").foregroundColor(.red) }
                            .buttonStyle(.borderless)
                            .padding(.leading, 14)
                    }
                }
            }

            Section(header: Text(m.t("manageItems"))) {
                Button { showAdd = true } label: { Label(m.t("addNewItems"), systemImage: "plus") }
                HStack {
                    Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                    TextField(m.t("searchItem"), text: $search)
                }
            }

            let groups = m.groups(search: search)
            if groups.isEmpty {
                Text(m.s.items.isEmpty ? m.t("noItems") : m.t("noMatch")).foregroundColor(.secondary)
            }
            ForEach(groups) { g in
                Section(header: Text(g.name).foregroundColor(AppModel.orange)) {
                    ForEach(g.items) { it in
                        Button { editing = it } label: {
                            HStack(spacing: 12) {
                                ItemThumb(image: m.image(it.img), size: 46)
                                Text(it.name).foregroundColor(.primary)
                                Spacer()
                                Text(m.money(it.price)).foregroundColor(.secondary)
                            }
                        }
                        .swipeActions {
                            Button(role: .destructive) { deletingItem = it } label: { Label(m.t("delete"), systemImage: "trash") }
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(m.t("items"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showAdd) { ItemForm(editing: nil, defaultCat: nil).appEnvironment(m) }
        .sheet(item: $editing) { it in ItemForm(editing: it, defaultCat: nil).appEnvironment(m) }
        .sheet(item: $renaming) { c in
            NameSheet(title: m.t("renameCat"), text: c.name) { m.renameCat(c.id, $0) }.appEnvironment(m)
        }
        .alert(m.t("confirmDeleteCat"), isPresented: Binding(get: { deletingCat != nil }, set: { if !$0 { deletingCat = nil } })) {
            Button(m.t("delete"), role: .destructive) { if let c = deletingCat { m.deleteCat(c.id) }; deletingCat = nil }
            Button(m.t("cancel"), role: .cancel) { deletingCat = nil }
        } message: { Text(deletingCat?.name ?? "") }
        .alert(m.t("confirmDelete"), isPresented: Binding(get: { deletingItem != nil }, set: { if !$0 { deletingItem = nil } })) {
            Button(m.t("delete"), role: .destructive) { if let i = deletingItem { m.deleteItem(i.id) }; deletingItem = nil }
            Button(m.t("cancel"), role: .cancel) { deletingItem = nil }
        } message: { Text(deletingItem?.name ?? "") }
    }
}
