import SwiftUI

struct FriendsListView: View {
    @EnvironmentObject var store: AppStore
    @State private var route: SheetRoute?
    @State private var search = ""
    @State private var filter = FriendFilter.all

    enum FriendFilter: String, CaseIterable, Identifiable {
        case all = "All friends", outstanding = "Outstanding balances", owe = "Friends you owe", owed = "Friends who owe you"
        var id: String { rawValue }
    }

    var body: some View {
        let rows: [(Person, [String: Int])] = store.sortedFriends.map { ($0, store.balance(withFriend: $0.id)) }
        let visible = rows.filter { p, bal in
            if !search.isEmpty && !p.name.localizedCaseInsensitiveContains(search) { return false }
            switch filter {
            case .all: return true
            case .outstanding: return !bal.isEmpty
            case .owe: return bal.values.contains { $0 < 0 }
            case .owed: return bal.values.contains { $0 > 0 }
            }
        }
        return NavigationView {
            ZStack(alignment: .bottomTrailing) {
                List {
                    Section { OverallHeader() }
                    if store.friends.isEmpty {
                        Section {
                            EmptyStateView(symbol: "person.2", title: "No friends yet",
                                           message: "Add friends to split one-off expenses without making a group.",
                                           actionTitle: "Add a friend") { route = .addFriend }
                        }
                    } else {
                        Section {
                            SearchField(prompt: "Search friends", text: $search)
                                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                            .listRowBackground(Color.clear)
                        }
                        Section(header: Text(filter.rawValue).textCase(nil).font(Typeface.ui(.footnote, .semibold))) {
                            ForEach(visible, id: \.0.id) { p, bal in
                                NavigationLink(destination: FriendDetailView(friendId: p.id)) {
                                    HStack(spacing: 12) {
                                        Avatar(person: p, size: 44)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(p.name).font(Typeface.ui(.body, .medium))
                                            if !p.upiId.isEmpty {
                                                Text(p.upiId).font(Typeface.ui(.caption)).foregroundColor(.secondary)
                                            }
                                        }
                                        Spacer()
                                        BalanceBadge(dict: bal, owedLabel: "owes you", oweLabel: "you owe")
                                    }
                                    .padding(.vertical, 4)
                                    .accessibilityElement(children: .combine)
                                }
                            }
                            if visible.isEmpty {
                                if search.isEmpty {
                                    Text("No friends match this filter.").foregroundColor(.secondary)
                                } else {
                                    NoResultsRow(query: search) { search = "" }
                                }
                            }
                        }
                        Section {
                            Button { route = .addFriend } label: { Label("Add more friends", systemImage: "person.crop.circle.badge.plus") }
                                .frame(minHeight: 44)
                        }
                        Color.clear.frame(height: 60).listRowBackground(Color.clear)
                    }
                }
                .listStyle(InsetGroupedListStyle())
                FloatingAddButton { route = .addExpense(ExpensePreset()) }
            }
            .navigationTitle("Friends")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Picker("Filter", selection: $filter) {
                            ForEach(FriendFilter.allCases) { Text($0.rawValue).tag($0) }
                        }
                    } label: {
                        Image(systemName: "line.horizontal.3.decrease.circle").imageScale(.large).frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel("Filter friends")
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { route = .addFriend } label: {
                        Image(systemName: "person.crop.circle.badge.plus").frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel("Add friend")
                }
            }
            .sheetHost($route)
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}

