import SwiftUI
import UIKit

struct AddExpenseView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.presentationMode) private var presentationMode
    let preset: ExpensePreset
    let editing: Expense?
    @StateObject private var draft = ExpenseDraft()
    @State private var picker: PickerSource?
    @State private var showErrors = false
    @State private var confirmDiscard = false
    @State private var showCategories = false
    @ScaledMetric(relativeTo: .largeTitle) private var amountSize: CGFloat = 34

    enum PickerSource: Int, Identifiable { case camera, library; var id: Int { rawValue } }

    var body: some View {
        NavigationView {
            Form {
                participantsSection
                mainSection
                Section(footer: errorFooter) {
                    NavigationLink(destination: PaidByView(draft: draft)) {
                        HStack {
                            Text("Paid by")
                            Spacer()
                            Text(draft.payerSummary(store)).foregroundColor(.secondary)
                        }
                    }
                    NavigationLink(destination: SplitOptionsView(draft: draft)) {
                        HStack {
                            Text("Split")
                            Spacer()
                            Text(draft.splitSummary).foregroundColor(.secondary)
                        }
                    }
                }
                previewSection
                detailsSection
            }
            .navigationTitle(editing == nil ? "Add expense" : "Edit expense")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if draft.isDirty() { confirmDiscard = true } else { presentationMode.wrappedValue.dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.font(Typeface.ui(.body, .semibold))
                }
            }
            .actionSheet(isPresented: $confirmDiscard) {
                ActionSheet(title: Text(editing == nil ? "Discard this expense?" : "Discard your changes?"),
                            message: Text("What you’ve entered won’t be saved."),
                            buttons: [.destructive(Text(editing == nil ? "Discard expense" : "Discard changes")) {
                                presentationMode.wrappedValue.dismiss()
                            }, .cancel(Text("Keep editing"))])
            }
            .sheet(item: $picker) { src in
                ImagePicker(source: src == .camera ? .camera : .photoLibrary) { draft.receiptImage = $0 }
                    .ignoresSafeArea()
            }
            .onAppear {
                if !draft.configured { draft.configure(store: store, preset: preset, editing: editing) }
            }
        }
    }

    // MARK: Sections

    private var participantsSection: some View {
        Section(header: Text("With you and").textCase(nil)) {
            NavigationLink(destination: ParticipantsPickerView(draft: draft)) {
                if let g = store.group(draft.groupId) {
                    HStack(spacing: 10) {
                        GroupIcon(group: g, size: 30)
                        Text("All of “\(g.name)”").lineLimit(1)
                    }
                } else {
                    let others = draft.participantIds.filter { $0 != store.me.id }
                    if others.isEmpty {
                        Text("Choose a group or friends").foregroundColor(.brand)
                    } else {
                        HStack(spacing: -8) {
                            ForEach(others.prefix(5), id: \.self) { id in
                                Avatar(person: store.person(id), size: 30)
                                    .overlay(Circle().stroke(Color.cardBG, lineWidth: 2))
                            }
                            Text(others.map { store.name($0) }.joined(separator: ", "))
                                .lineLimit(1)
                                .padding(.leading, 16)
                        }
                    }
                }
            }
        }
    }

    private var mainSection: some View {
        Section {
            HStack(spacing: 12) {
                // Button + hidden link: a NavigationLink inside a form row draws a stray chevron.
                Button { showCategories = true } label: {
                    CategoryIcon(category: draft.category, size: 44)
                }
                .buttonStyle(BorderlessButtonStyle())
                .fixedSize()
                .background(NavigationLink(destination: CategoryPickerView(draft: draft), isActive: $showCategories) { EmptyView() }.opacity(0))
                .accessibilityLabel("Category: \(draft.category.title)")
                .accessibilityHint("Choose a category")
                FocusTextField(placeholder: "What was it for?", text: $draft.title,
                               autofocus: editing == nil, returnKey: .next, onReturn: { endEditing() })
                    .frame(minHeight: 44)
                    .accessibilityLabel("Description")
            }
            .padding(.vertical, 4)

            HStack(spacing: 12) {
                Menu {
                    ForEach(Money.currencies, id: \.self) { c in
                        Button("\(c) (\(Money.symbol(c)))") { draft.currency = c }
                    }
                } label: {
                    Text(Money.symbol(draft.currency))
                        .font(Typeface.display(.title2, .semibold))
                        .foregroundColor(.primary)
                        .frame(width: 44, height: 44)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.tile))
                }
                .accessibilityLabel("Currency: \(draft.currency)")
                TextField("0.00", text: $draft.amountText)
                    .keyboardType(.decimalPad)
                    .font(.system(size: amountSize, weight: .bold, design: .serif).monospacedDigit())
                    .accessibilityLabel("Amount")
            }
            .padding(.vertical, 4)
        }
    }

    @ViewBuilder private var errorFooter: some View {
        // Split/payer problems show as you type; the empty-description nudge waits for Save.
        if let err = draft.validationError, showErrors || (draft.total > 0 && err != "Enter a description.") {
            Label(err, systemImage: "exclamationmark.circle.fill").foregroundColor(.owe)
        }
    }

    @ViewBuilder private var previewSection: some View {
        if draft.total > 0, case .success(let owed) = draft.owedMap() {
            let paid = (try? draft.paidMap().get()) ?? [:]
            Section(header: Text("Breakdown").textCase(nil)) {
                ForEach(draft.participantIds.filter { (owed[$0] ?? 0) != 0 || (paid[$0] ?? 0) != 0 }, id: \.self) { id in
                    let net = (paid[id] ?? 0) - (owed[id] ?? 0)
                    HStack {
                        Avatar(person: store.person(id), size: 28)
                        Text(store.name(id, full: true))
                        Spacer()
                        VStack(alignment: .trailing, spacing: 1) {
                            Text("owes \(Money.format(owed[id] ?? 0, draft.currency))").font(Typeface.money(.footnote))
                            if net != 0 {
                                Text(net > 0 ? "gets back \(Money.format(net, draft.currency))" : "pays back \(Money.format(-net, draft.currency))")
                                    .font(Typeface.money(.caption))
                                    .foregroundColor(net > 0 ? .owed : .owe)
                            }
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var detailsSection: some View {
        Section(header: Text("Details").textCase(nil)) {
            DatePicker("Date", selection: $draft.date, displayedComponents: .date)
            Picker(selection: $draft.recurrence) {
                ForEach(Recurrence.allCases) { Text($0.title).tag($0) }
            } label: {
                Label("Repeat", systemImage: "repeat")
            }
            if let g = store.group(draft.groupId) {
                HStack {
                    Label("Group", systemImage: "person.3")
                    Spacer()
                    Text(g.name).foregroundColor(.secondary)
                }
            }
            HStack(alignment: .top) {
                Image(systemName: "note.text").foregroundColor(.secondary).frame(width: 28).padding(.top, 8).accessibilityHidden(true)
                ZStack(alignment: .topLeading) {
                    if draft.notes.isEmpty {
                        Text("Add notes").foregroundColor(Color(.placeholderText)).padding(.top, 8).padding(.leading, 4)
                    }
                    TextEditor(text: $draft.notes).frame(minHeight: 70)
                }
            }
            receiptRow
        }
    }

    @ViewBuilder private var receiptRow: some View {
        if let img = draft.receiptImage ?? store.receiptImage(draft.existingReceipt) {
            HStack(spacing: 12) {
                Image(uiImage: img).resizable().scaledToFill().frame(width: 60, height: 60)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .accessibilityLabel("Receipt photo")
                Text("Receipt attached")
                Spacer()
                Button("Remove") { draft.receiptImage = nil; draft.existingReceipt = nil }
                    .foregroundColor(.red)
                    .buttonStyle(BorderlessButtonStyle())
            }
        } else {
            HStack {
                Button { picker = .camera } label: { Label("Scan receipt", systemImage: "camera.fill") }
                    .buttonStyle(BorderlessButtonStyle())
                    .disabled(!UIImagePickerController.isSourceTypeAvailable(.camera))
                Spacer()
                Button { picker = .library } label: { Label("Choose photo", systemImage: "photo") }
                    .buttonStyle(BorderlessButtonStyle())
            }
            .frame(minHeight: 44)
        }
    }

    private func save() {
        guard draft.validationError == nil, let e = draft.build(createdBy: store.me.id) else {
            withAnimation { showErrors = true }
            Haptics.warning()
            return
        }
        store.upsert(e, receipt: draft.receiptImage)
        Haptics.success()
        presentationMode.wrappedValue.dismiss()
    }
}

// MARK: - Participants

struct ParticipantsPickerView: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject var draft: ExpenseDraft
    @State private var newName = ""

    var body: some View {
        List {
            Section(header: Text("Group").textCase(nil)) {
                Button { draft.apply(group: nil, friends: [], defaultCurrency: store.settings.defaultCurrency) } label: {
                    row(icon: AnyView(IconTile(symbol: "person.2", size: 32)),
                        title: "No group – just friends", selected: draft.groupId == nil)
                }
                ForEach(store.groups.filter { !$0.isArchived || $0.id == draft.groupId }) { g in
                    Button { draft.apply(group: g); Haptics.selection() } label: {
                        row(icon: AnyView(GroupIcon(group: g, size: 32)), title: g.name, selected: draft.groupId == g.id)
                    }
                }
            }
            if draft.groupId == nil {
                Section(header: Text("Friends").textCase(nil)) {
                    ForEach(store.sortedFriends) { f in
                        let on = draft.participantIds.contains(f.id)
                        Button {
                            var others = draft.participantIds.filter { $0 != store.me.id }
                            if on { others.removeAll { $0 == f.id } } else { others.append(f.id) }
                            draft.apply(group: nil, friends: others)
                            Haptics.selection()
                        } label: {
                            row(icon: AnyView(Avatar(person: f, size: 32)), title: f.name, selected: on, multi: true)
                        }
                    }
                    HStack {
                        TextField("Add someone new by name", text: $newName)
                        Button("Add") {
                            let p = store.addFriend(name: newName)
                            draft.apply(group: nil, friends: draft.participantIds.filter { $0 != store.me.id } + [p.id])
                            newName = ""
                        }
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
        }
        .listStyle(InsetGroupedListStyle())
        .navigationTitle("Split with")
    }

    private func row(icon: AnyView, title: String, selected: Bool, multi: Bool = false) -> some View {
        HStack(spacing: 12) {
            icon
            Text(title).foregroundColor(.primary)
            Spacer()
            if multi {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(selected ? .brand : Color(.tertiaryLabel)).imageScale(.large)
            } else if selected {
                Image(systemName: "checkmark").foregroundColor(.brand).font(Typeface.ui(.body, .semibold))
            }
        }
        .contentShape(Rectangle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Category

struct CategoryPickerView: View {
    @ObservedObject var draft: ExpenseDraft
    @Environment(\.presentationMode) private var presentationMode
    private let columns = [GridItem(.adaptive(minimum: 96), spacing: 12)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(Category.pickable) { c in
                    Button {
                        draft.category = c
                        draft.categoryLocked = true
                        Haptics.selection()
                        presentationMode.wrappedValue.dismiss()
                    } label: {
                        VStack(spacing: 8) {
                            CategoryIcon(category: c, size: 52)
                                .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous)
                                    .stroke(Color.brand, lineWidth: draft.category == c ? 3 : 0).padding(-4))
                            Text(c.title).font(Typeface.ui(.caption)).foregroundColor(.primary).multilineTextAlignment(.center).lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, minHeight: 96)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .accessibilityAddTraits(draft.category == c ? .isSelected : [])
                }
            }
            .padding(16)
        }
        .background(Color.groupedBG.ignoresSafeArea())
        .navigationTitle("Category")
    }
}

// MARK: - Paid by

struct PaidByView: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject var draft: ExpenseDraft

    var body: some View {
        let paidSum = draft.participantIds.reduce(0) { $0 + (Money.parse(draft.payerTexts[$1] ?? "") ?? 0) }
        return List {
            Section {
                Toggle("Multiple people paid", isOn: $draft.multiplePayers)
            }
            if draft.multiplePayers {
                Section(header: Text("How much did each person pay?").textCase(nil),
                        footer: Text("\(Money.format(paidSum, draft.currency)) of \(Money.format(draft.total, draft.currency)) · \(Money.format(draft.total - paidSum, draft.currency)) left")
                            .foregroundColor(paidSum == draft.total ? .owed : .owe)) {
                    ForEach(draft.participantIds, id: \.self) { id in
                        HStack {
                            Avatar(person: store.person(id), size: 32)
                            Text(store.name(id, full: true))
                            Spacer()
                            Text(Money.symbol(draft.currency)).foregroundColor(.secondary)
                            TextField("0", text: Binding(get: { draft.payerTexts[id] ?? "" }, set: { draft.payerTexts[id] = $0 }))
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 100)
                        }
                    }
                }
            } else {
                Section(header: Text("Who paid?").textCase(nil)) {
                    ForEach(draft.participantIds, id: \.self) { id in
                        Button { draft.singlePayer = id; Haptics.selection() } label: {
                            HStack {
                                Avatar(person: store.person(id), size: 32)
                                Text(store.name(id, full: true)).foregroundColor(.primary)
                                Spacer()
                                if draft.singlePayer == id {
                                    Image(systemName: "checkmark").foregroundColor(.brand).font(Typeface.ui(.body, .semibold))
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .accessibilityAddTraits(draft.singlePayer == id ? .isSelected : [])
                    }
                }
            }
        }
        .listStyle(InsetGroupedListStyle())
        .navigationTitle("Paid by")
    }
}

// MARK: - Split options

struct SplitOptionsView: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject var draft: ExpenseDraft

    var body: some View {
        let result = draft.owedMap()
        let owed = (try? result.get()) ?? [:]
        return List {
            Section(footer: Text(draft.method.help)) {
                Picker("Split method", selection: Binding(get: { draft.method }, set: { m in
                    draft.method = m
                    draft.resetInputs(for: m)
                    Haptics.selection()
                })) {
                    ForEach(SplitMethod.allCases) { Text($0.tabLabel).tag($0) }
                }
                .pickerStyle(SegmentedPickerStyle())
                .padding(.vertical, 4)
            }

            if draft.method == .itemized {
                itemsSection
            } else {
                Section(header: Text("Split \(draft.method.title.lowercased())").textCase(nil),
                        footer: footer(result)) {
                    ForEach(draft.participantIds, id: \.self) { id in
                        personRow(id, owed: owed[id] ?? 0)
                    }
                }
            }

            if draft.method == .itemized, case .success = result {
                Section(header: Text("Each person owes").textCase(nil), footer: footer(result)) {
                    ForEach(draft.participantIds.filter { (owed[$0] ?? 0) > 0 }, id: \.self) { id in
                        HStack {
                            Avatar(person: store.person(id), size: 28)
                            Text(store.name(id, full: true))
                            Spacer()
                            Text(Money.format(owed[id] ?? 0, draft.currency)).font(Typeface.money(.body))
                        }
                    }
                }
            } else if draft.method == .itemized {
                Section { footer(result) }
            }
        }
        .listStyle(InsetGroupedListStyle())
        .navigationTitle("Split options")
    }

    @ViewBuilder private func personRow(_ id: UUID, owed: Int) -> some View {
        let name = store.name(id, full: true)
        switch draft.method {
        case .equal:
            let on = draft.included.contains(id)
            Button {
                if on { draft.included.remove(id) } else { draft.included.insert(id) }
                Haptics.selection()
            } label: {
                HStack {
                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                        .foregroundColor(on ? .brand : Color(.tertiaryLabel)).imageScale(.large)
                    Avatar(person: store.person(id), size: 32)
                    Text(name).foregroundColor(.primary)
                    Spacer()
                    Text(on ? Money.format(owed, draft.currency) : "—").foregroundColor(.secondary).font(Typeface.money(.body))
                }
                .contentShape(Rectangle())
            }
            .accessibilityAddTraits(on ? .isSelected : [])
        default:
            HStack {
                Avatar(person: store.person(id), size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text(name)
                    if draft.method != .exact {
                        Text(Money.format(owed, draft.currency)).font(Typeface.money(.caption)).foregroundColor(.secondary)
                    }
                }
                Spacer()
                if draft.method == .exact || draft.method == .adjustment {
                    Text(draft.method == .adjustment ? "+\(Money.symbol(draft.currency))" : Money.symbol(draft.currency)).foregroundColor(.secondary)
                }
                TextField(placeholder, text: Binding(get: { draft.inputTexts[id] ?? "" }, set: { draft.inputTexts[id] = $0 }))
                    .keyboardType(draft.method == .adjustment ? .numbersAndPunctuation : .decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 80)
                    .padding(.horizontal, 8)
                    .frame(minHeight: 36)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(.tertiarySystemFill)))
                if draft.method == .percent { Text("%").foregroundColor(.secondary) }
                if draft.method == .shares { Text("shares").font(Typeface.ui(.footnote)).foregroundColor(.secondary) }
            }
        }
    }

    private var placeholder: String {
        switch draft.method {
        case .percent: return "0"
        case .shares: return "0"
        default: return "0.00"
        }
    }

    @ViewBuilder private func footer(_ result: Result<[UUID: Int], SplitError>) -> some View {
        switch result {
        case .success(let m):
            Label("\(Money.format(m.values.reduce(0, +), draft.currency)) of \(Money.format(draft.total, draft.currency)) assigned", systemImage: "checkmark.circle.fill")
                .foregroundColor(.owed)
        case .failure(let e):
            Label(e.message, systemImage: "exclamationmark.circle.fill").foregroundColor(.owe)
        }
    }

    private var itemsSection: some View {
        let itemsTotal = draft.items.reduce(0) { $0 + (Money.parse(draft.itemAmountTexts[$1.id] ?? "") ?? 0) }
        return Group {
            ForEach(Array(draft.items.enumerated()), id: \.element.id) { pos, item in
                let itemId = item.id
                Section(header: HStack {
                    Text("Item \(pos + 1)").textCase(nil)
                    Spacer()
                    Button("Remove") { draft.items.removeAll { $0.id == itemId } }.font(Typeface.ui(.footnote)).foregroundColor(.red)
                }) {
                    HStack {
                        TextField("Item name", text: Binding(get: { draft.items.first { $0.id == itemId }?.name ?? "" },
                                                             set: { v in if let i = draft.items.firstIndex(where: { $0.id == itemId }) { draft.items[i].name = v } }))
                        Text(Money.symbol(draft.currency)).foregroundColor(.secondary)
                        TextField("0.00", text: Binding(get: { draft.itemAmountTexts[item.id] ?? "" }, set: { draft.itemAmountTexts[item.id] = $0 }))
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 90)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(draft.participantIds, id: \.self) { pid in
                                let on = item.participantIds.contains(pid)
                                Button {
                                    guard let i = draft.items.firstIndex(where: { $0.id == itemId }) else { return }
                                    if on { draft.items[i].participantIds.removeAll { $0 == pid } } else { draft.items[i].participantIds.append(pid) }
                                    Haptics.selection()
                                } label: {
                                    HStack(spacing: 6) {
                                        Avatar(person: store.person(pid), size: 24)
                                        Text(store.name(pid)).font(Typeface.ui(.subheadline))
                                    }
                                    .padding(.leading, 4).padding(.trailing, 10)
                                    .frame(minHeight: 36)
                                    .foregroundColor(on ? .onBrand : .primary)
                                    .background(Capsule().fill(on ? Color.brand : Color.tile))
                                }
                                .buttonStyle(PlainButtonStyle())
                                .accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            Section(footer: Text("Items: \(Money.format(itemsTotal, draft.currency)). Anything left of the \(Money.format(draft.total, draft.currency)) total (tax, tip, service charge) is shared in proportion.")) {
                Button { draft.addItem() } label: { Label("Add item", systemImage: "plus.circle.fill") }
            }
        }
    }
}
