import Foundation

struct Person: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var phone: String = ""
    var email: String = ""
    var upiId: String = ""

    var firstName: String { name.split(separator: " ").first.map(String.init) ?? name }
    var initials: String {
        let parts = name.split(separator: " ").prefix(2)
        let letters = parts.compactMap { $0.first }.map { String($0) }.joined()
        return letters.isEmpty ? "?" : letters.uppercased()
    }
}

enum GroupType: String, Codable, CaseIterable, Identifiable {
    case trip, home, couple, office, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .trip: return "Trip"
        case .home: return "Home"
        case .couple: return "Couple"
        case .office: return "Office"
        case .other: return "Other"
        }
    }
    var symbol: String {
        switch self {
        case .trip: return "airplane"
        case .home: return "house"
        case .couple: return "heart"
        case .office: return "briefcase"
        case .other: return "person.3"
        }
    }
}

struct ExpenseGroup: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var type: GroupType = .other
    var memberIds: [UUID]
    var currency: String
    var simplifyDebts: Bool = true
    var createdAt = Date()
    var isArchived = false
    /// Optional default split by shares, applied to new expenses in this group.
    var defaultShares: [UUID: Double]? = nil
    var whiteboard: String = ""
}

enum SplitMethod: String, Codable, CaseIterable, Identifiable {
    case equal, exact, percent, shares, adjustment, itemized
    var id: String { rawValue }
    var title: String {
        switch self {
        case .equal: return "Equally"
        case .exact: return "Exact amounts"
        case .percent: return "Percentages"
        case .shares: return "Shares"
        case .adjustment: return "Adjustment"
        case .itemized: return "Itemized"
        }
    }
    var tabLabel: String {
        switch self {
        case .equal: return "="
        case .exact: return "1.23"
        case .percent: return "%"
        case .shares: return "Shares"
        case .adjustment: return "+/−"
        case .itemized: return "Items"
        }
    }
    var help: String {
        switch self {
        case .equal: return "Select who shares this expense. It’s divided evenly."
        case .exact: return "Enter exactly how much each person owes."
        case .percent: return "Enter each person’s percentage. They must add up to 100%."
        case .shares: return "Enter shares, e.g. 2 for a couple and 1 for a single person."
        case .adjustment: return "Enter extra amounts each person owes; the rest is split equally."
        case .itemized: return "Add items and who had each. Tax and tip are spread proportionally."
        }
    }
}

enum Recurrence: String, Codable, CaseIterable, Identifiable {
    case none, weekly, fortnightly, monthly, yearly
    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: return "Never"
        case .weekly: return "Every week"
        case .fortnightly: return "Every 2 weeks"
        case .monthly: return "Every month"
        case .yearly: return "Every year"
        }
    }
    func next(after date: Date) -> Date? {
        let cal = Calendar.current
        switch self {
        case .none: return nil
        case .weekly: return cal.date(byAdding: .day, value: 7, to: date)
        case .fortnightly: return cal.date(byAdding: .day, value: 14, to: date)
        case .monthly: return cal.date(byAdding: .month, value: 1, to: date)
        case .yearly: return cal.date(byAdding: .year, value: 1, to: date)
        }
    }
}

enum Category: String, Codable, CaseIterable, Identifiable {
    case general, groceries, dining, transport, fuel, flights, hotel, rent, utilities, internet, phone,
         entertainment, games, tickets, shopping, clothing, gifts, medical, education, household, pets, sports, payment

    var id: String { rawValue }
    static var pickable: [Category] { allCases.filter { $0 != .payment } }

    var title: String {
        switch self {
        case .general: return "General"
        case .groceries: return "Groceries"
        case .dining: return "Dining out"
        case .transport: return "Taxi & transport"
        case .fuel: return "Fuel"
        case .flights: return "Flights"
        case .hotel: return "Hotel"
        case .rent: return "Rent"
        case .utilities: return "Electricity & water"
        case .internet: return "Internet & TV"
        case .phone: return "Mobile recharge"
        case .entertainment: return "Movies"
        case .games: return "Games"
        case .tickets: return "Events & tickets"
        case .shopping: return "Shopping"
        case .clothing: return "Clothing"
        case .gifts: return "Gifts"
        case .medical: return "Medical"
        case .education: return "Education"
        case .household: return "Household & cleaning"
        case .pets: return "Pets"
        case .sports: return "Sports"
        case .payment: return "Payment"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "square.grid.2x2"
        case .groceries: return "cart"
        case .dining: return "cup.and.saucer"
        case .transport: return "car"
        case .fuel: return "speedometer"
        case .flights: return "airplane"
        case .hotel: return "bed.double"
        case .rent: return "house"
        case .utilities: return "bolt"
        case .internet: return "wifi"
        case .phone: return "phone"
        case .entertainment: return "film"
        case .games: return "gamecontroller"
        case .tickets: return "ticket"
        case .shopping: return "bag"
        case .clothing: return "tshirt"
        case .gifts: return "gift"
        case .medical: return "cross.case"
        case .education: return "graduationcap"
        case .household: return "sparkles"
        case .pets: return "pawprint"
        case .sports: return "sportscourt"
        case .payment: return "arrow.left.arrow.right"
        }
    }

    /// Hue index into the shared palette.
    var hue: Int {
        switch self {
        case .groceries, .dining: return 3
        case .transport, .fuel, .flights, .hotel: return 5
        case .rent, .utilities, .internet, .phone, .household: return 0
        case .entertainment, .games, .tickets, .sports: return 4
        case .shopping, .clothing, .gifts: return 2
        case .medical, .pets: return 7
        case .education: return 1
        case .payment: return 6
        case .general: return 1
        }
    }

