import SwiftUI
import UIKit

// MARK: - Design tokens
//
// Direction: a quiet, Swiss-style ledger. Controls are monochrome "ink";
// colour is spent only on money — green when you're owed, orange when you owe.
// Every value is a dynamic token with its own light and dark variant.

private func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
    func ui(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
    return Color(UIColor { $0.userInterfaceStyle == .dark ? ui(dark) : ui(light) })
}

extension Color {
    /// Ink: primary controls and tint. #121418 on white 18.6:1 · #F2F3F5 on #1C1C1E 15.9:1
    static let brand = Color("AccentColor")
    /// Text/icon colour placed on an ink fill.
    static let onBrand = Color(.systemBackground)
    /// Owed to you. #0B7A50 on white 5.4:1 · #4ADE94 on #1C1C1E 9.6:1
    static let owed = dynamic(0x0B7A50, 0x4ADE94)
    /// You owe. #B93D0A on white 5.6:1 · #FF9A5C on #1C1C1E 8.0:1
    static let owe = dynamic(0xB93D0A, 0xFF9A5C)
    static let groupedBG = Color(.systemGroupedBackground)
    static let cardBG = Color(.secondarySystemGroupedBackground)
    /// Neutral fill behind icons and secondary controls.
    static let tile = dynamic(0xF0F1F3, 0x2A2C31)
    static let hairline = Color(.separator)

    /// Soft avatar pairs (background, text). Text ≥ 4.5:1 on its background in both modes.
    static let avatarPairs: [(Color, Color)] = [
        (dynamic(0xE3ECFA, 0x1E2C42), dynamic(0x1D4A8C, 0xA9C8FF)),
        (dynamic(0xE2F3EA, 0x183428), dynamic(0x15603E, 0x8BE0B2)),
        (dynamic(0xFBE9E1, 0x3B241A), dynamic(0x9A3412, 0xFFB894)),
        (dynamic(0xECE8F7, 0x2A2542), dynamic(0x4B3A8F, 0xC8BBFF)),
        (dynamic(0xF6EED6, 0x372D15), dynamic(0x75510A, 0xF2CF73)),
        (dynamic(0xE6EBEE, 0x242B31), dynamic(0x33454F, 0xBACBD5))
    ]

    static func avatarPair(_ id: UUID) -> (Color, Color) {
        let sum = id.uuidString.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return avatarPairs[sum % avatarPairs.count]
    }
}

enum Metrics {
    static let iconSM: CGFloat = 15
    static let iconMD: CGFloat = 17
    static let tileSM: CGFloat = 32
    static let tileMD: CGFloat = 40
    static let radius: CGFloat = 12
}

extension View {
    func cardStyle() -> some View {
        self.padding(16)
            .background(Color.cardBG)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    /// Small uppercase label used for section eyebrows and figure captions.
    func eyebrow() -> some View {
        self.font(Typeface.ui(.caption, .semibold)).foregroundColor(.secondary).textCase(.uppercase)
    }
}

/// Perforated rule, like the tear line on a receipt. Decorative.
struct PerforatedDivider: View {
    var body: some View {
        GeometryReader { geo in
            Path { p in
                p.move(to: CGPoint(x: 0, y: 0.5))
                p.addLine(to: CGPoint(x: geo.size.width, y: 0.5))
            }
            .stroke(Color.hairline, style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
        }
        .frame(height: 1)
        .accessibilityHidden(true)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var color: Color = .brand
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Typeface.ui(.headline, .semibold))
            .foregroundColor(.onBrand)
            .frame(maxWidth: .infinity, minHeight: 52)
            .padding(.horizontal, 16)
            .background(color.opacity(isEnabled ? (configuration.isPressed ? 0.78 : 1) : 0.3))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .modifier(PressHaptic(isPressed: configuration.isPressed))
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Typeface.ui(.subheadline, .semibold))
            .foregroundColor(.primary)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .background(Color.tile.opacity(configuration.isPressed ? 0.6 : 1))
            .clipShape(Capsule())
            .modifier(PressHaptic(isPressed: configuration.isPressed))
    }
}

