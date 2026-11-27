import SwiftUI

// MARK: - Groups tab

struct GroupsListView: View {
    @EnvironmentObject var store: AppStore
    @State private var route: SheetRoute?
    @State private var filter = GroupFilter.all
    @State private var showArchived = false

    enum GroupFilter: String, CaseIterable, Identifiable {
        case all = "All groups", outstanding = "Outstanding balances", owe = "Groups you owe", owed = "Groups that owe you"
        var id: String { rawValue }
    }

    private var visibleGroups: [ExpenseGroup] {
        store.groups.filter { g in
            guard g.isArchived == showArchived else { return false }
            let net = store.myNet(in: g)
            switch filter {
            case .all: return true
            case .outstanding: return !net.isEmpty
            case .owe: return net.values.contains { $0 < 0 }
            case .owed: return net.values.contains { $0 > 0 }
            }
        }
    }

    var body: some View {
        NavigationView {
            ZStack(alignment: .bottomTrailing) {
                List {
                    Section {
                        OverallHeader()
                    }
                    if store.groups.isEmpty {
                        Section {
                            EmptyStateView(symbol: "person.3", title: "No groups yet",
                                           message: "Make a group for a trip, your flat or anything you share.",
                                           actionTitle: "Start a new group") { route = .newGroup }
                            Button("Explore with sample data") { store.loadSampleData() }
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                    } else {
                        Section(header: filterHeader) {
                            ForEach(visibleGroups) { g in
                                NavigationLink(destination: GroupDetailView(groupId: g.id)) {
                                    GroupRow(group: g)
                                }
                            }
                            if visibleGroups.isEmpty {
                                Text(showArchived ? "No archived groups." : "No groups match this filter.")
                                    .foregroundColor(.secondary)
                            }
                        }
                        Section {
                            Button { route = .newGroup } label: {
                                Label("Start a new group", systemImage: "plus.circle.fill")
                            }
                            .frame(minHeight: 44)
                        }
                        Color.clear.frame(height: 60).listRowBackground(Color.clear)
                    }
                }
                .listStyle(InsetGroupedListStyle())

                FloatingAddButton { route = .addExpense(ExpensePreset()) }
            }
            .navigationTitle("Groups")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Picker("Filter", selection: $filter) {
                            ForEach(GroupFilter.allCases) { Text($0.rawValue).tag($0) }
                        }
                        Toggle(isOn: $showArchived) { Label("Show archived", systemImage: "archivebox") }
                    } label: {
                        Image(systemName: "line.horizontal.3.decrease.circle")
                            .imageScale(.large)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel("Filter groups")
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button { route = .newGroup } label: { Label("New group", systemImage: "person.3") }
                        Button { route = .addFriend } label: { Label("Add friend", systemImage: "person.badge.plus") }
                        Button { route = .addExpense(ExpensePreset()) } label: { Label("Add expense", systemImage: "plus") }
                    } label: {
                        Image(systemName: "plus").imageScale(.large).frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel("Create")
                }
            }
            .sheetHost($route)
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private var filterHeader: some View {
        Text(showArchived ? "Archived" : filter.rawValue).textCase(nil).font(Typeface.ui(.footnote, .semibold))
    }
}

struct OverallHeader: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        let entries = store.overall().sorted { abs($0.value) > abs($1.value) }
        VStack(alignment: .leading, spacing: 12) {
            Text("Net balance").eyebrow()
            if let first = entries.first {
                let positive = first.value > 0
                VStack(alignment: .leading, spacing: 2) {
                    Text(Money.format(abs(first.value), first.key))
                        .font(Typeface.money(.largeTitle, .bold))
                        .foregroundColor(positive ? .owed : .owe)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    Text(positive ? "You are owed overall" : "You owe overall")
                        .font(Typeface.ui(.subheadline)).foregroundColor(.secondary)
                    ForEach(entries.dropFirst(), id: \.key) { cur, v in
                        Text("\(v > 0 ? "+ owed" : "+ you owe") \(Money.format(abs(v), cur))")
                            .font(Typeface.money(.footnote)).foregroundColor(v > 0 ? .owed : .owe)
                    }
                }
                PerforatedDivider().padding(.vertical, 2)
                HStack(alignment: .top, spacing: 16) {
                    MiniTotal(label: "Owed to you", dict: store.totalOwedToMe(), color: .owed)
                    MiniTotal(label: "You owe", dict: store.totalIOwe(), color: .owe)
                }
            } else {
                Text("All settled").font(Typeface.display(.largeTitle, .bold))
                Text("No one owes anything right now.").font(Typeface.ui(.subheadline)).foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

private struct MiniTotal: View {
    let label: String
    let dict: [String: Int]
    let color: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).eyebrow()
            Text(dict.isEmpty ? "—" : dict.sorted { $0.key < $1.key }.map { Money.format($0.value, $0.key) }.joined(separator: " + "))
                .font(Typeface.money(.body, .semibold))
                .foregroundColor(dict.isEmpty ? .secondary : .primary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct GroupRow: View {
    @EnvironmentObject var store: AppStore
    let group: ExpenseGroup
    var body: some View {
        let net = store.myNet(in: group)
        let debts = store.debts(in: group).filter { $0.from == store.me.id || $0.to == store.me.id }
        HStack(spacing: 14) {
            GroupIcon(group: group, size: 52)
            VStack(alignment: .leading, spacing: 3) {
                Text(group.name).font(Typeface.ui(.headline, .semibold)).lineLimit(1)
                if debts.isEmpty {
                    Text(store.expenses(inGroup: group.id).isEmpty ? "No expenses" : "settled up")
                        .font(Typeface.ui(.footnote)).foregroundColor(.secondary)
                } else {
                    ForEach(debts.prefix(1)) { d in
                        Text(debtLine(d)).font(Typeface.ui(.footnote)).foregroundColor(.secondary).lineLimit(1).minimumScaleFactor(0.85)
                    }
                    if debts.count > 1 { Text("+ \(debts.count - 1) more").font(Typeface.ui(.footnote)).foregroundColor(.secondary) }
                }
            }
            Spacer(minLength: 8)
            BalanceBadge(dict: net)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    private func debtLine(_ d: Debt) -> String {
        d.to == store.me.id
            ? "\(store.name(d.from)) owes you \(Money.format(d.amount, d.currency))"
            : "You owe \(store.name(d.to)) \(Money.format(d.amount, d.currency))"
    }
}

// MARK: - Group detail

struct GroupDetailView: View {
    @EnvironmentObject var store: AppStore
    let groupId: UUID
    @State private var route: SheetRoute?
    @State private var search = ""

    var body: some View {
        if let group = store.group(groupId) {
            content(group)
        } else {
            EmptyStateView(symbol: "person.3", title: "Group deleted", message: "This group no longer exists.")
        }
    }

    private func content(_ group: ExpenseGroup) -> some View {
        let all = store.expenses(inGroup: group.id)
        let filtered = search.isEmpty ? all : all.filter {
            $0.title.localizedCaseInsensitiveContains(search) || $0.notes.localizedCaseInsensitiveContains(search) || $0.category.title.localizedCaseInsensitiveContains(search)
        }
        let months = Dictionary(grouping: filtered) { Fmt.monthYear.string(from: $0.date) }
        let monthOrder = filtered.map { Fmt.monthYear.string(from: $0.date) }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }

        return ZStack(alignment: .bottomTrailing) {
            List {
                Section {
                    GroupHeader(group: group, route: $route)
                }
                if all.isEmpty {
                    Section {
                        EmptyStateView(symbol: "doc.text.magnifyingglass", title: "No expenses yet",
                                       message: "Add the first expense — the group’s balances update instantly.",
                                       actionTitle: "Add an expense") { route = .addExpense(ExpensePreset(groupId: group.id)) }
                    }
                } else {
                    Section {
                        SearchField(prompt: "Search expenses", text: $search)
                            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                            .listRowBackground(Color.clear)
                    }
                    ForEach(monthOrder, id: \.self) { month in
                        Section(header: Text(month).textCase(nil).font(Typeface.ui(.footnote, .semibold))) {
                            ForEach(months[month] ?? []) { e in
                                NavigationLink(destination: ExpenseDetailView(expenseId: e.id)) {
                                    ExpenseRow(expense: e)
                                }
                                .contextMenu {
                                    Button { route = .editExpense(e) } label: { Label("Edit", systemImage: "pencil") }
                                    Button { store.deleteExpense(e) } label: { Label("Delete", systemImage: "trash") }
                                }
                            }
                            .onDelete { idx in
                                let list = months[month] ?? []
                                idx.map { list[$0] }.forEach(store.deleteExpense)
                            }
                        }
                    }
                    if filtered.isEmpty {
                        NoResultsRow(query: search) { search = "" }
                    }
                    Color.clear.frame(height: 60).listRowBackground(Color.clear)
                }
            }
            .listStyle(InsetGroupedListStyle())

            FloatingAddButton { route = .addExpense(ExpensePreset(groupId: group.id)) }
        }
        .navigationTitle(group.name)
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                Button {
                    if let url = store.csv(for: group) { route = .share([url]) }
                } label: {
                    Image(systemName: "square.and.arrow.up").frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel("Export as CSV")
                Button { route = .groupSettings(group.id) } label: {
                    Image(systemName: "gearshape").frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel("Group settings")
            }
        }
        .sheetHost($route)
    }
}

private struct GroupHeader: View {
    @EnvironmentObject var store: AppStore
    let group: ExpenseGroup
    @Binding var route: SheetRoute?

    var body: some View {
        let mine = store.debts(in: group).filter { $0.from == store.me.id || $0.to == store.me.id }
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                GroupIcon(group: group, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(group.memberIds.count) people · \(group.type.title)").font(Typeface.ui(.subheadline, .medium))
                    Text(group.simplifyDebts ? "Debts simplified" : "Debts not simplified").font(Typeface.ui(.caption)).foregroundColor(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
            VStack(alignment: .leading, spacing: 4) {
                if mine.isEmpty {
                    Text("You are all settled up in this group.").font(Typeface.ui(.subheadline)).foregroundColor(.secondary)
                } else {
                    ForEach(mine.prefix(3)) { d in
                        if d.to == store.me.id {
                            (Text(store.name(d.from, full: true)) + Text(" owes you ") + Text(Money.format(d.amount, d.currency)).bold())
                                .font(Typeface.ui(.subheadline)).foregroundColor(.owed)
                        } else {
                            (Text("You owe \(store.name(d.to, full: true)) ") + Text(Money.format(d.amount, d.currency)).bold())
                                .font(Typeface.ui(.subheadline)).foregroundColor(.owe)
                        }
                    }
                    if mine.count > 3 {
                        Button("+ \(mine.count - 3) more · See all balances") { push = .balances }
                            .font(Typeface.ui(.footnote, .semibold))
                            .buttonStyle(BorderlessButtonStyle())
                            .frame(minHeight: 44)
                    }
                }
            }
            // Plain buttons drive hidden links: several NavigationLinks in one list row misfire on iOS 14.
            HStack(spacing: 8) {
                Button { route = .settleUp(nil, groupId: group.id, friendId: nil) } label: {
                    ActionTile(symbol: "arrow.left.arrow.right", title: "Settle up")
                }
                Button { push = .balances } label: { ActionTile(symbol: "scalemass", title: "Balances") }
                Button { push = .totals } label: { ActionTile(symbol: "chart.bar", title: "Totals") }
                Button { push = .notes } label: { ActionTile(symbol: "note.text", title: "Notes") }
            }
            .buttonStyle(BorderlessButtonStyle())
            .padding(.top, 4)
        }
        .padding(.vertical, 6)
        .background(
            ZStack {
                NavigationLink(destination: GroupBalancesView(groupId: group.id), tag: Push.balances, selection: $push) { EmptyView() }
                NavigationLink(destination: GroupTotalsView(groupId: group.id), tag: Push.totals, selection: $push) { EmptyView() }
                NavigationLink(destination: WhiteboardView(groupId: group.id), tag: Push.notes, selection: $push) { EmptyView() }
            }
            .opacity(0)
            .accessibilityHidden(true)
        )
    }

    enum Push: Hashable { case balances, totals, notes }
    @State private var push: Push?
}

struct ExpenseRow: View {
    @EnvironmentObject var store: AppStore
    let expense: Expense
    var showGroup = false

    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 0) {
                Text(Fmt.monthShort.string(from: expense.date)).font(Typeface.ui(.caption2)).foregroundColor(.secondary)
                Text(Fmt.day.string(from: expense.date)).font(Typeface.money(.title3, .semibold)).foregroundColor(.secondary)
            }
            .frame(width: 30)
            .accessibilityHidden(true)

            CategoryIcon(category: expense.category, size: 36)

            VStack(alignment: .leading, spacing: 2) {
                Text(titleText).font(Typeface.ui(.body, .medium)).lineLimit(expense.isPayment ? 2 : 1)
                Text(subtitle).font(Typeface.ui(.footnote)).foregroundColor(.secondary).lineLimit(1).minimumScaleFactor(0.85)
                if showGroup, let g = store.group(expense.groupId) {
                    Text(g.name).font(Typeface.ui(.caption)).foregroundColor(.secondary)
                }
            }
            Spacer(minLength: 6)
            if !expense.isPayment { impact }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var titleText: String {
        guard expense.isPayment else { return expense.title }
        let from = expense.payerIds.first.map { store.name($0, full: true) } ?? "Someone"
        let to = expense.paymentRecipient.map { store.name($0, full: true) } ?? "someone"
        return "\(from) paid \(to) \(Money.format(expense.amount, expense.currency))"
    }

    private var subtitle: String {
        if expense.isPayment { return expense.paymentNote.isEmpty ? "Payment" : expense.paymentNote }
        let payers = expense.payerIds
        let who = payers.count == 1 ? store.name(payers[0]) : "\(payers.count) people"
        let verb = who == "You" ? "paid" : "paid"
        let rec = expense.recurrence != .none ? " · repeats" : ""
        return "\(who) \(verb) \(Money.format(expense.amount, expense.currency))\(rec)"
    }

    @ViewBuilder private var impact: some View {
        let n = expense.net(for: store.me.id)
        VStack(alignment: .trailing, spacing: 2) {
            if n > 0 {
                Text("you lent").font(Typeface.ui(.caption)).foregroundColor(.owed)
                Text(Money.format(n, expense.currency)).font(Typeface.money(.subheadline, .semibold)).foregroundColor(.owed)
            } else if n < 0 {
                Text("you owe").font(Typeface.ui(.caption)).foregroundColor(.owe)
                Text(Money.format(-n, expense.currency)).font(Typeface.money(.subheadline, .semibold)).foregroundColor(.owe)
            } else {
                Text("not involved").font(Typeface.ui(.caption)).foregroundColor(.secondary)
            }
        }
    }
}

// MARK: - Balances

struct GroupBalancesView: View {
    @EnvironmentObject var store: AppStore
    let groupId: UUID
    @State private var route: SheetRoute?

    var body: some View {
        guard let group = store.group(groupId) else { return AnyView(EmptyView()) }
        let nets = BalanceEngine.net(store.expenses(inGroup: group.id))
        let debts = store.debts(in: group)
        return AnyView(
            List {
                Section(header: Text("Members").textCase(nil)) {
                    ForEach(group.memberIds, id: \.self) { id in
                        let dict = nets.compactMapValues { $0[id] }.filter { $0.value != 0 }
                        HStack(spacing: 12) {
                            Avatar(person: store.person(id), size: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.person(id)?.name ?? "Unknown").font(Typeface.ui(.body, .medium))
                                if dict.isEmpty {
                                    Text("settled up").font(Typeface.ui(.footnote)).foregroundColor(.secondary)
                                } else {
                                    ForEach(dict.sorted { $0.key < $1.key }, id: \.key) { cur, v in
                                        Text(v > 0 ? "gets back \(Money.format(v, cur)) in total" : "owes \(Money.format(-v, cur)) in total")
                                            .font(Typeface.ui(.footnote)).foregroundColor(v > 0 ? .owed : .owe)
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                Section(header: Text(group.simplifyDebts ? "Suggested payments (simplified)" : "Who owes whom").textCase(nil),
                        footer: Text(group.simplifyDebts ? "Simplify debts is on, so balances are combined into the fewest payments. Change this in group settings." : "Turn on Simplify debts in group settings to reduce the number of payments.")) {
                    if debts.isEmpty { Text("Everyone is settled up.").foregroundColor(.secondary) }
                    ForEach(debts) { d in
                        DebtRow(debt: d, groupName: group.name) {
                            route = .settleUp(SettlePreset(from: d.from, to: d.to, amount: d.amount, currency: d.currency, groupId: group.id), groupId: group.id, friendId: nil)
                        } remind: { items in
                            route = .share(items)
                        }
                    }
                }
            }
            .listStyle(InsetGroupedListStyle())
            .navigationTitle("Balances")
            .sheetHost($route)
        )
    }
}

struct DebtRow: View {
    @EnvironmentObject var store: AppStore
    let debt: Debt
    var groupName: String?
    let settle: () -> Void
    let remind: ([Any]) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Avatar(person: store.person(debt.from), size: 32)
                Image(systemName: "arrow.right").font(Typeface.ui(.footnote, .bold)).foregroundColor(.secondary)
                Avatar(person: store.person(debt.to), size: 32)
                (Text(store.name(debt.from, full: true)) + Text(debt.from == store.me.id ? " owe " : " owes ") + Text(debt.to == store.me.id ? "you" : store.name(debt.to, full: true)))
                    .font(Typeface.ui(.subheadline))
                    .lineLimit(2)
                Spacer(minLength: 4)
                Text(Money.format(debt.amount, debt.currency))
                    .font(Typeface.money(.body, .semibold))
                    .foregroundColor(debt.to == store.me.id ? .owed : (debt.from == store.me.id ? .owe : .primary))
            }
            if debt.from == store.me.id || debt.to == store.me.id {
                HStack(spacing: 8) {
                    Button(debt.from == store.me.id ? "Pay now" : "Record payment", action: settle)
                        .buttonStyle(SecondaryButtonStyle())
                    if debt.to == store.me.id {
                        Button("Remind") { remind([Reminder.text(store: store, debt: debt, groupName: groupName)]) }
                            .buttonStyle(SecondaryButtonStyle())
                    }
                }
            } else {
                Button("Record payment", action: settle).buttonStyle(SecondaryButtonStyle())
            }
        }
        .padding(.vertical, 6)
    }
}

enum Reminder {
    static func text(store: AppStore, debt: Debt, groupName: String?) -> String {
        let who = store.person(debt.from)?.firstName ?? "there"
        let amt = Money.format(debt.amount, debt.currency)
        var s = "Hi \(who)! Friendly reminder from SplitPe: you owe me \(amt)"
        if let g = groupName { s += " for “\(g)”" }
        s += "."
        if debt.currency == "INR", UPI.isValidVPA(store.me.upiId) {
            let req = UPIRequest(payeeVPA: store.me.upiId, payeeName: store.me.name, amountMinor: debt.amount, note: groupName ?? "SplitPe")
            s += "\n\nPay via UPI to \(store.me.upiId)"
            if let url = req.genericURL { s += "\n\(url.absoluteString)" }
        }
        return s
    }
}

// MARK: - Totals

struct GroupTotalsView: View {
    @EnvironmentObject var store: AppStore
    let groupId: UUID
    @State private var period = 2

    var body: some View {
        guard let group = store.group(groupId) else { return AnyView(EmptyView()) }
        let cal = Calendar.current
        let now = Date()
        let all = store.expenses(inGroup: group.id).filter { !$0.isPayment && $0.currency == group.currency }
        let list: [Expense] = all.filter { e in
            switch period {
            case 0: return cal.isDate(e.date, equalTo: now, toGranularity: .month)
            case 1:
                guard let last = cal.date(byAdding: .month, value: -1, to: now) else { return false }
                return cal.isDate(e.date, equalTo: last, toGranularity: .month)
            default: return true
            }
        }
        let total = list.reduce(0) { $0 + $1.amount }
        let myPaid = list.reduce(0) { $0 + ($1.paid[store.me.id] ?? 0) }
        let myShare = list.reduce(0) { $0 + ($1.owed[store.me.id] ?? 0) }
        var byCat: [Category: Int] = [:]
        for e in list { byCat[e.category, default: 0] += e.amount }
        let cats = byCat.sorted { $0.value > $1.value }
        let maxCat = cats.first?.value ?? 1

        return AnyView(
            List {
                Section {
                    Picker("Period", selection: $period) {
                        Text("This month").tag(0)
                        Text("Last month").tag(1)
                        Text("All time").tag(2)
                    }
                    .pickerStyle(SegmentedPickerStyle())
                    .padding(.vertical, 4)
                }
                Section(footer: Text("Totals include \(group.currency) expenses only; payments are excluded.")) {
                    TotalRow(label: "Total group spending", value: Money.format(total, group.currency), emphasized: true)
                    TotalRow(label: "Total you paid for", value: Money.format(myPaid, group.currency))
                    TotalRow(label: "Your total share", value: Money.format(myShare, group.currency))
                }
                Section(header: Text("Spending by category").textCase(nil)) {
                    if cats.isEmpty { Text("No spending in this period.").foregroundColor(.secondary) }
                    ForEach(cats, id: \.key) { cat, amt in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                CategoryIcon(category: cat, size: 28)
                                Text(cat.title).font(Typeface.ui(.subheadline))
                                Spacer()
                                Text(Money.format(amt, group.currency)).font(Typeface.money(.subheadline, .semibold))
                            }
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color.tile)
                                    Capsule().fill(Color.primary.opacity(0.85))
                                        .frame(width: max(6, geo.size.width * CGFloat(amt) / CGFloat(maxCat)))
                                }
                            }
                            .frame(height: 8)
                            .accessibilityHidden(true)
                        }
                        .padding(.vertical, 4)
                        .accessibilityElement(children: .combine)
                    }
                }
                Section(header: Text("Who paid").textCase(nil)) {
                    ForEach(group.memberIds, id: \.self) { id in
                        let paid = list.reduce(0) { $0 + ($1.paid[id] ?? 0) }
                        HStack {
                            Avatar(person: store.person(id), size: 28)
                            Text(store.person(id)?.name ?? "?").font(Typeface.ui(.subheadline))
                            Spacer()
                            Text(Money.format(paid, group.currency)).font(Typeface.money(.subheadline)).foregroundColor(.secondary)
                        }
                    }
                }
            }
            .listStyle(InsetGroupedListStyle())
            .navigationTitle("Totals")
        )
    }
}

private struct TotalRow: View {
    let label: String
    let value: String
    var emphasized = false
    var body: some View {
        HStack {
            Text(label).font(emphasized ? Typeface.ui(.body, .semibold) : Typeface.ui(.body))
            Spacer()
            Text(value).font((emphasized ? Typeface.money(.title3, .bold) : Typeface.money(.body, .medium)))
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Whiteboard

struct WhiteboardView: View {
    @EnvironmentObject var store: AppStore
    let groupId: UUID
    @State private var text = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Notes everyone in the group can see — wifi passwords, house rules, trip plans.")
                .font(Typeface.ui(.footnote)).foregroundColor(.secondary)
            TextEditor(text: $text)
                .padding(8)
                .background(Color.cardBG)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(16)
        .background(Color.groupedBG.ignoresSafeArea())
        .navigationTitle("Whiteboard")
        .onAppear { text = store.group(groupId)?.whiteboard ?? "" }
        .onDisappear {
            if var g = store.group(groupId), g.whiteboard != text { g.whiteboard = text; store.updateGroup(g) }
        }
    }
}

// MARK: - New group

struct NewGroupView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.presentationMode) private var presentationMode
    @State private var name = ""
    @State private var type: GroupType = .trip
    @State private var currency = "INR"
    @State private var members: Set<UUID> = []
    @State private var newFriend = ""
    @State private var didAppear = false

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Group name")) {
                    TextField("e.g. Goa Trip", text: $name)
                        .font(Typeface.ui(.title3))
                        .frame(minHeight: 44)
                }
                Section(header: Text("Type")) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                        ForEach(GroupType.allCases) { t in
                            Button { type = t; Haptics.selection() } label: {
                                VStack(spacing: 6) {
                                    Image(systemName: t.symbol).font(Typeface.ui(.title3))
                                    Text(t.title).font(Typeface.ui(.caption))
                                }
                                .frame(maxWidth: .infinity, minHeight: 64)
                                .foregroundColor(type == t ? .onBrand : .primary)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(type == t ? Color.brand : Color.tile))
                            }
                            .buttonStyle(PlainButtonStyle())
                            .accessibilityAddTraits(type == t ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section(header: Text("Currency")) {
                    Picker("Currency", selection: $currency) {
                        ForEach(Money.currencies, id: \.self) { Text("\($0) (\(Money.symbol($0)))").tag($0) }
                    }
                }
                Section(header: Text("Members"), footer: Text("You’re added automatically.")) {
                    ForEach(store.sortedFriends) { f in
                        Button {
                            if members.contains(f.id) { members.remove(f.id) } else { members.insert(f.id) }
                            Haptics.selection()
                        } label: {
                            HStack {
                                Avatar(person: f, size: 32)
                                Text(f.name).foregroundColor(.primary)
                                Spacer()
                                Image(systemName: members.contains(f.id) ? "checkmark.circle.fill" : "circle")
                                    .foregroundColor(members.contains(f.id) ? .brand : Color(.tertiaryLabel))
                                    .imageScale(.large)
                            }
                        }
                        .accessibilityAddTraits(members.contains(f.id) ? .isSelected : [])
                    }
                    HStack {
                        TextField("Add someone new by name", text: $newFriend)
                        Button("Add") {
                            let p = store.addFriend(name: newFriend)
                            members.insert(p.id)
                            newFriend = ""
                        }
                        .disabled(newFriend.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
            .navigationTitle("New group")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { presentationMode.wrappedValue.dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        store.createGroup(name: name.trimmingCharacters(in: .whitespaces), type: type, members: Array(members), currency: currency)
                        Haptics.success()
                        presentationMode.wrappedValue.dismiss()
                    }
                    .font(Typeface.ui(.body, .semibold))
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if !didAppear { currency = store.settings.defaultCurrency; didAppear = true }
            }
        }
    }
}

// MARK: - Group settings

struct GroupSettingsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.presentationMode) private var presentationMode
    let groupId: UUID
    @State private var draft: ExpenseGroup?
    @State private var newFriend = ""
    @State private var confirmDelete = false
    @State private var useDefaultSplit = false

