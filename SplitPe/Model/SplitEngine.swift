import Foundation

struct SplitError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

enum SplitCalculator {
    /// Splits `total` evenly; leftover paise go to the first people in `ids` order.
    static func equal(total: Int, among ids: [UUID]) -> [UUID: Int] {
        guard !ids.isEmpty else { return [:] }
        let base = total / ids.count
        var rem = total - base * ids.count
        var out: [UUID: Int] = [:]
        for id in ids {
            var v = base
            if rem > 0 { v += 1; rem -= 1 } else if rem < 0 { v -= 1; rem += 1 }
            out[id] = v
        }
        return out
    }

    /// Largest-remainder split proportional to `weights`, guaranteed to sum to `total`.
    static func weighted(total: Int, weights: [UUID: Double], order: [UUID]) -> [UUID: Int] {
        let ids = order.filter { (weights[$0] ?? 0) > 0 }
        let sum = ids.reduce(0) { $0 + (weights[$1] ?? 0) }
        guard sum > 0 else { return [:] }
        var out: [UUID: Int] = [:]
        var fractions: [(UUID, Double)] = []
        var assigned = 0
        for id in ids {
            let exact = Double(total) * (weights[id] ?? 0) / sum
            let floorV = Int(exact.rounded(.down))
            out[id] = floorV
            assigned += floorV
            fractions.append((id, exact - Double(floorV)))
        }
        var left = total - assigned
        for (id, _) in fractions.sorted(by: { $0.1 > $1.1 }) where left > 0 {
            out[id, default: 0] += 1
            left -= 1
        }
        return out
    }

    static func itemized(total: Int, items: [ExpenseItem], order: [UUID]) -> Result<[UUID: Int], SplitError> {
        let valid = items.filter { $0.amount > 0 && !$0.participantIds.isEmpty }
        guard !valid.isEmpty else { return .failure(SplitError(message: "Add at least one item with people.")) }
        if items.contains(where: { $0.amount > 0 && $0.participantIds.isEmpty }) {
            return .failure(SplitError(message: "Every item needs at least one person."))
        }
        let itemsTotal = valid.reduce(0) { $0 + $1.amount }
        guard itemsTotal <= total else {
            return .failure(SplitError(message: "Items add up to more than the total."))
        }
        var subtotal: [UUID: Int] = [:]
        for item in valid {
            let ids = order.filter { item.participantIds.contains($0) }
            for (id, v) in equal(total: item.amount, among: ids) { subtotal[id, default: 0] += v }
        }
        let extra = total - itemsTotal  // tax, tip, service charge
        if extra > 0 {
            let w = subtotal.mapValues { Double($0) }
            for (id, v) in weighted(total: extra, weights: w, order: order) { subtotal[id, default: 0] += v }
        }
        return .success(subtotal)
    }
}

enum BalanceEngine {
    /// currency -> person -> net (positive = others owe them).
    static func net(_ expenses: [Expense]) -> [String: [UUID: Int]] {
        var out: [String: [UUID: Int]] = [:]
        for e in expenses {
            for id in e.involvedIds { out[e.currency, default: [:]][id, default: 0] += e.net(for: id) }
        }
        return out
    }

    /// Unsimplified, pairwise debts: each debtor owes each payer in proportion to what they paid.
    static func pairwise(_ expenses: [Expense]) -> [Debt] {
        var matrix: [String: [UUID: [UUID: Double]]] = [:]
        for e in expenses {
            let totalPaid = Double(e.paid.values.reduce(0, +))
            guard totalPaid > 0 else { continue }
            for (debtor, owe) in e.owed where owe > 0 {
                for (payer, paid) in e.paid where paid > 0 && payer != debtor {
                    matrix[e.currency, default: [:]][debtor, default: [:]][payer, default: 0] += Double(owe) * Double(paid) / totalPaid
                }
            }
        }
        var debts: [Debt] = []
        for (cur, rows) in matrix {
            var seen = Set<String>()
            let people = Set(rows.keys).union(rows.values.flatMap { $0.keys })
            for a in people {
                for b in people where a != b {
                    let key = [a.uuidString, b.uuidString].sorted().joined()
                    if seen.contains(key) { continue }
                    seen.insert(key)
                    let ab = rows[a]?[b] ?? 0
                    let ba = rows[b]?[a] ?? 0
                    let diff = Int((ab - ba).rounded())
                    if diff > 0 { debts.append(Debt(from: a, to: b, amount: diff, currency: cur)) }
                    if diff < 0 { debts.append(Debt(from: b, to: a, amount: -diff, currency: cur)) }
                }
            }
        }
        return debts.sorted { $0.amount > $1.amount }
    }

    /// "Simplify debts": minimum-ish set of payments via greedy matching of largest creditor and debtor.
    static func simplified(_ expenses: [Expense]) -> [Debt] {
        var debts: [Debt] = []
        for (cur, nets) in net(expenses) {
            var creditors = nets.filter { $0.value > 0 }.map { ($0.key, $0.value) }
            var debtors = nets.filter { $0.value < 0 }.map { ($0.key, -$0.value) }
            creditors.sort { $0.1 > $1.1 }
            debtors.sort { $0.1 > $1.1 }
            var i = 0, j = 0
            while i < creditors.count && j < debtors.count {
                let amt = min(creditors[i].1, debtors[j].1)
                if amt > 0 { debts.append(Debt(from: debtors[j].0, to: creditors[i].0, amount: amt, currency: cur)) }
                creditors[i].1 -= amt
                debtors[j].1 -= amt
                if creditors[i].1 == 0 { i += 1 }
                if debtors[j].1 == 0 { j += 1 }
            }
        }
        return debts.sorted { $0.amount > $1.amount }
    }
}
