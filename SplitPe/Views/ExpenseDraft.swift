import SwiftUI
import UIKit

/// Editable state for the add/edit expense flow, shared by its sub-screens.
final class ExpenseDraft: ObservableObject {
    @Published var title = "" { didSet { autoCategory() } }
    @Published var amountText = ""
    @Published var currency = "INR"
    @Published var date = Date()
    @Published var category: Category = .general
    @Published var categoryLocked = false
    @Published var groupId: UUID?
    @Published var participantIds: [UUID] = []
    @Published var singlePayer = UUID()
    @Published var multiplePayers = false
    @Published var payerTexts: [UUID: String] = [:]
    @Published var method: SplitMethod = .equal
    @Published var included: Set<UUID> = []
    @Published var inputTexts: [UUID: String] = [:]
    @Published var items: [ExpenseItem] = []
    @Published var itemAmountTexts: [UUID: String] = [:]
    @Published var notes = ""
    @Published var recurrence: Recurrence = .none
    @Published var receiptImage: UIImage?
    @Published var existingReceipt: String?

    private(set) var configured = false
    private(set) var editing: Expense?
    private(set) var meId = UUID()

    var total: Int { Money.parse(amountText) ?? 0 }

    // MARK: Setup

    func configure(store: AppStore, preset: ExpensePreset, editing e: Expense?) {
        configured = true
        meId = store.me.id
        editing = e
        if let e = e {
            title = e.title
            categoryLocked = true
            category = e.category
            amountText = Money.inputString(e.amount)
            currency = e.currency
            date = e.date
            groupId = e.groupId
            notes = e.notes
            recurrence = e.recurrence
            existingReceipt = e.receiptFile
            if let g = store.group(e.groupId) {
                participantIds = g.memberIds
            } else {
                participantIds = [meId] + e.involvedIds.filter { $0 != meId }.sorted { $0.uuidString < $1.uuidString }
            }
            let payers = e.payerIds
            if payers.count == 1 { singlePayer = payers[0] } else {
                multiplePayers = true
                singlePayer = payers.first ?? meId
                payerTexts = e.paid.mapValues { Money.inputString($0) }
            }
            method = e.method
            included = Set(e.owed.filter { $0.value > 0 }.keys)
            switch e.method {
            case .equal: break
            case .exact: inputTexts = e.owed.mapValues { Money.inputString($0) }
            case .percent, .shares, .adjustment: inputTexts = e.splitInputs.mapValues { Self.num($0) }
            case .itemized:
                items = e.items
                itemAmountTexts = Dictionary(uniqueKeysWithValues: e.items.map { ($0.id, Money.inputString($0.amount)) })
            }
            if e.method == .adjustment { inputTexts = inputTexts.mapValues { $0 == "0" ? "" : $0 } }
        } else {
            singlePayer = meId
            if let g = store.group(preset.groupId) {
                apply(group: g)
            } else {
                currency = store.settings.defaultCurrency
                participantIds = [meId] + preset.friendIds
                included = Set(participantIds)
            }
        }
    }

    func apply(group g: ExpenseGroup?, friends: [UUID] = [], defaultCurrency: String? = nil) {
        groupId = g?.id
        if let g = g {
            participantIds = g.memberIds
            currency = g.currency
            if let shares = g.defaultShares {
                method = .shares
                inputTexts = Dictionary(uniqueKeysWithValues: g.memberIds.map { ($0, Self.num(shares[$0] ?? 1)) })
            } else {
                method = .equal
                inputTexts = [:]
            }
        } else {
            participantIds = [meId] + friends.filter { $0 != meId }
            if let c = defaultCurrency { currency = c }
            method = .equal
            inputTexts = [:]
        }
        included = Set(participantIds)
        items = []
        if !participantIds.contains(singlePayer) { singlePayer = meId }
        payerTexts = payerTexts.filter { participantIds.contains($0.key) }
    }