/// Equal-width action used in header rows: icon over label, never truncates.
struct ActionTile: View {
    let symbol: String
    let title: String
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: Metrics.iconMD, weight: .regular))
                .frame(height: 22)
                .accessibilityHidden(true)
            Text(title).font(Typeface.ui(.caption, .medium)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundColor(.primary)
        .frame(maxWidth: .infinity, minHeight: 64)
        .background(RoundedRectangle(cornerRadius: Metrics.radius, style: .continuous).fill(Color.tile))
        .contentShape(Rectangle())
    }
}

/// Opacity press state plus a soft tap — for the floating add button.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .modifier(PressHaptic(isPressed: configuration.isPressed))
    }
}

struct TileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
    }
}

// MARK: - Avatars & icons

struct Avatar: View {
    let person: Person?
    var size: CGFloat = 40
    var body: some View {
        let pair = person.map { Color.avatarPair($0.id) } ?? (Color.tile, Color.secondary)
        Text(person?.initials ?? "?")
            .font(Typeface.uiFixed(size * 0.36, .semibold))
            .foregroundColor(pair.1)
            .frame(width: size, height: size)
            .background(Circle().fill(pair.0))
            .accessibilityHidden(true)
    }
}

/// Neutral tile with a single-weight outline symbol.
struct IconTile: View {
    let symbol: String
    var size: CGFloat = Metrics.tileMD
    var tint: Color = .primary
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.42, weight: .regular))
            .foregroundColor(tint)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).fill(Color.tile))
            .accessibilityHidden(true)
    }
}

struct CategoryIcon: View {
    let category: Category
    var size: CGFloat = Metrics.tileMD
    var body: some View {
        IconTile(symbol: category.symbol, size: size, tint: category == .payment ? .owed : .primary)
    }
}