struct FriendDetailView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.presentationMode) private var presentationMode
    let friendId: UUID
    @State private var route: SheetRoute?
    @State private var confirmDelete = false

    var body: some View {
        guard let friend = store.person(friendId) else {
            return AnyView(EmptyStateView(symbol: "person", title: "Friend removed", message: ""))
        }
        let bal = store.balance(withFriend: friendId)
        let lines = BalanceCopy.lines(bal, owedPrefix: "\(friend.firstName) owes you", owePrefix: "You owe \(friend.firstName)")
        let sharedGroups = store.groups.filter { $0.memberIds.contains(friendId) }
        let shared = store.sharedExpenses(with: friendId)

        return AnyView(
            ZStack(alignment: .bottomTrailing) {
                List {
                    Section {
                        VStack(spacing: 12) {
                            Avatar(person: friend, size: 76)
                            Text(friend.name).font(Typeface.display(.title2, .bold))
                            if !friend.upiId.isEmpty {
                                Label(friend.upiId, systemImage: "checkmark.seal.fill").font(Typeface.ui(.footnote)).foregroundColor(.secondary)
                            }
                            if lines.isEmpty {
                                Text("You are all settled up").font(Typeface.ui(.headline, .semibold)).foregroundColor(.secondary)
                            } else {
                                ForEach(lines.indices, id: \.self) { i in
                                    Text(lines[i].text).font(Typeface.ui(.headline, .semibold)).foregroundColor(lines[i].tone.color)
                                }
                            }
                            HStack(spacing: 8) {
                                Button("Settle up") { route = .settleUp(nil, groupId: nil, friendId: friendId) }
                                    .buttonStyle(SecondaryButtonStyle())
                                if let owed = bal.first(where: { $0.value > 0 }) {
                                    Button("Remind") {
                                        route = .share([Reminder.text(store: store, debt: Debt(from: friendId, to: store.me.id, amount: owed.value, currency: owed.key), groupName: nil)])
                                    }
                                    .buttonStyle(SecondaryButtonStyle())
                                }
                                if !friend.phone.isEmpty, let url = URL(string: "tel:\(friend.phone.filter { $0.isNumber || $0 == "+" })") {
                                    Button("Call") { UIApplication.shared.open(url) }.buttonStyle(SecondaryButtonStyle())
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                    }

                    if !sharedGroups.isEmpty {
                        Section(header: Text("Shared groups").textCase(nil)) {
                            ForEach(sharedGroups) { g in
                                let gb = store.balance(withFriend: friendId, in: g)
                                NavigationLink(destination: GroupDetailView(groupId: g.id)) {
                                    HStack(spacing: 12) {
                                        GroupIcon(group: g, size: 36)
                                        Text(g.name)
                                        Spacer()
                                        BalanceBadge(dict: gb, owedLabel: "owes you", oweLabel: "you owe")
                                    }
                                }
                            }
                        }
                    }

                    Section(header: Text("Shared expenses").textCase(nil)) {
                        if shared.isEmpty { Text("Nothing shared yet.").foregroundColor(.secondary) }
                        ForEach(shared) { e in
                            NavigationLink(destination: ExpenseDetailView(expenseId: e.id)) {
                                ExpenseRow(expense: e, showGroup: true)
                            }
                        }
                    }
                    Color.clear.frame(height: 60).listRowBackground(Color.clear)
                }
                .listStyle(InsetGroupedListStyle())

                FloatingAddButton { route = .addExpense(ExpensePreset(groupId: nil, friendIds: [friendId])) }
            }
            .navigationTitle(friend.firstName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button { route = .editFriend(friend) } label: { Label("Edit details", systemImage: "pencil") }
                        if store.canDeleteFriend(friendId) {
                            Button { confirmDelete = true } label: { Label("Remove friend", systemImage: "person.badge.minus") }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle").imageScale(.large).frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel("More")
                }
            }
            .alert(isPresented: $confirmDelete) {
                Alert(title: Text("Remove \(friend.name)?"),
                      message: Text("Your settled non-group expenses with them will be removed."),
                      primaryButton: .destructive(Text("Remove friend")) {
                          store.deleteFriend(friendId)
                          presentationMode.wrappedValue.dismiss()
                      },
                      secondaryButton: .cancel(Text("Keep")))
            }
            .sheetHost($route)
        )
    }
}

struct FriendFormView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.presentationMode) private var presentationMode
    let editing: Person?
    @State private var name = ""
    @State private var phone = ""
    @State private var email = ""
    @State private var upi = ""
    @State private var loaded = false

    private var upiOK: Bool { upi.isEmpty || UPI.isValidVPA(upi) }
    private var canSave: Bool { name.trimmingCharacters(in: .whitespaces).count >= 1 && upiOK }

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Name")) {
                    TextField("Full name", text: $name).textContentType(.name)
                }
                Section(header: Text("Contact (optional)")) {
                    TextField("Mobile number", text: $phone).keyboardType(.phonePad).textContentType(.telephoneNumber)
                    TextField("Email", text: $email).keyboardType(.emailAddress).autocapitalization(.none).disableAutocorrection(true)
                }
                Section(header: Text("UPI ID (optional)"),
                        footer: Text(upiOK ? "Add their UPI ID so you can pay them with GPay, PhonePe or Paytm in one tap." : "A UPI ID looks like name@bank.")
                            .foregroundColor(upiOK ? .secondary : .owe)) {
                    TextField("name@okicici", text: $upi)
                        .keyboardType(.emailAddress).autocapitalization(.none).disableAutocorrection(true)
                }
            }
            .navigationTitle(editing == nil ? "Add friend" : "Edit friend")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { presentationMode.wrappedValue.dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(editing == nil ? "Add" : "Save") {
                        if var p = editing {
                            p.name = name.trimmingCharacters(in: .whitespaces)
                            p.phone = phone; p.email = email
                            p.upiId = upi.trimmingCharacters(in: .whitespaces).lowercased()
                            store.updateFriend(p)
                        } else {
                            store.addFriend(name: name, phone: phone, email: email, upi: upi)
                        }
                        Haptics.success()
                        presentationMode.wrappedValue.dismiss()
                    }
                    .font(Typeface.ui(.body, .semibold))
                    .disabled(!canSave)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let p = editing { name = p.name; phone = p.phone; email = p.email; upi = p.upiId }
            }
        }
    }
}
