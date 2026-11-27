import SwiftUI
import CoreImage.CIFilterBuiltins

// MARK: - Activity

struct ActivityView: View {
    @EnvironmentObject var store: AppStore
    @State private var search = ""

    var body: some View {
        let items = store.activities.filter {
            search.isEmpty || $0.text.localizedCaseInsensitiveContains(search) || $0.detail.localizedCaseInsensitiveContains(search)
        }
        return NavigationView {
            List {
                if store.activities.isEmpty {
                    EmptyStateView(symbol: "clock", title: "No activity yet",
                                   message: "Expenses, payments and comments show up here as they happen.")
                } else {
                    Section {
                        SearchField(prompt: "Search activity", text: $search)
                            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                            .listRowBackground(Color.clear)
                    }
                    if items.isEmpty {
                        NoResultsRow(query: search) { search = "" }
                    }
                    ForEach(Self.buckets(items), id: \.0) { title, rows in
                        Section(header: Text(title).textCase(nil).font(Typeface.ui(.footnote, .semibold))) {
                            ForEach(rows) { a in
                                if let eid = a.expenseId, store.expense(eid) != nil {
                                    NavigationLink(destination: ExpenseDetailView(expenseId: eid)) { ActivityRow(activity: a) }
                                } else {
                                    ActivityRow(activity: a)
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(InsetGroupedListStyle())
            .navigationTitle("Activity")
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    /// Today / Yesterday / This week / month names — easier to scan than a flat feed.
    static func buckets(_ items: [Activity]) -> [(String, [Activity])] {
        let cal = Calendar.current
        var order: [String] = []
        var map: [String: [Activity]] = [:]
        for a in items {
            let key: String
            if cal.isDateInToday(a.date) { key = "Today" }
            else if cal.isDateInYesterday(a.date) { key = "Yesterday" }
            else if let d = cal.dateComponents([.day], from: a.date, to: Date()).day, d < 7 { key = "This week" }
            else { key = Fmt.monthYear.string(from: a.date) }
            if map[key] == nil { order.append(key) }
            map[key, default: []].append(a)
        }
        return order.map { ($0, map[$0] ?? []) }
    }
}

private struct ActivityRow: View {
    @EnvironmentObject var store: AppStore
    let activity: Activity
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                if let e = store.expense(activity.expenseId) {
                    CategoryIcon(category: e.category, size: 40)
                } else {
                    IconTile(symbol: "person.3", size: 40)
                }
                Image(systemName: activity.kind.symbol)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(color)
                    .background(Circle().fill(Color.cardBG).padding(-2))
                    .offset(x: 4, y: 4)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(activity.text).font(Typeface.ui(.subheadline))
                if !activity.detail.isEmpty {
                    Text(activity.detail).font(Typeface.ui(.footnote, .medium)).foregroundColor(detailColor)
                }
                Text(Fmt.ago(activity.date)).font(Typeface.ui(.caption)).foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var color: Color {
        switch activity.kind {
        case .expenseDeleted, .groupDeleted: return .red
        case .payment: return .owed
        default: return .brand
        }
    }
    private var detailColor: Color {
        if activity.detail.hasPrefix("You get back") { return .owed }
        if activity.detail.hasPrefix("You owe") { return .owe }
        return .secondary
    }
}

// MARK: - Account

struct AccountView: View {
    @EnvironmentObject var store: AppStore
    @State private var route: SheetRoute?
    @State private var editing = false
    @AppStorage(Haptics.enabledKey) private var hapticsOn = true

    var body: some View {
        NavigationView {
            List {
                Section {
                    HStack(spacing: 14) {
                        Avatar(person: store.me, size: 60)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(store.me.name).font(Typeface.ui(.title3, .semibold))
                            Text(store.me.upiId.isEmpty ? "No UPI ID added" : store.me.upiId)
                                .font(Typeface.ui(.subheadline)).foregroundColor(store.me.upiId.isEmpty ? .owe : .secondary)
                        }
                        Spacer()
                        Button("Edit") { editing = true }.buttonStyle(SecondaryButtonStyle())
                    }
                    .padding(.vertical, 6)
                }

                Section(header: Text("Get paid").textCase(nil),
                        footer: Text("Friends can scan this with any UPI app to pay you.")) {
                    NavigationLink(destination: MyUPIQRView()) {
                        Label("My UPI QR code", systemImage: "qrcode")
                    }
                    .disabled(!UPI.isValidVPA(store.me.upiId))
                }

                Section(header: Text("Appearance").textCase(nil)) {
                    Picker("Appearance", selection: Binding(get: { store.settings.appearance },
                                                            set: { store.settings.appearance = $0; store.save(); Haptics.selection() })) {
                        ForEach(AppearanceMode.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(SegmentedPickerStyle())
                    .padding(.vertical, 4)
                }

                Section(header: Text("Preferences").textCase(nil),
                        footer: Text("Gentle taps when you pick, save, pay or delete something.")) {
                    Toggle(isOn: Binding(get: { hapticsOn }, set: { v in
                        hapticsOn = v
                        if v { Haptics.selection() }
                    })) {
                        Label("Haptics", systemImage: "waveform")
                    }
                    Picker(selection: Binding(get: { store.settings.defaultCurrency },
                                              set: { store.settings.defaultCurrency = $0; store.save() })) {
                        ForEach(Money.currencies, id: \.self) { Text("\($0) (\(Money.symbol($0)))").tag($0) }
                    } label: {
                        Label("Default currency", systemImage: "banknote")
                    }
                }

                Section(header: Text("Data").textCase(nil)) {
                    Button {
                        if let url = store.csvAll() { route = .share([url]) }
                    } label: { Label("Export all expenses (CSV)", systemImage: "square.and.arrow.up") }
                    NavigationLink(destination: DataManagementView()) {
                        Label("Manage data", systemImage: "externaldrive")
                    }
                }

                Section(footer: Text("SplitPe keeps your data on this iPhone. UPI payments happen in your UPI app — SplitPe never sees your bank details or PIN.")) {
                    HStack {
                        Text("Version")
                        Spacer()
                        Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0").foregroundColor(.secondary)
                    }
                }
            }
            .listStyle(InsetGroupedListStyle())
            .navigationTitle("Account")
            .sheet(isPresented: $editing) {
                ProfileEditView().environmentObject(store).accentColor(.brand)
            }
            .background(EmptyView().sheetHost($route))
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}

struct DataManagementView: View {
    @EnvironmentObject var store: AppStore
    @State private var confirmReset = false

    var body: some View {
        List {
            Section(footer: Text("Adds a few friends, two groups and expenses so you can try things out.")) {
                Button { store.loadSampleData() } label: { Label("Load sample data", systemImage: "wand.and.stars") }
                    .disabled(!(store.groups.isEmpty && store.friends.isEmpty))
            }
            Section(footer: Text("Removes \(store.groups.count) groups, \(store.friends.count) friends and \(store.expenses.count) expenses from this iPhone, then returns to setup.")) {
                Button { confirmReset = true } label: {
                    Label("Erase all data", systemImage: "trash").foregroundColor(.red)
                }
            }
        }
        .listStyle(InsetGroupedListStyle())
        .navigationTitle("Manage data")
        .alert(isPresented: $confirmReset) {
            Alert(title: Text("Erase everything on this iPhone?"),
                  message: Text("\(store.groups.count) groups, \(store.friends.count) friends, \(store.expenses.count) expenses and all receipts will be deleted. This can’t be undone."),
                  primaryButton: .destructive(Text("Erase all data")) { store.resetAll() },
                  secondaryButton: .cancel(Text("Keep my data")))
        }
    }
}

struct ProfileEditView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.presentationMode) private var presentationMode
    @State private var p = Person(name: "")
    @State private var loaded = false

    private var upiOK: Bool { p.upiId.isEmpty || UPI.isValidVPA(p.upiId) }

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Name")) { TextField("Full name", text: $p.name) }
                Section(header: Text("UPI ID"), footer: Text(upiOK ? "Shown on payment requests and your QR code so friends can pay you." : "A UPI ID looks like name@bank.").foregroundColor(upiOK ? .secondary : .owe)) {
                    TextField("yourname@okhdfcbank", text: $p.upiId)
                        .keyboardType(.emailAddress).autocapitalization(.none).disableAutocorrection(true)
                }
                Section(header: Text("Contact")) {
                    TextField("Mobile number", text: $p.phone).keyboardType(.phonePad)
                    TextField("Email", text: $p.email).keyboardType(.emailAddress).autocapitalization(.none)
                }
            }
            .navigationTitle("Edit profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { presentationMode.wrappedValue.dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        p.upiId = p.upiId.trimmingCharacters(in: .whitespaces).lowercased()
                        store.updateMe(p)
                        presentationMode.wrappedValue.dismiss()
                    }
                    .font(Typeface.ui(.body, .semibold))
                    .disabled(!upiOK || p.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { if !loaded { p = store.me; loaded = true } }
        }
    }
}

struct MyUPIQRView: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        let req = UPIRequest(payeeVPA: store.me.upiId, payeeName: store.me.name, amountMinor: 0, note: "SplitPe")
        // Amount-less QR: drop "am" so the payer types the amount.
        let link = req.genericURL?.absoluteString.replacingOccurrences(of: "&am=0.00", with: "") ?? ""
        return ScrollView {
            VStack(spacing: 20) {
                Avatar(person: store.me, size: 64)
                Text(store.me.name).font(Typeface.display(.title2, .bold))
                if let img = QR.make(link) {
                    Image(uiImage: img)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 260)
                        .padding(20)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .accessibilityLabel("UPI QR code for \(store.me.upiId)")
                }
                Text(store.me.upiId).font(Typeface.money(.headline))
                Text("Scan with GPay, PhonePe, Paytm or any UPI app").font(Typeface.ui(.footnote)).foregroundColor(.secondary)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .background(Color.groupedBG.ignoresSafeArea())
        .navigationTitle("My QR code")
        .navigationBarTitleDisplayMode(.inline)
    }
}

enum QR {
    static func make(_ string: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let out = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
              let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}
