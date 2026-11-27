import SwiftUI

struct ExpenseDetailView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.presentationMode) private var presentationMode
    let expenseId: UUID
    @State private var route: SheetRoute?
    @State private var comment = ""
    @State private var confirmDelete = false
    @State private var showReceipt = false

    var body: some View {
        guard let e = store.expense(expenseId) else {
            return AnyView(EmptyStateView(symbol: "trash", title: "Expense deleted", message: "This expense was removed."))
        }
        return AnyView(content(e))
    }

    private func content(_ e: Expense) -> some View {
        List {
            Section {
                HStack(alignment: .top, spacing: 14) {
                    CategoryIcon(category: e.category, size: 56)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(e.isPayment ? "Payment" : e.title).font(.title3.weight(.semibold))
                        Text(Money.format(e.amount, e.currency))
                            .font(Font.largeTitle.weight(.bold).monospacedDigit())
                        Text("Added by \(store.name(e.createdBy) == "You" ? "you" : store.name(e.createdBy)) on \(Fmt.medium.string(from: e.createdAt))")
                            .font(.footnote).foregroundColor(.secondary)
                        if e.updatedAt.timeIntervalSince(e.createdAt) > 5 {
                            Text("Updated \(Fmt.ago(e.updatedAt))").font(.footnote).foregroundColor(.secondary)
                        }
                    }
                }
                .padding(.vertical, 6)
                .accessibilityElement(children: .combine)
            }

            Section {
                InfoRow(symbol: "calendar", label: "Date", value: Fmt.medium.string(from: e.date))
                if let g = store.group(e.groupId) {
                    InfoRow(symbol: "person.3", label: "Group", value: g.name)
                }
                if !e.isPayment {
                    InfoRow(symbol: "tag", label: "Category", value: e.category.title)
                    InfoRow(symbol: "divide", label: "Split", value: e.method.title)
                }
                if e.recurrence != .none {
                    InfoRow(symbol: "repeat", label: "Repeats", value: e.recurrence.title)
                    if let n = e.nextOccurrence {
                        InfoRow(symbol: "clock", label: "Next", value: Fmt.medium.string(from: n))
                    }
                }
                if e.isPayment && !e.paymentNote.isEmpty {
                    InfoRow(symbol: "creditcard", label: "Method", value: e.paymentNote)
                }
            }

            Section(header: Text(e.isPayment ? "Payment" : "Who paid and who owes").textCase(nil)) {
                if e.isPayment, let from = e.payerIds.first, let to = e.paymentRecipient {
                    HStack(spacing: 10) {
                        Avatar(person: store.person(from), size: 36)
                        Image(systemName: "arrow.right").foregroundColor(.secondary)
                        Avatar(person: store.person(to), size: 36)
                        Text("\(store.name(from, full: true)) paid \(store.name(to, full: true)) \(Money.format(e.amount, e.currency))")
                            .font(.subheadline)
                    }
                    .accessibilityElement(children: .combine)
                } else {
                    ForEach(Array(e.involvedIds).sorted { a, b in a == store.me.id || (b != store.me.id && store.name(a) < store.name(b)) }, id: \.self) { id in
                        HStack(spacing: 12) {
                            Avatar(person: store.person(id), size: 36)
                            Text(line(for: id, in: e)).font(.subheadline)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }

            if !e.items.isEmpty {
                Section(header: Text("Items").textCase(nil)) {
                    ForEach(e.items) { item in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(item.name)
                                Spacer()
                                Text(Money.format(item.amount, e.currency)).font(.body.monospacedDigit())
                            }
                            Text(item.participantIds.map { store.name($0) }.joined(separator: ", "))
                                .font(.caption).foregroundColor(.secondary)
                        }
                    }
                    let extra = e.amount - e.items.reduce(0) { $0 + $1.amount }
                    if extra > 0 {
                        HStack {
                            Text("Tax, tip & charges").foregroundColor(.secondary)
                            Spacer()
                            Text(Money.format(extra, e.currency)).font(.body.monospacedDigit()).foregroundColor(.secondary)
                        }
                    }
                }
            }

            if !e.notes.isEmpty {
                Section(header: Text("Notes").textCase(nil)) { Text(e.notes) }
            }

            if let img = store.receiptImage(e.receiptFile) {
                Section(header: Text("Receipt").textCase(nil)) {
                    Button { showReceipt = true } label: {
                        Image(uiImage: img).resizable().scaledToFit().frame(maxHeight: 240).frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(PlainButtonStyle())
                    .accessibilityLabel("Receipt photo. Double-tap to enlarge.")
                }
            }

            Section(header: Text("Comments").textCase(nil)) {
                if e.comments.isEmpty {
                    Text("No comments yet.").foregroundColor(.secondary)
                }
                ForEach(e.comments) { c in
                    HStack(alignment: .top, spacing: 10) {
                        Avatar(person: store.person(c.authorId), size: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(store.name(c.authorId, full: true)).font(.footnote.weight(.semibold))
                                Text(Fmt.ago(c.date)).font(.caption).foregroundColor(.secondary)
                            }
                            Text(c.text).font(.subheadline)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .onDelete { idx in idx.map { e.comments[$0].id }.forEach { store.deleteComment($0, from: e.id) } }
                HStack {
                    TextField("Add a comment", text: $comment)
                    Button {
                        store.addComment(comment.trimmingCharacters(in: .whitespacesAndNewlines), to: e.id)
                        comment = ""
                        endEditing()
                    } label: {
                        Image(systemName: "arrow.up.circle.fill").font(.title2)
                    }
                    .buttonStyle(BorderlessButtonStyle())
                    .disabled(comment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityLabel("Post comment")
                }
            }

            Section {
                Button("Delete \(e.isPayment ? "payment" : "expense")") { confirmDelete = true }
                    .foregroundColor(.red)
            }
        }
        .listStyle(InsetGroupedListStyle())
        .navigationTitle(e.isPayment ? "Payment" : "Expense")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if !e.isPayment {
                    Button("Edit") { route = .editExpense(e) }
                }
            }
        }
        .alert(isPresented: $confirmDelete) {
            Alert(title: Text("Delete this \(e.isPayment ? "payment" : "expense")?"),
                  message: Text("Balances will update for everyone involved. This can’t be undone."),
                  primaryButton: .destructive(Text("Delete")) {
                      store.deleteExpense(e)
                      presentationMode.wrappedValue.dismiss()
                  },
                  secondaryButton: .cancel())
        }
        .fullScreenCover(isPresented: $showReceipt) {
            ReceiptViewer(image: store.receiptImage(e.receiptFile))
        }
        .sheetHost($route)
    }

    private func line(for id: UUID, in e: Expense) -> String {
        let paid = e.paid[id] ?? 0
        let owe = e.owed[id] ?? 0
        let isMe = id == store.me.id
        let who = store.name(id, full: true)
        let oweVerb = isMe ? "owe" : "owes"
        if paid > 0 && owe > 0 {
            return "\(who) paid \(Money.format(paid, e.currency)) and \(oweVerb) \(Money.format(owe, e.currency))"
        } else if paid > 0 {
            return "\(who) paid \(Money.format(paid, e.currency))"
        } else {
            return "\(who) \(oweVerb) \(Money.format(owe, e.currency))"
        }
    }
}

private struct InfoRow: View {
    let symbol: String
    let label: String
    let value: String
    var body: some View {
        HStack {
            Label(label, systemImage: symbol)
            Spacer()
            Text(value).foregroundColor(.secondary).multilineTextAlignment(.trailing)
        }
    }
}

private struct ReceiptViewer: View {
    let image: UIImage?
    @Environment(\.presentationMode) private var presentationMode
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            if let img = image {
                Image(uiImage: img).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityLabel("Receipt photo")
            }
            Button { presentationMode.wrappedValue.dismiss() } label: {
                Image(systemName: "xmark.circle.fill").font(.system(size: 32)).foregroundColor(.white)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .padding(16)
            .accessibilityLabel("Close")
        }
    }
}