/// Monogram of the group name — personal, and avoids a wall of identical glyphs.
struct GroupIcon: View {
    let group: ExpenseGroup
    var size: CGFloat = 48
    var body: some View {
        let words = group.name.split(separator: " ").filter { w in w.first.map { $0.isLetter || $0.isNumber } ?? false }
        let mono = words.prefix(2).compactMap { $0.first }.map { String($0) }.joined().uppercased()
        let pair = Color.avatarPair(group.id)
        ZStack(alignment: .bottomTrailing) {
            Text(mono.isEmpty ? "#" : mono)
                .font(Typeface.uiFixed(size * 0.36, .bold))
                .foregroundColor(pair.1)
                .frame(width: size, height: size)
                .background(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).fill(pair.0))
            Image(systemName: group.type.symbol)
                .font(.system(size: size * 0.2, weight: .semibold))
                .foregroundColor(.secondary)
                .frame(width: size * 0.38, height: size * 0.38)
                .background(Circle().fill(Color.cardBG))
                .offset(x: size * 0.1, y: size * 0.1)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Balance text

enum BalanceTone { case owed, owe, settled }

struct BalanceLine {
    var text: String
    var tone: BalanceTone
}

enum BalanceCopy {
    /// Lines like "you are owed ₹500", "you owe $20".
    static func lines(_ dict: [String: Int], owedPrefix: String = "you are owed", owePrefix: String = "you owe") -> [BalanceLine] {
        dict.filter { $0.value != 0 }.sorted { $0.key < $1.key }.map { cur, v in
            v > 0 ? BalanceLine(text: "\(owedPrefix) \(Money.format(v, cur))", tone: .owed)
                  : BalanceLine(text: "\(owePrefix) \(Money.format(-v, cur))", tone: .owe)
        }
    }
}

/// Right-aligned balance summary used in list rows: small label over a tabular amount.
struct BalanceBadge: View {
    let dict: [String: Int]
    var owedLabel = "you are owed"
    var oweLabel = "you owe"
    var body: some View {
        let entries = dict.filter { $0.value != 0 }.sorted { abs($0.value) > abs($1.value) }
        VStack(alignment: .trailing, spacing: 2) {
            if let first = entries.first {
                let positive = first.value > 0
                Text(positive ? owedLabel : oweLabel)
                    .font(Typeface.ui(.caption))
                    .foregroundColor(positive ? .owed : .owe)
                Text(Money.format(abs(first.value), first.key))
                    .font(Typeface.money(.body, .semibold))
                    .foregroundColor(positive ? .owed : .owe)
                if entries.count > 1 {
                    Text("+ \(entries.count - 1) more")
                        .font(Typeface.ui(.caption2))
                        .foregroundColor(.secondary)
                }
            } else {
                Text("settled up")
                    .font(Typeface.ui(.caption))
                    .foregroundColor(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

extension BalanceTone {
    var color: Color {
        switch self {
        case .owed: return .owed
        case .owe: return .owe
        case .settled: return .secondary
        }
    }
}

// MARK: - Inputs

struct SearchField: View {
    var prompt: String = "Search"
    @Binding var text: String
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundColor(.secondary).accessibilityHidden(true)
            TextField(prompt, text: $text)
                .disableAutocorrection(true)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                        .frame(minWidth: 32, minHeight: 32)
                }
                .buttonStyle(BorderlessButtonStyle())
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 40)
        .background(Color.tile)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

struct FloatingAddButton: View {
    var title = "Add expense"
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "plus").font(.system(size: 15, weight: .bold)).accessibilityHidden(true)
                Text(title).font(Typeface.ui(.subheadline, .semibold))
            }
            .foregroundColor(.onBrand)
            .padding(.horizontal, 20)
            .frame(minHeight: 48)
            .background(Capsule().fill(Color.brand))
            .shadow(color: Color.black.opacity(0.12), radius: 6, x: 0, y: 3)
        }
        .buttonStyle(PressableStyle())
        .padding(.trailing, 16)
        .padding(.bottom, 12)
    }
}

struct EmptyStateView: View {
    let symbol: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .light))
                .foregroundColor(.secondary)
                .frame(width: 64, height: 64)
                .background(Circle().fill(Color.tile))
                .accessibilityHidden(true)
                .padding(.bottom, 4)
            Text(title).font(Typeface.ui(.headline, .semibold)).multilineTextAlignment(.center)
            Text(message).font(Typeface.ui(.subheadline)).foregroundColor(.secondary).multilineTextAlignment(.center)
            if let t = actionTitle, let a = action {
                Button(t, action: a).buttonStyle(PrimaryButtonStyle()).padding(.top, 10).frame(maxWidth: 260)
            }
        }
        .padding(.vertical, 28)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
    }
}

/// UIKit-backed field that can take focus on appear and act on Return.
struct FocusTextField: UIViewRepresentable {
    let placeholder: String
    @Binding var text: String
    var textStyle: UIFont.TextStyle = .title3
    var autofocus = false
    var capitalization: UITextAutocapitalizationType = .sentences
    var returnKey: UIReturnKeyType = .done
    var onReturn: (() -> Void)? = nil

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextField {
        let tf = UITextField()
        tf.placeholder = placeholder
        tf.font = Typeface.uiFont(textStyle, size: 20, weight: .medium)
        tf.adjustsFontForContentSizeCategory = true
        tf.autocapitalizationType = capitalization
        tf.returnKeyType = returnKey
        tf.clearButtonMode = .whileEditing
        tf.delegate = context.coordinator
        tf.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        tf.setContentHuggingPriority(.defaultLow, for: .horizontal)
        tf.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        if autofocus {
            // Wait for the sheet's presentation animation so the keyboard rises with it.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { tf.becomeFirstResponder() }
        }
        return tf
    }

