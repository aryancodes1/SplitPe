import SwiftUI
import UIKit

private struct Snapshot: Codable {
    var me: Person
    var friends: [Person]
    var groups: [ExpenseGroup]
    var expenses: [Expense]
    var activities: [Activity]
    var settings: AppSettings
}

final class AppStore: ObservableObject {
    @Published var me: Person
    @Published var friends: [Person]
    @Published var groups: [ExpenseGroup]
    @Published var expenses: [Expense]
    @Published var activities: [Activity]
    @Published var settings: AppSettings
    @Published var pendingUndo: UndoItem?

    struct UndoItem: Identifiable {
        let id = UUID()
        let expense: Expense
        let message: String
        let date = Date()
    }

    private static let saveQueue = DispatchQueue(label: "splitpe.save", qos: .utility)
    private static var docs: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    private static var storeURL: URL { docs.appendingPathComponent("splitpe.json") }
    static var receiptsDir: URL {
        let url = docs.appendingPathComponent("receipts", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    init() {
        if let data = try? Data(contentsOf: Self.storeURL),
           let snap = try? JSONDecoder().decode(Snapshot.self, from: data) {
            me = snap.me
            friends = snap.friends
            groups = snap.groups
            expenses = snap.expenses
            activities = snap.activities
            settings = snap.settings
        } else {
            me = Person(name: "")
            friends = []
            groups = []
            expenses = []
            activities = []
            settings = AppSettings()
        }
        processRecurring()
    }

    func save() {
        let snap = Snapshot(me: me, friends: friends, groups: groups, expenses: expenses, activities: activities, settings: settings)
        // Serial queue: writes land in the order they were made, so the newest snapshot always wins.
        Self.saveQueue.async {
            if let data = try? JSONEncoder().encode(snap) {
                try? data.write(to: Self.storeURL, options: .atomic)
            }
        }
    }

    // MARK: Lookup

    func person(_ id: UUID) -> Person? {
        id == me.id ? me : friends.first { $0.id == id }
    }

    /// "You" for the current user, otherwise first name.
    func name(_ id: UUID, full: Bool = false) -> String {
        if id == me.id { return "You" }
        guard let p = person(id) else { return "Someone" }
        return full ? p.name : p.firstName
    }

    func group(_ id: UUID?) -> ExpenseGroup? {
        guard let id = id else { return nil }
        return groups.first { $0.id == id }
    }

    func expense(_ id: UUID?) -> Expense? {
        guard let id = id else { return nil }
        return expenses.first { $0.id == id }
    }

    var sortedFriends: [Person] { friends.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending } }

    func expenses(inGroup id: UUID?) -> [Expense] {
        expenses.filter { $0.groupId == id }.sorted { $0.date == $1.date ? $0.createdAt > $1.createdAt : $0.date > $1.date }
    }

    func sharedExpenses(with friendId: UUID) -> [Expense] {
        expenses.filter { $0.involvedIds.contains(friendId) && $0.involvedIds.contains(me.id) }
            .sorted { $0.date > $1.date }
    }

    // MARK: Balances

    func debts(in group: ExpenseGroup) -> [Debt] {
        let ex = expenses(inGroup: group.id)
        return group.simplifyDebts ? BalanceEngine.simplified(ex) : BalanceEngine.pairwise(ex)
    }

    func nonGroupDebts() -> [Debt] { BalanceEngine.pairwise(expenses(inGroup: nil)) }

    func allDebts() -> [Debt] { groups.flatMap { debts(in: $0) } + nonGroupDebts() }

    /// Positive = friend owes you. Keyed by currency.
    func balance(withFriend friendId: UUID) -> [String: Int] {
        var out: [String: Int] = [:]
        for d in allDebts() {
            if d.from == friendId && d.to == me.id { out[d.currency, default: 0] += d.amount }
            if d.from == me.id && d.to == friendId { out[d.currency, default: 0] -= d.amount }
        }
        return out.filter { $0.value != 0 }
    }

    /// Per-group balance between you and a friend.
    func balance(withFriend friendId: UUID, in group: ExpenseGroup?) -> [String: Int] {
        let ds = group.map { debts(in: $0) } ?? nonGroupDebts()
        var out: [String: Int] = [:]
        for d in ds {
            if d.from == friendId && d.to == me.id { out[d.currency, default: 0] += d.amount }
            if d.from == me.id && d.to == friendId { out[d.currency, default: 0] -= d.amount }
        }
        return out.filter { $0.value != 0 }
    }

    /// Your net in a group, by currency (positive = you are owed).
    func myNet(in group: ExpenseGroup) -> [String: Int] {
        var out: [String: Int] = [:]
        for (cur, nets) in BalanceEngine.net(expenses(inGroup: group.id)) {
            if let v = nets[me.id], v != 0 { out[cur] = v }
        }
        return out
    }

    func overall() -> [String: Int] {
        var out: [String: Int] = [:]
        for d in allDebts() {
            if d.to == me.id { out[d.currency, default: 0] += d.amount }
            if d.from == me.id { out[d.currency, default: 0] -= d.amount }
        }
        return out.filter { $0.value != 0 }
    }

    func totalOwedToMe() -> [String: Int] {
        var out: [String: Int] = [:]
        for f in friends { for (c, v) in balance(withFriend: f.id) where v > 0 { out[c, default: 0] += v } }
        return out
    }

    func totalIOwe() -> [String: Int] {
        var out: [String: Int] = [:]
        for f in friends { for (c, v) in balance(withFriend: f.id) where v < 0 { out[c, default: 0] += -v } }
        return out
    }

    // MARK: Mutations — profile

    func completeOnboarding(name: String, upi: String, phone: String, currency: String) {
        me.name = name.trimmingCharacters(in: .whitespaces)
        me.upiId = upi.trimmingCharacters(in: .whitespaces).lowercased()
        me.phone = phone
        settings.defaultCurrency = currency
        settings.onboarded = true
        save()
    }

    func updateMe(_ p: Person) { me = p; save() }

    // MARK: Friends

    @discardableResult
    func addFriend(name: String, phone: String = "", email: String = "", upi: String = "") -> Person {
        let p = Person(name: name.trimmingCharacters(in: .whitespaces), phone: phone, email: email,
                       upiId: upi.trimmingCharacters(in: .whitespaces).lowercased())
        friends.append(p)
        log(.friendAdded, "You added \(p.name)")
        save()
        return p
    }

    func updateFriend(_ p: Person) {
        if let i = friends.firstIndex(where: { $0.id == p.id }) { friends[i] = p; save() }
    }

    func canDeleteFriend(_ id: UUID) -> Bool {
        balance(withFriend: id).isEmpty && !groups.contains { $0.memberIds.contains(id) }
    }

    func deleteFriend(_ id: UUID) {
        friends.removeAll { $0.id == id }
        expenses.removeAll { $0.groupId == nil && $0.involvedIds.contains(id) && $0.involvedIds.count <= 2 }
        save()
    }

    // MARK: Groups

    @discardableResult
    func createGroup(name: String, type: GroupType, members: [UUID], currency: String) -> ExpenseGroup {
        var ids = [me.id]
        ids.append(contentsOf: members.filter { $0 != me.id })
        let g = ExpenseGroup(name: name, type: type, memberIds: ids, currency: currency)
        groups.insert(g, at: 0)
        log(.groupCreated, "You created the group “\(name)”", groupId: g.id)
        save()
        return g
    }

    func updateGroup(_ g: ExpenseGroup) {
        if let i = groups.firstIndex(where: { $0.id == g.id }) {
            groups[i] = g
            save()
        }
    }

    func deleteGroup(_ g: ExpenseGroup) {
        groups.removeAll { $0.id == g.id }
        expenses.removeAll { $0.groupId == g.id }
        log(.groupDeleted, "You deleted the group “\(g.name)”")
        save()
    }

    func groupIsSettled(_ g: ExpenseGroup) -> Bool { debts(in: g).isEmpty }

    func canRemoveMember(_ id: UUID, from g: ExpenseGroup) -> Bool {
        id != me.id && !expenses(inGroup: g.id).contains { $0.involvedIds.contains(id) }
    }

    // MARK: Expenses

    func upsert(_ e: Expense, receipt: UIImage?) {
        var e = e
        if let img = receipt, let data = img.jpegData(compressionQuality: 0.7) {
            let file = "\(e.id.uuidString).jpg"
            try? data.write(to: Self.receiptsDir.appendingPathComponent(file), options: .atomic)
            e.receiptFile = file
        }
        if e.recurrence != .none && e.nextOccurrence == nil { e.nextOccurrence = e.recurrence.next(after: e.date) }
        if e.recurrence == .none { e.nextOccurrence = nil }
        let where_ = group(e.groupId).map { " in “\($0.name)”" } ?? ""
        if let i = expenses.firstIndex(where: { $0.id == e.id }) {
            e.updatedAt = Date()
            expenses[i] = e
            log(.expenseEdited, "You updated “\(e.title)”\(where_)", detail: Money.format(e.amount, e.currency), groupId: e.groupId, expenseId: e.id)
        } else {
            expenses.append(e)
            if e.isPayment {
                let to = e.paymentRecipient.map { name($0, full: true) } ?? "someone"
                let from = e.payerIds.first.map { name($0, full: true) } ?? "Someone"
                log(.payment, "\(from) paid \(to)\(where_)", detail: Money.format(e.amount, e.currency) + (e.paymentNote.isEmpty ? "" : " · \(e.paymentNote)"), groupId: e.groupId, expenseId: e.id)
            } else {
                log(.expenseAdded, "You added “\(e.title)”\(where_)", detail: myImpactText(e), groupId: e.groupId, expenseId: e.id)
            }
        }
        save()
    }

    /// Removes at once and offers Undo (routine, reversible) instead of an "Are you sure?" alert.
    func deleteExpense(_ e: Expense) {
        finalizePendingDelete()
        expenses.removeAll { $0.id == e.id }
        log(.expenseDeleted, "You deleted “\(e.isPayment ? "Payment" : e.title)”", detail: Money.format(e.amount, e.currency), groupId: e.groupId)
        Haptics.delete()
        pendingUndo = UndoItem(expense: e, message: e.isPayment ? "Payment deleted" : "“\(e.title)” deleted")
        save()
    }

    func undoDelete() {
        guard let item = pendingUndo else { return }
        pendingUndo = nil
        if !expenses.contains(where: { $0.id == item.expense.id }) { expenses.append(item.expense) }
        activities.removeAll { $0.kind == .expenseDeleted && $0.date > item.date.addingTimeInterval(-2) }
        save()
    }

    /// Called when the Undo window closes: only now is the receipt file removed.
    func finalizePendingDelete() {
        guard let item = pendingUndo else { return }
        pendingUndo = nil
        if let f = item.expense.receiptFile { try? FileManager.default.removeItem(at: Self.receiptsDir.appendingPathComponent(f)) }
    }

    func addComment(_ text: String, to expenseId: UUID) {
        guard let i = expenses.firstIndex(where: { $0.id == expenseId }) else { return }
        expenses[i].comments.append(Comment(authorId: me.id, text: text))
        log(.comment, "You commented on “\(expenses[i].title)”", detail: text, groupId: expenses[i].groupId, expenseId: expenseId)
        save()
    }

    func deleteComment(_ commentId: UUID, from expenseId: UUID) {
        guard let i = expenses.firstIndex(where: { $0.id == expenseId }) else { return }
        expenses[i].comments.removeAll { $0.id == commentId }
        save()
    }

    func recordPayment(from: UUID, to: UUID, amount: Int, currency: String, groupId: UUID?, note: String) {
        let e = Expense(title: "Payment", amount: amount, currency: currency, date: Date(), category: .payment,
                        groupId: groupId, paid: [from: amount], owed: [to: amount], isPayment: true,
                        paymentNote: note, createdBy: me.id)
        upsert(e, receipt: nil)
    }

    func receiptImage(_ file: String?) -> UIImage? {
        guard let f = file else { return nil }
        return UIImage(contentsOfFile: Self.receiptsDir.appendingPathComponent(f).path)
    }

    /// "You lent ₹200" / "You borrowed ₹150" / "Not involved".
    func myImpactText(_ e: Expense) -> String {
        let n = e.net(for: me.id)
        if n > 0 { return "You get back \(Money.format(n, e.currency))" }
        if n < 0 { return "You owe \(Money.format(-n, e.currency))" }
        return "You are not involved"
    }

    // MARK: Recurring

    func processRecurring() {
        let now = Date()
        var changed = false
        var additions: [Expense] = []
        for i in expenses.indices {
            let rule = expenses[i].recurrence
            guard rule != .none else { continue }
            var next = expenses[i].nextOccurrence ?? rule.next(after: expenses[i].date)
            var copies: [Expense] = []
            while let n = next, n <= now, copies.count < 120 {
                var copy = expenses[i]
                copy.id = UUID()
                copy.date = n
                copy.comments = []
                copy.receiptFile = nil
                copy.createdAt = now
                copy.updatedAt = now
                copy.recurrence = .none
                copy.nextOccurrence = nil
                copies.append(copy)
                next = rule.next(after: n)
            }
            if copies.isEmpty {
                expenses[i].nextOccurrence = next
                continue
            }
            // The recurrence rule moves to the newest copy.
            copies[copies.count - 1].recurrence = rule
            copies[copies.count - 1].nextOccurrence = next
            expenses[i].recurrence = .none
            expenses[i].nextOccurrence = nil
            additions.append(contentsOf: copies)
            changed = true
        }
        if changed {
            expenses.append(contentsOf: additions)
            for a in additions {
                log(.recurring, "Recurring expense “\(a.title)” was added", detail: Money.format(a.amount, a.currency), groupId: a.groupId, expenseId: a.id)
            }
            save()
        }
    }

    // MARK: Activity

    private func log(_ kind: ActivityKind, _ text: String, detail: String = "", groupId: UUID? = nil, expenseId: UUID? = nil) {
        activities.insert(Activity(kind: kind, text: text, detail: detail, groupId: groupId, expenseId: expenseId), at: 0)
        if activities.count > 500 { activities.removeLast(activities.count - 500) }
    }

    // MARK: Export

    func csv(for group: ExpenseGroup) -> URL? {
        let members = group.memberIds
        func esc(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        var lines = [(["Date", "Description", "Category", "Cost", "Currency"] + members.map { esc(person($0)?.name ?? "?") }).joined(separator: ",")]
        for e in expenses(inGroup: group.id).reversed() {
            var row = [Fmt.csv.string(from: e.date), esc(e.isPayment ? "Payment" : e.title), esc(e.category.title), Money.plain(e.amount), e.currency]
            row += members.map { Money.plain(e.net(for: $0)) }
            lines.append(row.joined(separator: ","))
        }
        lines.append("")
        for (cur, nets) in BalanceEngine.net(expenses(inGroup: group.id)) {
            lines.append((["", "Total balance", "", "", cur] + members.map { Money.plain(nets[$0] ?? 0) }).joined(separator: ","))
        }
        let safe = group.name.components(separatedBy: CharacterSet.alphanumerics.inverted).joined(separator: "_")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safe)_\(Fmt.csv.string(from: Date())).csv")
        do { try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8); return url } catch { return nil }
    }