    func resetInputs(for m: SplitMethod) {
        switch m {
        case .equal: included = Set(participantIds)
        case .exact: inputTexts = [:]
        case .percent:
            let n = max(participantIds.count, 1)
            let each = (100.0 / Double(n) * 100).rounded(.down) / 100
            inputTexts = Dictionary(uniqueKeysWithValues: participantIds.enumerated().map { i, id in
                (id, Self.num(i == 0 ? 100 - each * Double(n - 1) : each))
            })
        case .shares: inputTexts = Dictionary(uniqueKeysWithValues: participantIds.map { ($0, "1") })
        case .adjustment: inputTexts = [:]
        case .itemized:
            if items.isEmpty { addItem() }
        }
    }

    func addItem() {
        let item = ExpenseItem(name: "", amount: 0, participantIds: participantIds)
        items.append(item)
        itemAmountTexts[item.id] = ""
    }

    private func autoCategory() {
        guard !categoryLocked, let c = Category.guess(from: title) else { return }
        if c != category { category = c }
    }

    static func num(_ d: Double) -> String {
        d == d.rounded() ? String(Int(d)) : String(format: "%.2f", d).replacingOccurrences(of: #"0+$"#, with: "", options: .regularExpression)
    }

    // MARK: Computation

    func paidMap() -> Result<[UUID: Int], SplitError> {
        let t = total
        guard t > 0 else { return .failure(SplitError(message: "Enter an amount.")) }
        if !multiplePayers { return .success([singlePayer: t]) }
        var map: [UUID: Int] = [:]
        for id in participantIds { if let v = Money.parse(payerTexts[id] ?? ""), v != 0 { map[id] = v } }
        let sum = map.values.reduce(0, +)
        if sum != t {
            let diff = t - sum
            return .failure(SplitError(message: diff > 0 ? "\(Money.format(diff, currency)) of the payment is unassigned." : "Payers add up to \(Money.format(-diff, currency)) too much."))
        }
        if map.values.contains(where: { $0 < 0 }) { return .failure(SplitError(message: "Paid amounts can’t be negative.")) }
        return .success(map)
    }

    func owedMap() -> Result<[UUID: Int], SplitError> {
        let t = total
        guard t > 0 else { return .failure(SplitError(message: "Enter an amount.")) }
        switch method {
        case .equal:
            let ids = participantIds.filter { included.contains($0) }
            guard !ids.isEmpty else { return .failure(SplitError(message: "Pick at least one person.")) }
            return .success(SplitCalculator.equal(total: t, among: ids))
        case .exact:
            var map: [UUID: Int] = [:]
            for id in participantIds { if let v = Money.parse(inputTexts[id] ?? ""), v != 0 { map[id] = v } }
            let diff = t - map.values.reduce(0, +)
            if diff != 0 {
                return .failure(SplitError(message: diff > 0 ? "\(Money.format(diff, currency)) left to assign." : "\(Money.format(-diff, currency)) over the total."))
            }
            if map.values.contains(where: { $0 < 0 }) { return .failure(SplitError(message: "Amounts can’t be negative.")) }
            return .success(map)
        case .percent:
            let w = doubles()
            let sum = w.values.reduce(0, +)
            if abs(sum - 100) > 0.01 {
                return .failure(SplitError(message: sum < 100 ? "\(Self.num(100 - sum))% left to assign." : "\(Self.num(sum - 100))% over 100%."))
            }
            if w.values.contains(where: { $0 < 0 }) { return .failure(SplitError(message: "Percentages can’t be negative.")) }
            return .success(SplitCalculator.weighted(total: t, weights: w, order: participantIds))
        case .shares:
            let w = doubles()
            guard w.values.reduce(0, +) > 0 else { return .failure(SplitError(message: "Give at least one person a share.")) }
            if w.values.contains(where: { $0 < 0 }) { return .failure(SplitError(message: "Shares can’t be negative.")) }
            return .success(SplitCalculator.weighted(total: t, weights: w, order: participantIds))
        case .adjustment:
            var adj: [UUID: Int] = [:]
            for id in participantIds { adj[id] = Money.parse(inputTexts[id] ?? "") ?? 0 }
            let rest = t - adj.values.reduce(0, +)
            let base = SplitCalculator.equal(total: rest, among: participantIds)
            var out: [UUID: Int] = [:]
            for id in participantIds { out[id] = (base[id] ?? 0) + (adj[id] ?? 0) }
            if out.values.contains(where: { $0 < 0 }) { return .failure(SplitError(message: "Adjustments are larger than the total.")) }
            return .success(out.filter { $0.value != 0 })
        case .itemized:
            let parsed = items.map { item -> ExpenseItem in
                var i = item
                i.amount = Money.parse(itemAmountTexts[item.id] ?? "") ?? 0
                return i
            }
            return SplitCalculator.itemized(total: t, items: parsed, order: participantIds)
        }
    }

    func doubles() -> [UUID: Double] {
        var w: [UUID: Double] = [:]
        for id in participantIds { w[id] = Money.parseDouble(inputTexts[id] ?? "") ?? 0 }
        return w
    }

    var validationError: String? {
        if title.trimmingCharacters(in: .whitespaces).isEmpty { return "Enter a description." }
        if case .failure(let e) = paidMap() { return e.message }
        if case .failure(let e) = owedMap() { return e.message }
        return nil
    }

    func build(createdBy: UUID) -> Expense? {
        guard case .success(let paid) = paidMap(), case .success(let owed) = owedMap() else { return nil }
        var inputs: [UUID: Double] = [:]
        if [.percent, .shares].contains(method) { inputs = doubles() }
        if method == .adjustment { for id in participantIds { inputs[id] = Double(Money.parse(inputTexts[id] ?? "") ?? 0) / 100 } }
        let parsedItems = method == .itemized ? items.map { item -> ExpenseItem in
            var i = item
            i.amount = Money.parse(itemAmountTexts[item.id] ?? "") ?? 0
            if i.name.trimmingCharacters(in: .whitespaces).isEmpty { i.name = "Item" }
            return i
        }.filter { $0.amount > 0 } : []
        var e = editing ?? Expense(title: "", amount: 0, currency: currency, date: date, category: category, groupId: groupId,
                                   paid: [:], owed: [:], createdBy: createdBy)
        e.title = title.trimmingCharacters(in: .whitespaces)
        e.amount = total
        e.currency = currency
        e.date = date
        e.category = category
        e.groupId = groupId
        e.paid = paid
        e.owed = owed
        e.method = method
        e.splitInputs = inputs
        e.items = parsedItems
        e.notes = notes
        if e.recurrence != recurrence { e.nextOccurrence = nil }
        e.recurrence = recurrence
        if existingReceipt == nil { e.receiptFile = nil }
        return e
    }

    /// True when leaving would lose something the user typed.
    func isDirty() -> Bool {
        guard let e = editing else {
            return !title.trimmingCharacters(in: .whitespaces).isEmpty || !amountText.isEmpty || !notes.isEmpty || receiptImage != nil
        }
        guard let b = build(createdBy: e.createdBy) else { return true }
        return b.title != e.title || b.amount != e.amount || b.paid != e.paid || b.owed != e.owed || b.date != e.date
            || b.category != e.category || b.notes != e.notes || b.recurrence != e.recurrence || b.groupId != e.groupId
            || receiptImage != nil || existingReceipt != e.receiptFile
    }

    // MARK: Labels

    func payerSummary(_ store: AppStore) -> String {
        if multiplePayers {
            let n = (try? paidMap().get().count) ?? participantIds.filter { (Money.parse(payerTexts[$0] ?? "") ?? 0) > 0 }.count
            return n > 0 ? "\(n) people" : "Multiple people"
        }
        return store.name(singlePayer)
    }

    var splitSummary: String {
        switch method {
        case .equal:
            return included.count == participantIds.count ? "Equally" : "Equally among \(included.count)"
        default: return method.title
        }
    }
}