    func updateUIView(_ tf: UITextField, context: Context) {
        context.coordinator.parent = self
        if tf.text != text { tf.text = text }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: FocusTextField
        init(_ p: FocusTextField) { parent = p }
        @objc func changed(_ tf: UITextField) { parent.text = tf.text ?? "" }
        func textFieldShouldReturn(_ tf: UITextField) -> Bool {
            if let r = parent.onReturn { r() } else { tf.resignFirstResponder() }
            return true
        }
    }
}

struct NoResultsRow: View {
    let query: String
    let clear: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("No results for “\(query)”").font(Typeface.ui(.subheadline, .semibold))
            Text("Check the spelling or try a shorter word.").font(Typeface.ui(.footnote)).foregroundColor(.secondary)
            Button("Clear search", action: clear).font(Typeface.ui(.footnote, .semibold)).buttonStyle(BorderlessButtonStyle())
                .frame(minHeight: 44)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Appearance

enum AppearanceMode: String, Codable, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
    var uiStyle: UIUserInterfaceStyle {
        switch self {
        case .system: return .unspecified
        case .light: return .light
        case .dark: return .dark
        }
    }

    /// Applied at the window level so sheets, alerts and the keyboard follow too.
    func apply() {
        for scene in UIApplication.shared.connectedScenes {
            guard let ws = scene as? UIWindowScene else { continue }
            for w in ws.windows { w.overrideUserInterfaceStyle = uiStyle }
        }
    }
}

// MARK: - UIKit bridges

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

struct ImagePicker: UIViewControllerRepresentable {
    var source: UIImagePickerController.SourceType
    let onPick: (UIImage) -> Void
    @Environment(\.presentationMode) private var presentationMode

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let vc = UIImagePickerController()
        vc.sourceType = UIImagePickerController.isSourceTypeAvailable(source) ? source : .photoLibrary
        vc.delegate = context.coordinator
        return vc
    }
    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: ImagePicker
        init(_ p: ImagePicker) { parent = p }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage { parent.onPick(img) }
            parent.presentationMode.wrappedValue.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.presentationMode.wrappedValue.dismiss()
        }
    }
}

/// Layered, restrained haptics. Each kind means one thing, so the phone "speaks" consistently.
/// All calls are no-ops when the user turns haptics off in Account (or the device has none).
enum Haptics {
    static let enabledKey = "hapticsEnabled"
    static var enabled: Bool { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }

    private static let selectionGen = UISelectionFeedbackGenerator()
    private static let softGen = UIImpactFeedbackGenerator(style: .soft)
    private static let rigidGen = UIImpactFeedbackGenerator(style: .rigid)
    private static let notifyGen = UINotificationFeedbackGenerator()

    /// Warm the Taptic Engine so the first tick isn't late.
    static func prepare() { guard enabled else { return }; selectionGen.prepare(); softGen.prepare(); notifyGen.prepare() }

    /// Picking a value: chips, checkmarks, segments, pickers.
    static func selection() { guard enabled else { return }; selectionGen.selectionChanged(); selectionGen.prepare() }
    /// Pressing a primary or secondary control — a soft, low-intensity touch.
    static func tap() { guard enabled else { return }; softGen.impactOccurred(intensity: 0.55); softGen.prepare() }
    /// Something was saved or paid.
    static func success() { guard enabled else { return }; notifyGen.notificationOccurred(.success) }
    /// The action couldn't complete because of the user's input.
    static func warning() { guard enabled else { return }; notifyGen.notificationOccurred(.warning) }
    /// Something was removed.
    static func delete() { guard enabled else { return }; rigidGen.impactOccurred(intensity: 0.7) }
    /// Something came back.
    static func undo() { guard enabled else { return }; softGen.impactOccurred(intensity: 0.9) }
}

