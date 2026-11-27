import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject var store: AppStore
    @State private var step = 0
    @State private var name = ""
    @State private var phone = ""
    @State private var upi = ""
    @State private var currency = "INR"

    private var upiValid: Bool { UPI.isValidVPA(upi) }
    private var nameValid: Bool { name.trimmingCharacters(in: .whitespaces).count >= 2 }

    var body: some View {
        VStack(spacing: 0) {
            if step > 0 {
                HStack {
                    Button {
                        withAnimation { step -= 1 }
                    } label: {
                        Label("Back", systemImage: "chevron.left").labelStyle(TitleOnlyLabelStyle())
                            .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                    }
                    Spacer()
                    StepDots(count: 3, current: step - 1)
                    Spacer()
                    Color.clear.frame(width: 44, height: 44)
                }
                .padding(.horizontal, 16)
            }

            ScrollView {
                Group {
                    switch step {
                    case 0: welcome
                    case 1: profile
                    case 2: upiStep
                    default: currencyStep
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, step == 0 ? 32 : 24)
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                        removal: .move(edge: .leading).combined(with: .opacity)))
                .id(step)
            }

            footer
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
        }
        .background(Color(.systemBackground).ignoresSafeArea())
    }

    // MARK: Steps

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 28) {
            ReceiptIllustration()
                .frame(maxWidth: .infinity)

            VStack(alignment: .leading, spacing: 10) {
                Text("Split the bill.\nSettle in a tap.")
                    .font(Typeface.display(.largeTitle, .bold))
                Text("Track what you share with friends, flatmates and trips — then pay back with any UPI app.")
                    .font(Typeface.ui(.body))
                    .foregroundColor(.secondary)
            }

            VStack(alignment: .leading, spacing: 0) {
                FeatureRow(symbol: "person.3", text: "Groups for trips, flats and couples")
                Divider().padding(.leading, 44)
                FeatureRow(symbol: "divide", text: "Split equally, by shares, % or items")
                Divider().padding(.leading, 44)
                FeatureRow(symbol: "arrow.triangle.2.circlepath", text: "Simplify debts into fewer payments")
                Divider().padding(.leading, 44)
                FeatureRow(symbol: "arrow.up.right", text: "Pay back via GPay, PhonePe or Paytm")
            }
        }
    }

    private var profile: some View {
        VStack(alignment: .leading, spacing: 20) {
            StepHeader(title: "What should friends call you?", subtitle: "Your name appears on expenses you add and on payment requests.")
            FieldBox(label: "Full name") {
                TextField("e.g. Aryan Kaul", text: $name, onCommit: { if nameValid { endEditing(); withAnimation { step = 2 } } })
                    .textContentType(.name)
                    .autocapitalization(.words)
            }
            FieldBox(label: "Mobile number (optional)") {
                TextField("98765 43210", text: $phone)
                    .keyboardType(.phonePad)
                    .textContentType(.telephoneNumber)
            }
        }
    }

    private var upiStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            StepHeader(title: "Add your UPI ID",
                       subtitle: "Friends who owe you can pay straight into your account. It’s stored only on this iPhone.")
            FieldBox(label: "UPI ID") {
                HStack {
                    TextField("yourname@okhdfcbank", text: $upi, onCommit: { if upiValid { endEditing(); withAnimation { step = 3 } } })
                        .keyboardType(.emailAddress)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                    if !upi.isEmpty {
                        Image(systemName: upiValid ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                            .foregroundColor(upiValid ? .owed : .owe)
                            .accessibilityLabel(upiValid ? "Valid UPI ID" : "Invalid UPI ID")
                    }
                }
            }
            if !upi.isEmpty && !upiValid {
                Text("A UPI ID looks like name@bank, for example aryan@ybl.")
                    .font(Typeface.ui(.footnote)).foregroundColor(.owe)
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("Where to find it").font(Typeface.ui(.subheadline, .semibold))
                Text("Open GPay, PhonePe or Paytm and tap your profile photo — your UPI ID is shown under your name, e.g. name@okaxis.")
                    .font(Typeface.ui(.footnote)).foregroundColor(.secondary)
            }
            .padding(16)
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private var currencyStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            StepHeader(title: "Default currency", subtitle: "Used for new groups and expenses. You can change it per expense.")
            VStack(spacing: 0) {
                ForEach(Money.currencies, id: \.self) { code in
                    Button {
                        currency = code
                        Haptics.selection()
                    } label: {
                        HStack {
                            Text(Money.symbol(code)).font(Typeface.ui(.body, .semibold)).foregroundColor(.secondary).frame(width: 44, alignment: .leading)
                            Text(Locale.current.localizedString(forCurrencyCode: code) ?? code).foregroundColor(.primary)
                            Spacer()
                            Text(code).foregroundColor(.secondary)
                            if currency == code {
                                Image(systemName: "checkmark").foregroundColor(.brand).font(Typeface.ui(.body, .semibold))
                            }
                        }
                        .frame(minHeight: 48)
                        .contentShape(Rectangle())
                    }
                    .accessibilityAddTraits(currency == code ? .isSelected : [])
                    if code != Money.currencies.last { Divider() }
                }
            }
            .padding(.horizontal, 16)
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    // MARK: Footer

    @ViewBuilder private var footer: some View {
        switch step {
        case 0:
            Button("Get started") { withAnimation { step = 1 } }.buttonStyle(PrimaryButtonStyle())
        case 1:
            Button("Continue") { endEditing(); withAnimation { step = 2 } }
                .buttonStyle(PrimaryButtonStyle()).disabled(!nameValid)
        case 2:
            VStack(spacing: 8) {
                Button("Continue") { endEditing(); withAnimation { step = 3 } }
                    .buttonStyle(PrimaryButtonStyle()).disabled(!upiValid)
                Button("Skip for now") { upi = ""; endEditing(); withAnimation { step = 3 } }
                    .font(Typeface.ui(.subheadline)).frame(minHeight: 44)
            }
        default:
            Button("Start splitting") {
                store.completeOnboarding(name: name, upi: upi, phone: phone, currency: currency)
                Haptics.success()
            }
            .buttonStyle(PrimaryButtonStyle())
        }
    }
}

