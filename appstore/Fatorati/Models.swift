import Foundation

// All data is kept in Documents/fatorati.json (pictures are separate JPEG files
// in Documents/images). Decoding is tolerant: missing keys get defaults, so
// later versions can add fields without losing anyone's data.

struct Category: Codable, Identifiable, Equatable {
    var id: String
    var name: String
}

struct Item: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var price: Double
    var img: String?          // file name in Documents/images
    var catId: String

    init(id: String, name: String, price: Double, img: String? = nil, catId: String = "") {
        self.id = id; self.name = name; self.price = price; self.img = img; self.catId = catId
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        price = try c.decodeIfPresent(Double.self, forKey: .price) ?? 0
        img = try c.decodeIfPresent(String.self, forKey: .img)
        catId = try c.decodeIfPresent(String.self, forKey: .catId) ?? ""
    }
}

struct CartEntry: Codable, Equatable {
    var id: String
    var qty: Int
}

struct LogEntry: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString
    var t: String
    var i: String
    var m: String
}

struct Settings: Codable, Equatable {
    var shopName = ""
    var address = ""
    var phone = ""
    var footer = ""
    var logo: String? = nil      // file name in Documents/images
    var logoSize: Double = 100
    var fontSize: Double = 24
    var bold = true
    var depth = 7
    var currency = "د.ع"

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Settings()
        shopName = try c.decodeIfPresent(String.self, forKey: .shopName) ?? d.shopName
        address = try c.decodeIfPresent(String.self, forKey: .address) ?? d.address
        phone = try c.decodeIfPresent(String.self, forKey: .phone) ?? d.phone
        footer = try c.decodeIfPresent(String.self, forKey: .footer) ?? d.footer
        logo = try c.decodeIfPresent(String.self, forKey: .logo)
        logoSize = try c.decodeIfPresent(Double.self, forKey: .logoSize) ?? d.logoSize
        fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize) ?? d.fontSize
        bold = try c.decodeIfPresent(Bool.self, forKey: .bold) ?? d.bold
        depth = try c.decodeIfPresent(Int.self, forKey: .depth) ?? d.depth
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? d.currency
    }
}

enum HomeLayout: String, Codable, CaseIterable {
    case list, text, image
}

struct SavedState: Codable, Equatable {
    var lang = "ar"
    var dark = true
    var layout: HomeLayout = .image
    var invoiceNo = 1
    var cats: [Category] = []
    var items: [Item] = []
    var cart: [CartEntry] = []
    var log: [LogEntry] = []
    var settings = Settings()
    var company = "asia"
    var lastPrinterId: String? = nil

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = SavedState()
        lang = try c.decodeIfPresent(String.self, forKey: .lang) ?? d.lang
        dark = try c.decodeIfPresent(Bool.self, forKey: .dark) ?? d.dark
        layout = (try? c.decodeIfPresent(HomeLayout.self, forKey: .layout)) ?? d.layout
        invoiceNo = try c.decodeIfPresent(Int.self, forKey: .invoiceNo) ?? d.invoiceNo
        cats = try c.decodeIfPresent([Category].self, forKey: .cats) ?? []
        items = try c.decodeIfPresent([Item].self, forKey: .items) ?? []
        cart = try c.decodeIfPresent([CartEntry].self, forKey: .cart) ?? []
        log = try c.decodeIfPresent([LogEntry].self, forKey: .log) ?? []
        settings = try c.decodeIfPresent(Settings.self, forKey: .settings) ?? Settings()
        company = try c.decodeIfPresent(String.self, forKey: .company) ?? d.company
        lastPrinterId = try c.decodeIfPresent(String.self, forKey: .lastPrinterId)
    }

    static var firstLaunch: SavedState {
        var s = SavedState()
        let main = Category(id: "c1", name: "وجبات أساسية")
        let drinks = Category(id: "c2", name: "مشروبات")
        s.cats = [main, drinks]
        s.items = [
            Item(id: "d1", name: "كباب", price: 6000, catId: main.id),
            Item(id: "d2", name: "دجاج شوي", price: 15000, catId: main.id),
            Item(id: "d3", name: "شاورما دجاج", price: 6000, catId: main.id),
            Item(id: "d4", name: "شاي", price: 500, catId: drinks.id)
        ]
        return s
    }
}

struct CartLine: Identifiable {
    let id: String
    let name: String
    let price: Double
    let qty: Int
    var total: Double { price * Double(qty) }
}

struct ItemGroup: Identifiable {
    let id: String
    let name: String
    let items: [Item]
}
