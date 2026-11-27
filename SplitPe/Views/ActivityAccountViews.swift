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
                    EmptyStateView(symbol: "bolt.horizontal.circle", title: "No activity yet",
                                   message: "Expenses, payments and comments show up here as they happen.")
                } else {
                    Section {
                        SearchField(prompt: "Search activity", text: $search)
                            .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                    }
                    Section {
                        ForEach(items) { a in
                            if let eid = a.expenseId, store.expense(eid) != nil {
                                NavigationLink(destination: ExpenseDetailView(expenseId: eid)) { ActivityRow(activity: a) }
                            } else {
                                ActivityRow(activity: a)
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
                Text(activity.text).font(.subheadline)
                if !activity.detail.isEmpty {
                    Text(activity.detail).font(.footnote.weight(.medium)).foregroundColor(detailColor)
                }
                Text(Fmt.ago(activity.date)).font(.caption).foregroundColor(.secondary)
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
    @State private var confirmReset = false

    var body: some View {
        NavigationView {
            List {
                Section {
                    HStack(spacing: 14) {
                        Avatar(person: store.me, size: 60)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(store.me.name).font(.title3.weight(.semibold))
                            Text(store.me.upiId.isEmpty ? "No UPI ID added" : store.me.upiId)
                                .font(.subheadline).foregroundColor(store.me.upiId.isEmpty ? .owe : .secondary)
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
                                                            set: { store.settings.appearance = $0; store.save() })) {
                        ForEach(AppearanceMode.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(SegmentedPickerStyle())
                    .padding(.vertical, 4)
                }

                Section(header: Text("Preferences").textCase(nil)) {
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
                    if store.groups.isEmpty && store.friends.isEmpty {
                        Button { store.loadSampleData() } label: { Label("Load sample data", systemImage: "wand.and.stars") }
                    }
                    Button { confirmReset = true } label: {
                        Label("Erase all data", systemImage: "trash").foregroundColor(.red)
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
            .alert(isPresented: $confirmReset) {
                Alert(title: Text("Erase all data?"),
                      message: Text("Every group, friend, expense and receipt on this iPhone will be deleted. This can’t be undone."),
                      primaryButton: .destructive(Text("Erase")) { store.resetAll() },
                      secondaryButton: .cancel())
            }
            .background(EmptyView().sheetHost($route))
        }
        .navigationViewStyle(StackNavigationViewStyle())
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
                    .font(.body.weight(.semibold))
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
                Text(store.me.name).font(.title2.weight(.bold))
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
                Text(store.me.upiId).font(.headline.monospacedDigit())
                Text("Scan with GPay, PhonePe, Paytm or any UPI app").font(.footnote).foregroundColor(.secondary)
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