    func csvAll() -> URL? {
        func esc(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        var lines = ["Date,Group,Description,Category,Cost,Currency,Paid by,Your share,Your net"]
        for e in expenses.sorted(by: { $0.date < $1.date }) {
            let payers = e.payerIds.map { person($0)?.name ?? "?" }.joined(separator: " & ")
            lines.append([Fmt.csv.string(from: e.date), esc(group(e.groupId)?.name ?? "Non-group"), esc(e.title), esc(e.category.title),
                          Money.plain(e.amount), e.currency, esc(payers), Money.plain(e.owed[me.id] ?? 0), Money.plain(e.net(for: me.id))].joined(separator: ","))
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("SplitPe_export_\(Fmt.csv.string(from: Date())).csv")
        do { try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8); return url } catch { return nil }
    }

    // MARK: Reset & sample

    func resetAll() {
        for e in expenses { if let f = e.receiptFile { try? FileManager.default.removeItem(at: Self.receiptsDir.appendingPathComponent(f)) } }
        me = Person(name: "")
        friends = []
        groups = []
        expenses = []
        activities = []
        settings = AppSettings()
        save()
    }

    func loadSampleData() {
        let rahul = addFriend(name: "Rahul Sharma", phone: "", upi: "rahul@okaxis")
        let priya = addFriend(name: "Priya Nair", phone: "", upi: "priya@ybl")
        let arjun = addFriend(name: "Arjun Mehta", phone: "", upi: "")
        let cur = settings.defaultCurrency
        let goa = createGroup(name: "Goa Trip", type: .trip, members: [rahul.id, priya.id, arjun.id], currency: cur)
        let flat = createGroup(name: "Flat 302", type: .home, members: [rahul.id, priya.id], currency: cur)
        let cal = Calendar.current
        func d(_ days: Int) -> Date { cal.date(byAdding: .day, value: -days, to: Date())! }
        let all = [me.id, rahul.id, priya.id, arjun.id]
        upsert(Expense(title: "Villa booking", amount: 2400000, currency: cur, date: d(12), category: .hotel, groupId: goa.id,
                       paid: [me.id: 2400000], owed: SplitCalculator.equal(total: 2400000, among: all), createdBy: me.id), receipt: nil)
        upsert(Expense(title: "Seafood dinner", amount: 486000, currency: cur, date: d(10), category: .dining, groupId: goa.id,
                       paid: [rahul.id: 486000], owed: SplitCalculator.equal(total: 486000, among: all), createdBy: me.id), receipt: nil)
        upsert(Expense(title: "Scooter rentals", amount: 360000, currency: cur, date: d(9), category: .transport, groupId: goa.id,
                       paid: [priya.id: 200000, arjun.id: 160000], owed: SplitCalculator.equal(total: 360000, among: all), createdBy: me.id), receipt: nil)
        upsert(Expense(title: "Rent – November", amount: 4500000, currency: cur, date: d(20), category: .rent, groupId: flat.id,
                       paid: [priya.id: 4500000], owed: SplitCalculator.weighted(total: 4500000, weights: [me.id: 1, rahul.id: 1, priya.id: 1], order: [me.id, rahul.id, priya.id]),
                       method: .shares, splitInputs: [me.id: 1, rahul.id: 1, priya.id: 1], recurrence: .monthly, createdBy: me.id), receipt: nil)
        upsert(Expense(title: "Wifi bill", amount: 99900, currency: cur, date: d(5), category: .internet, groupId: flat.id,
                       paid: [me.id: 99900], owed: SplitCalculator.equal(total: 99900, among: [me.id, rahul.id, priya.id]), createdBy: me.id), receipt: nil)
        upsert(Expense(title: "Movie tickets", amount: 76000, currency: cur, date: d(2), category: .entertainment, groupId: nil,
                       paid: [arjun.id: 76000], owed: [me.id: 38000, arjun.id: 38000], createdBy: me.id), receipt: nil)
    }
}