    var body: some View {
        NavigationView {
            Group {
                if let binding = Binding($draft) {
                    form(binding)
                } else {
                    Color.clear
                }
            }
            .navigationTitle("Group settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { presentationMode.wrappedValue.dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if var d = draft {
                            d.name = d.name.trimmingCharacters(in: .whitespaces)
                            if !useDefaultSplit { d.defaultShares = nil }
                            store.updateGroup(d)
                        }
                        presentationMode.wrappedValue.dismiss()
                    }
                    .font(Typeface.ui(.body, .semibold))
                    .disabled((draft?.name.trimmingCharacters(in: .whitespaces).isEmpty) ?? true)
                }
            }
        }
        .onAppear {
            if draft == nil {
                draft = store.group(groupId)
                useDefaultSplit = draft?.defaultShares != nil
            }
        }
    }

    private func form(_ g: Binding<ExpenseGroup>) -> some View {
        Form {
            Section(header: Text("Group")) {
                TextField("Group name", text: g.name)
                Picker("Type", selection: g.type) {
                    ForEach(GroupType.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                }
                Picker("Currency", selection: g.currency) {
                    ForEach(Money.currencies, id: \.self) { Text($0).tag($0) }
                }
            }

            Section(header: Text("Members")) {
                ForEach(g.wrappedValue.memberIds, id: \.self) { id in
                    HStack {
                        Avatar(person: store.person(id), size: 32)
                        VStack(alignment: .leading) {
                            Text(store.person(id)?.name ?? "?")
                            if let upi = store.person(id)?.upiId, !upi.isEmpty {
                                Text(upi).font(Typeface.ui(.caption)).foregroundColor(.secondary)
                            }
                        }
                        Spacer()
                        if store.canRemoveMember(id, from: g.wrappedValue) {
                            Button {
                                g.wrappedValue.memberIds.removeAll { $0 == id }
                            } label: {
                                Image(systemName: "minus.circle.fill").foregroundColor(.red).imageScale(.large)
                            }
                            .buttonStyle(BorderlessButtonStyle())
                            .accessibilityLabel("Remove \(store.person(id)?.name ?? "member")")
                        }
                    }
                }
                let others = store.sortedFriends.filter { !g.wrappedValue.memberIds.contains($0.id) }
                if !others.isEmpty {
                    Menu {
                        ForEach(others) { f in
                            Button(f.name) { g.wrappedValue.memberIds.append(f.id) }
                        }
                    } label: {
                        Label("Add a friend", systemImage: "person.crop.circle.badge.plus")
                    }
                }
                HStack {
                    TextField("Add someone new by name", text: $newFriend)
                    Button("Add") {
                        let p = store.addFriend(name: newFriend)
                        g.wrappedValue.memberIds.append(p.id)
                        newFriend = ""
                    }
                    .disabled(newFriend.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }

            Section(footer: Text("Combines debts so the group needs fewer payments. Example: if Rahul owes you ₹100 and you owe Priya ₹100, Rahul pays Priya directly.")) {
                Toggle("Simplify group debts", isOn: g.simplifyDebts)
            }

            Section(footer: Text("New expenses in this group will be split by these shares, e.g. 2 for a couple.")) {
                Toggle("Default split by shares", isOn: $useDefaultSplit)
                if useDefaultSplit {
                    ForEach(g.wrappedValue.memberIds, id: \.self) { id in
                        Stepper(value: Binding(get: { g.wrappedValue.defaultShares?[id] ?? 1 },
                                               set: { v in
                                                   var s = g.wrappedValue.defaultShares ?? [:]
                                                   s[id] = v
                                                   g.wrappedValue.defaultShares = s
                                               }), in: 0...10, step: 1) {
                            Text("\(store.person(id)?.firstName ?? "?"): \(Int(g.wrappedValue.defaultShares?[id] ?? 1)) share(s)")
                        }
                    }
                }
            }

            Section {
                Toggle(isOn: g.isArchived) { Label("Archive group", systemImage: "archivebox") }
            }

            Section(footer: Text(store.groupIsSettled(g.wrappedValue) ? "" : "This group still has unsettled balances. Deleting it removes all its expenses.")) {
                Button("Delete group") { confirmDelete = true }
                    .foregroundColor(.red)
            }
        }
        .alert(isPresented: $confirmDelete) {
            Alert(title: Text("Delete “\(g.wrappedValue.name)”?"),
                  message: Text("All expenses and payments in this group will be removed. This can’t be undone."),
                  primaryButton: .destructive(Text("Delete group")) {
                      if let real = store.group(groupId) { store.deleteGroup(real) }
                      presentationMode.wrappedValue.dismiss()
                  },
                  secondaryButton: .cancel(Text("Keep group")))
        }
    }
}