    private static let keywords: [(Category, [String])] = [
        (.groceries, ["grocery", "groceries", "vegetable", "fruit", "milk", "blinkit", "zepto", "bigbasket", "instamart", "dmart", "supermarket"]),
        (.dining, ["dinner", "lunch", "breakfast", "food", "restaurant", "cafe", "coffee", "pizza", "burger", "swiggy", "zomato", "chai", "biryani", "drinks", "bar", "beer"]),
        (.transport, ["uber", "ola", "taxi", "cab", "auto", "rapido", "metro", "bus", "train", "irctc", "toll", "parking"]),
        (.fuel, ["petrol", "diesel", "fuel", "gas station", "cng"]),
        (.flights, ["flight", "indigo", "air india", "vistara", "airfare", "airport"]),
        (.hotel, ["hotel", "airbnb", "hostel", "stay", "resort", "oyo"]),
        (.rent, ["rent", "deposit", "maintenance"]),
        (.utilities, ["electricity", "water", "power", "bill", "gas cylinder"]),
        (.internet, ["wifi", "internet", "broadband", "netflix", "prime", "hotstar", "spotify", "jio fiber", "dth"]),
        (.phone, ["recharge", "mobile", "airtel", "jio", "vi "]),
        (.entertainment, ["movie", "cinema", "pvr", "inox"]),
        (.tickets, ["ticket", "concert", "event", "show", "bookmyshow"]),
        (.games, ["game", "bowling", "arcade", "playstation"]),
        (.shopping, ["amazon", "flipkart", "shopping", "myntra", "mall"]),
        (.clothing, ["clothes", "shirt", "shoes", "jeans", "dress"]),
        (.gifts, ["gift", "birthday", "present"]),
        (.medical, ["medicine", "doctor", "pharmacy", "hospital", "medical", "apollo"]),
        (.education, ["book", "course", "tuition", "fees", "college"]),
        (.household, ["cleaning", "maid", "laundry", "detergent", "furniture", "utensils"]),
        (.pets, ["pet", "dog", "cat", "vet"]),
        (.sports, ["gym", "cricket", "football", "turf", "badminton", "swimming"])
    ]

    static func guess(from title: String) -> Category? {
        let t = " " + title.lowercased() + " "
        for (cat, words) in keywords where words.contains(where: { t.contains($0) }) {
            return cat
        }
        return nil
    }
}

struct ExpenseItem: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var amount: Int
    var participantIds: [UUID]
}

struct Comment: Identifiable, Codable, Hashable {
    var id = UUID()
    var authorId: UUID
    var text: String
    var date = Date()
}

struct Expense: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var amount: Int
    var currency: String
    var date: Date
    var category: Category
    var groupId: UUID?
    /// Who paid how much (minor units). Sums to `amount`.
    var paid: [UUID: Int]
    /// Who owes how much (minor units). Sums to `amount`.
    var owed: [UUID: Int]
    var method: SplitMethod = .equal
    /// Raw split inputs (shares, percents, adjustments) kept for editing.
    var splitInputs: [UUID: Double] = [:]
    var items: [ExpenseItem] = []
    var notes: String = ""
    var receiptFile: String? = nil
    var recurrence: Recurrence = .none
    var nextOccurrence: Date? = nil
    var comments: [Comment] = []
    var isPayment: Bool = false
    var paymentNote: String = ""
    var createdBy: UUID
    var createdAt = Date()
    var updatedAt = Date()

    var involvedIds: Set<UUID> {
        Set(paid.filter { $0.value != 0 }.keys).union(owed.filter { $0.value != 0 }.keys)
    }

    /// Net effect for a person: positive means they lent, negative means they borrowed.
    func net(for id: UUID) -> Int { (paid[id] ?? 0) - (owed[id] ?? 0) }

    var payerIds: [UUID] { paid.filter { $0.value > 0 }.map { $0.key } }

    /// For payments: the single recipient.
    var paymentRecipient: UUID? { owed.first { $0.value > 0 }?.key }
}

enum ActivityKind: String, Codable {
    case expenseAdded, expenseEdited, expenseDeleted, payment, groupCreated, groupEdited, groupDeleted, friendAdded, comment, recurring

    var symbol: String {
        switch self {
        case .expenseAdded: return "plus"
        case .expenseEdited: return "pencil"
        case .expenseDeleted: return "trash"
        case .payment: return "checkmark"
        case .groupCreated, .groupEdited: return "person.3"
        case .groupDeleted: return "xmark"
        case .friendAdded: return "person.badge.plus"
        case .comment: return "text.bubble"
        case .recurring: return "repeat"
        }
    }
}

struct Activity: Identifiable, Codable, Hashable {
    var id = UUID()
    var date = Date()
    var kind: ActivityKind
    var text: String
    var detail: String = ""
    var groupId: UUID? = nil
    var expenseId: UUID? = nil
}

struct AppSettings: Codable {
    var onboarded = false
    var defaultCurrency = "INR"
    var appearance: AppearanceMode = .system

    init() {}

    // Tolerates data saved by older versions that lack newer keys.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        onboarded = try c.decodeIfPresent(Bool.self, forKey: .onboarded) ?? false
        defaultCurrency = try c.decodeIfPresent(String.self, forKey: .defaultCurrency) ?? "INR"
        appearance = try c.decodeIfPresent(AppearanceMode.self, forKey: .appearance) ?? .system
    }
}

struct Debt: Identifiable, Hashable {
    var from: UUID
    var to: UUID
    var amount: Int
    var currency: String
    var id: String { "\(from)-\(to)-\(currency)" }
}