private struct StepDots: View {
    let count: Int
    let current: Int
    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { i in
                Capsule().fill(i == current ? Color.brand : Color(.tertiaryLabel))
                    .frame(width: i == current ? 18 : 7, height: 7)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(current + 1) of \(count)")
    }
}

private struct StepHeader: View {
    let title: String
    let subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(Typeface.display(.title, .bold))
            Text(subtitle).font(Typeface.ui(.body)).foregroundColor(.secondary)
        }
    }
}

struct FieldBox<Content: View>: View {
    let label: String
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(Typeface.ui(.footnote, .semibold)).foregroundColor(.secondary)
            content()
                .font(Typeface.ui(.title3))
                .padding(.horizontal, 14)
                .frame(minHeight: 52)
                .background(Color(.tertiarySystemFill))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}

private struct FeatureRow: View {
    let symbol: String
    let text: String
    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: symbol).font(.system(size: Metrics.iconMD, weight: .regular)).frame(width: 28).accessibilityHidden(true)
            Text(text).font(Typeface.ui(.body))
            Spacer(minLength: 0)
        }
        .frame(minHeight: 48)
    }
}

/// A split receipt — the product in one picture. Decorative.
private struct ReceiptIllustration: View {
    private let rows: [(String, String)] = [("You", "₹800"), ("Rahul", "₹800"), ("Priya", "₹800")]
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Dinner at Thalassa").font(Typeface.ui(.subheadline, .semibold))
                Spacer()
                Text("₹2,400").font(Typeface.money(.subheadline, .semibold))
            }
            PerforatedDivider()
            ForEach(rows, id: \.0) { name, amt in
                HStack {
                    Text(name).font(Typeface.ui(.footnote)).foregroundColor(.secondary)
                    Spacer()
                    Text(amt).font(Typeface.money(.footnote)).foregroundColor(.secondary)
                }
            }
            PerforatedDivider()
            HStack {
                Text("Rahul owes you").font(Typeface.ui(.footnote, .semibold)).foregroundColor(.owed)
                Spacer()
                Text("₹800").font(Typeface.money(.footnote, .semibold)).foregroundColor(.owed)
            }
        }
        .padding(18)
        .frame(width: 250)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.cardBG)
                .shadow(color: Color.black.opacity(0.08), radius: 16, x: 0, y: 8)
        )
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.hairline.opacity(0.5), lineWidth: 0.5))
        .rotationEffect(.degrees(-2))
        .padding(.vertical, 8)
        .accessibilityHidden(true)
    }
}