/// Fires a soft tap on touch-down, so the press feels physical before the action runs.
private struct PressHaptic: ViewModifier {
    let isPressed: Bool
    func body(content: Content) -> some View {
        content.onChange(of: isPressed) { if $0 { Haptics.tap() } }
    }
}

// MARK: - Typography
//
// "Soothing" pairing, all built into iOS (no downloads, full Dynamic Type):
// New York — Apple's serif — for titles and every money figure (tabular digits);
// Avenir Next — a humanist sans with open, round forms — for interface text.

enum Typeface {
    static func face(_ w: Font.Weight) -> String {
        switch w {
        case .medium: return "AvenirNext-Medium"
        case .semibold: return "AvenirNext-DemiBold"
        case .bold: return "AvenirNext-Bold"
        case .heavy, .black: return "AvenirNext-Heavy"
        default: return "AvenirNext-Regular"
        }
    }

    static func size(_ s: Font.TextStyle) -> CGFloat {
        switch s {
        case .largeTitle: return 34
        case .title: return 28
        case .title2: return 22
        case .title3: return 20
        case .headline, .body: return 17
        case .callout: return 16
        case .subheadline: return 15
        case .footnote: return 13
        case .caption: return 12
        case .caption2: return 11
        @unknown default: return 17
        }
    }

    /// Interface text in Avenir Next, scaling with the user's text size.
    static func ui(_ s: Font.TextStyle, _ w: Font.Weight = .regular) -> Font {
        .custom(face(w), size: size(s), relativeTo: s)
    }
    /// Titles in New York.
    static func display(_ s: Font.TextStyle, _ w: Font.Weight = .semibold) -> Font {
        Font.system(s, design: .serif).weight(w)
    }
    /// Money in New York with tabular figures, so columns of amounts line up.
    static func money(_ s: Font.TextStyle, _ w: Font.Weight = .semibold) -> Font {
        Font.system(s, design: .serif).weight(w).monospacedDigit()
    }
    /// Fixed-size Avenir for decorative glyphs (avatars, monograms).
    static func uiFixed(_ size: CGFloat, _ w: Font.Weight = .semibold) -> Font {
        .custom(face(w), size: size)
    }

    static func uiFont(_ style: UIFont.TextStyle, size: CGFloat, weight: Font.Weight = .regular) -> UIFont {
        let base = UIFont(name: face(weight), size: size) ?? .systemFont(ofSize: size)
        return UIFontMetrics(forTextStyle: style).scaledFont(for: base)
    }

    static func serifUIFont(size: CGFloat, weight: UIFont.Weight, style: UIFont.TextStyle) -> UIFont {
        let sys = UIFont.systemFont(ofSize: size, weight: weight)
        let serif = sys.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: size) } ?? sys
        return UIFontMetrics(forTextStyle: style).scaledFont(for: serif)
    }

    /// UIKit chrome SwiftUI doesn't style directly: nav titles, bar buttons, segments, tab labels.
    static func applyUIKitAppearance() {
        let nav = UINavigationBar.appearance()
        nav.largeTitleTextAttributes = [.font: serifUIFont(size: 34, weight: .bold, style: .largeTitle)]
        nav.titleTextAttributes = [.font: uiFont(.headline, size: 17, weight: .semibold)]
        UIBarButtonItem.appearance().setTitleTextAttributes([.font: uiFont(.body, size: 17, weight: .medium)], for: .normal)
        let seg = UISegmentedControl.appearance()
        seg.setTitleTextAttributes([.font: uiFont(.footnote, size: 13, weight: .medium)], for: .normal)
        seg.setTitleTextAttributes([.font: uiFont(.footnote, size: 13, weight: .semibold)], for: .selected)
        UITabBarItem.appearance().setTitleTextAttributes([.font: uiFont(.caption2, size: 10, weight: .medium)], for: .normal)
    }
}

/// Hides the keyboard (iOS 14 has no FocusState).
func endEditing() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}
