import SwiftUI
import UIKit

struct SettleUpView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.presentationMode) private var presentationMode
    let preset: SettlePreset?
    let groupId: UUID?
    let friendId: UUID?
    @State private var chosen: SettlePreset?

    var body: some View {
        NavigationView {
            Group {
                if let p = chosen ?? preset {
                    SettleFormView(preset: p) { presentationMode.wrappedValue.dismiss() }
                } else {
                    chooser
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { presentationMode.wrappedValue.dismiss() }
                }
            }
        }
    }

    /// Each outstanding balance you're part of, scoped to the group or friend you came from.
    private var options: [(SettlePreset, String?)] {
        var out: [(SettlePreset, String?)] = []
        let me = store.me.id
        func add(_ debts: [Debt], group: ExpenseGroup?) {
            for d in debts where d.from == me || d.to == me {
                if let f = friendId, d.from != f && d.to != f { continue }
                out.append((SettlePreset(from: d.from, to: d.to, amount: d.amount, currency: d.currency, groupId: group?.id), group?.name))
            }
        }
        if let g = store.group(groupId) {
            add(store.debts(in: g), group: g)
        } else {
            for g in store.groups { add(store.debts(in: g), group: g) }
            add(store.nonGroupDebts(), group: nil)
        }
        return out.sorted { ($0.0.from == me ? 0 : 1, -$0.0.amount) < ($1.0.from == me ? 0 : 1, -$1.0.amount) }
    }

    private var chooser: some View {
        let opts = options
        let me = store.me.id
        return List {
            if opts.isEmpty {
                EmptyStateView(symbol: "checkmark.seal", title: "All settled up",
                               message: "There’s nothing to settle here right now.")
            } else {
                Section(header: Text("Choose a balance to settle").textCase(nil)) {
                    ForEach(Array(opts.enumerated()), id: \.offset) { _, item in
                        let (p, gName) = item
                        let other = p.from == me ? p.to : p.from
                        Button { chosen = p; Haptics.selection() } label: {
                            HStack(spacing: 12) {
                                Avatar(person: store.person(other), size: 40)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(store.person(other)?.name ?? "?").foregroundColor(.primary)
                                    Text(gName ?? "Non-group expenses").font(Typeface.ui(.caption)).foregroundColor(.secondary)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(p.from == me ? "you owe" : "owes you").font(Typeface.ui(.caption))
                                    Text(Money.format(p.amount, p.currency)).font(Typeface.money(.body, .semibold))
                                }
                                .foregroundColor(p.from == me ? .owe : .owed)
                                Image(systemName: "chevron.right").font(Typeface.ui(.footnote, .semibold)).foregroundColor(Color(.tertiaryLabel))
                            }
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                    }
                }
            }
            Section {
                Button {
                    let other = friendId ?? store.group(groupId)?.memberIds.first { $0 != me } ?? store.sortedFriends.first?.id
                    if let o = other {
                        chosen = SettlePreset(from: me, to: o, amount: 0, currency: store.group(groupId)?.currency ?? store.settings.defaultCurrency, groupId: groupId)
                    }
                } label: {
                    Label("Record another payment", systemImage: "plus.circle")
                }
                .disabled(store.friends.isEmpty)
            }
        }
        .listStyle(InsetGroupedListStyle())
        .navigationTitle("Settle up")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Payment form with UPI hand-off

struct SettleFormView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.scenePhase) private var scenePhase
    let preset: SettlePreset
    let done: () -> Void

    @State private var from = UUID()
    @State private var to = UUID()
    @State private var amountText = ""
    @State private var currency = "INR"
    @State private var payeeUPI = ""
    @State private var loaded = false
    @State private var pendingApp: UPIApp?
    @State private var awaitingReturn = false
    @State private var alert: AlertKind?
    @State private var share: ShareItem?
    @ScaledMetric(relativeTo: .largeTitle) private var amountSize: CGFloat = 48

    enum AlertKind: Identifiable {
        case confirm(UPIApp), notInstalled(UPIApp), invalid(String)
        var id: String {
            switch self {
            case .confirm(let a): return "c\(a.rawValue)"
            case .notInstalled(let a): return "n\(a.rawValue)"
            case .invalid(let s): return "i\(s)"
            }
        }
    }

    struct ShareItem: Identifiable { let id = UUID(); let items: [Any] }

    private var me: UUID { store.me.id }
    private var amount: Int { Money.parse(amountText) ?? 0 }
    private var candidates: [UUID] {
        if let g = store.group(preset.groupId) { return g.memberIds }
        return [me] + store.sortedFriends.map { $0.id }
    }
    private var canUPI: Bool { from == me && currency == "INR" && to != me }
    private var payeeValid: Bool { UPI.isValidVPA(payeeUPI) }

    var body: some View {
        List {
            Section {
                VStack(spacing: 16) {
                    HStack(spacing: 18) {
                        personMenu(selection: $from, exclude: to)
                        Button {
                            let t = from; from = to; to = t
                            loadPayeeUPI()
                            Haptics.selection()
                        } label: {
                            Image(systemName: "arrow.left.arrow.right")
                                .font(Typeface.ui(.headline, .semibold))
                                .frame(width: 44, height: 44)
                                .background(Circle().fill(Color(.tertiarySystemFill)))
                        }
                        .buttonStyle(PlainButtonStyle())
                        .accessibilityLabel("Swap payer and recipient")
                        personMenu(selection: $to, exclude: from)
                    }
                    Text("\(store.name(from, full: true)) \(from == me ? "pay" : "paid") \(store.name(to, full: true))")
                        .font(Typeface.ui(.headline, .semibold))
                        .multilineTextAlignment(.center)

                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Menu {
                            ForEach(Money.currencies, id: \.self) { c in Button(c) { currency = c } }
                        } label: {
                            Text(Money.symbol(currency)).font(.system(size: 34, weight: .bold, design: .serif)).foregroundColor(.secondary)
                        }
                        .accessibilityLabel("Currency: \(currency)")
                        TextField("0", text: $amountText)
                            .keyboardType(.decimalPad)
                            .font(.system(size: amountSize, weight: .bold, design: .serif).monospacedDigit())
                            .accessibilityLabel("Amount")
                            .multilineTextAlignment(.center)
                            .fixedSize()
                            .frame(minWidth: 80)
                    }
                    if preset.amount > 0 && amount != preset.amount {
                        Button("Use full balance · \(Money.format(preset.amount, preset.currency))") {
                            amountText = Money.inputString(preset.amount)
                            currency = preset.currency
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    }
                    if let g = store.group(preset.groupId) {
                        Label("In “\(g.name)”", systemImage: "person.3").font(Typeface.ui(.footnote)).foregroundColor(.secondary)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }

            if canUPI {
                upiSection
            } else if to == me && currency == "INR" {
                requestSection
            }

            Section(footer: Text(canUPI
                                 ? "SplitPe can’t see your bank, so it can’t confirm UPI payments automatically. After paying, come back and confirm to record it."
                                 : "Use this when the money was paid outside SplitPe, e.g. cash or bank transfer.")) {
                Button {
                    record(note: "Cash")
                } label: {
                    Label(canUPI ? "I paid in cash — record it" : "Record payment", systemImage: "banknote")
                }
                .disabled(amount <= 0 || from == to)
            }
        }
        .listStyle(InsetGroupedListStyle())
        .navigationTitle("Settle up")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            from = preset.from
            to = preset.to
            currency = preset.currency
            amountText = preset.amount > 0 ? Money.inputString(preset.amount) : ""
            loadPayeeUPI()
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active, awaitingReturn, let app = pendingApp {
                awaitingReturn = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { alert = .confirm(app) }
            }
        }
        .alert(item: $alert) { kind in
            switch kind {
            case .confirm(let app):
                return Alert(title: Text("Did the payment go through?"),
                             message: Text("Record \(Money.format(amount, currency)) paid to \(store.name(to, full: true)) via \(app.title)?"),
                             primaryButton: .default(Text("Yes, record it")) { record(note: "UPI · \(app.title)") },
                             secondaryButton: .cancel(Text("Not yet")))
            case .notInstalled(let app):
                return Alert(title: Text("\(app.title) isn’t installed"),
                             message: Text("Try another UPI app, or copy the UPI ID and pay manually."),
                             primaryButton: .default(Text("Copy UPI ID")) { UIPasteboard.general.string = payeeUPI },
                             secondaryButton: .cancel(Text("OK")))
            case .invalid(let msg):
                return Alert(title: Text(msg))
            }
        }
        .sheet(item: $share) { ShareSheet(items: $0.items) }
    }

    // MARK: Sections

    private var upiSection: some View {
        Section(header: Text("Pay with UPI").textCase(nil)) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Paying to UPI ID").eyebrow()
            HStack {
                Image(systemName: payeeValid ? "checkmark.seal.fill" : "at")
                    .foregroundColor(payeeValid ? .owed : .secondary)
                    .frame(width: 24)
                TextField("e.g. name@okaxis", text: $payeeUPI)
                    .keyboardType(.emailAddress)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .accessibilityLabel("\(store.person(to)?.firstName ?? "Recipient")’s UPI ID")
            }
            }
            .padding(.vertical, 4)
            if !payeeUPI.isEmpty && !payeeValid {
                Text("A UPI ID looks like name@bank.").font(Typeface.ui(.footnote)).foregroundColor(.owe)
            }
            ForEach(UPIApp.allCases) { app in
                UPIAppButton(app: app, installed: UPI.isInstalled(app)) { pay(with: app) }
                    .disabled(!payeeValid || amount <= 0)
                    .opacity(!payeeValid || amount <= 0 ? 0.4 : 1)
            }
        }
    }

    private var requestSection: some View {
        Section(header: Text("Request with UPI").textCase(nil),
                footer: Text(UPI.isValidVPA(store.me.upiId)
                             ? "Sends a message with a UPI link to \(store.me.upiId) so \(store.person(from)?.firstName ?? "they") can pay you in one tap."
                             : "Add your UPI ID in Account to send payment requests.")) {
            Button {
                let text = Reminder.text(store: store, debt: Debt(from: from, to: me, amount: amount, currency: currency), groupName: store.group(preset.groupId)?.name)
                share = ShareItem(items: [text])
            } label: {
                Label("Send payment request", systemImage: "paperplane.fill")
            }
            .disabled(!UPI.isValidVPA(store.me.upiId) || amount <= 0)
        }
    }

    private func personMenu(selection: Binding<UUID>, exclude: UUID) -> some View {
        Menu {
            ForEach(candidates.filter { $0 != exclude }, id: \.self) { id in
                Button(store.person(id)?.name ?? "?") {
                    selection.wrappedValue = id
                    loadPayeeUPI()
                }
            }
        } label: {
            VStack(spacing: 6) {
                Avatar(person: store.person(selection.wrappedValue), size: 64)
                HStack(spacing: 2) {
                    Text(store.name(selection.wrappedValue)).font(Typeface.ui(.subheadline, .medium)).foregroundColor(.primary)
                    Image(systemName: "chevron.down").font(Typeface.ui(.caption2, .bold)).foregroundColor(.secondary)
                }
            }
            .frame(minWidth: 88)
        }
        .accessibilityLabel("\(selection.wrappedValue == from ? "Payer" : "Recipient"): \(store.name(selection.wrappedValue, full: true))")
    }

    // MARK: Actions

    private func loadPayeeUPI() {
        payeeUPI = store.person(to)?.upiId ?? ""
    }

    private func pay(with app: UPIApp) {
        guard amount > 0 else { alert = .invalid("Enter an amount first."); return }
        // Remember the UPI ID on the friend for next time.
        if var p = store.person(to), p.id != me, p.upiId != payeeUPI.lowercased() {
            p.upiId = payeeUPI.trimmingCharacters(in: .whitespaces).lowercased()
            store.updateFriend(p)
        }
        let note = store.group(preset.groupId).map { "SplitPe · \($0.name)" } ?? "SplitPe settle up"
        let req = UPIRequest(payeeVPA: payeeUPI, payeeName: store.person(to)?.name ?? "", amountMinor: amount, note: note)
        Haptics.tap()
        UPI.open(app, request: req) { ok in
            if ok {
                pendingApp = app
                awaitingReturn = true
            } else {
                alert = .notInstalled(app)
            }
        }
    }

    private func record(note: String) {
        guard amount > 0, from != to else { return }
        store.recordPayment(from: from, to: to, amount: amount, currency: currency, groupId: preset.groupId, note: note)
        Haptics.success()
        done()
    }
}

struct UPIAppButton: View {
    let app: UPIApp
    let installed: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.title).font(Typeface.ui(.body, .medium)).foregroundColor(.primary).lineLimit(1)
                    Text(installed ? "Opens with the amount filled in" : "Not detected on this iPhone")
                        .font(Typeface.ui(.caption)).foregroundColor(.secondary)
                }
                Spacer(minLength: 8)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: Metrics.iconSM, weight: .semibold))
                    .foregroundColor(installed ? .primary : .secondary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(TileButtonStyle())
        .accessibilityLabel("Pay with \(app.title)")
        .accessibilityHint(installed ? "Opens \(app.title) with the amount filled in" : "\(app.title) may not be installed")
    }
}
