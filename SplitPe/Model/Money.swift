import Foundation

/// All money is stored as integer minor units (paise / cents) to avoid floating-point drift.
enum Money {
    static let currencies: [String] = ["INR", "USD", "EUR", "GBP", "AED", "SGD", "AUD", "CAD", "THB", "JPY"]

    private static var cache: [String: NumberFormatter] = [:]

    private static func formatter(_ code: String, decimals: Int) -> NumberFormatter {
        let key = "\(code)-\(decimals)"
        if let f = cache[key] { return f }
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = code
        f.locale = code == "INR" ? Locale(identifier: "en_IN") : Locale.current
        f.minimumFractionDigits = decimals
        f.maximumFractionDigits = decimals
        cache[key] = f
        return f
    }

    /// "₹1,250" or "₹1,250.50"
    static func format(_ minor: Int, _ code: String) -> String {
        let decimals = minor % 100 == 0 ? 0 : 2
        let value = NSNumber(value: Double(minor) / 100)
        return formatter(code, decimals: decimals).string(from: value) ?? "\(code) \(plain(minor))"
    }

    static func symbol(_ code: String) -> String {
        formatter(code, decimals: 0).currencySymbol ?? code
    }

    /// Two-decimal string with a dot, as required by UPI ("500.00").
    static func plain(_ minor: Int) -> String {
        let sign = minor < 0 ? "-" : ""
        let a = abs(minor)
        return "\(sign)\(a / 100)." + String(format: "%02ld", a % 100)
    }

    /// Editable text for a text field: "500" or "500.5".
    static func inputString(_ minor: Int) -> String {
        if minor % 100 == 0 { return "\(minor / 100)" }
        var s = plain(minor)
        while s.hasSuffix("0") { s.removeLast() }
        return s
    }

    /// Parses user input ("1,250.5", "1250,5", "₹ 99") into minor units.
    static func parse(_ text: String) -> Int? {
        var s = text.filter { "0123456789.,-".contains($0) }
        if s.isEmpty { return nil }
        if s.contains(".") {
            s = s.replacingOccurrences(of: ",", with: "")
        } else if let comma = s.lastIndex(of: ","), s.distance(from: comma, to: s.endIndex) <= 3,
                  s.filter({ $0 == "," }).count == 1 {
            s = s.replacingOccurrences(of: ",", with: ".")
        } else {
            s = s.replacingOccurrences(of: ",", with: "")
        }
        guard var d = Decimal(string: s, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
        d *= 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &d, 0, .plain)
        return NSDecimalNumber(decimal: rounded).intValue
    }

    static func parseDouble(_ text: String) -> Double? {
        let s = text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        return Double(s)
    }
}

enum Fmt {
    static let day: DateFormatter = { let f = DateFormatter(); f.dateFormat = "dd"; return f }()
    static let monthShort: DateFormatter = { let f = DateFormatter(); f.dateFormat = "MMM"; return f }()
    static let monthYear: DateFormatter = { let f = DateFormatter(); f.dateFormat = "MMMM yyyy"; return f }()
    static let medium: DateFormatter = { let f = DateFormatter(); f.dateStyle = .medium; return f }()
    static let mediumTime: DateFormatter = { let f = DateFormatter(); f.dateStyle = .medium; f.timeStyle = .short; return f }()
    static let csv: DateFormatter = { let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; return f }()
    static let relative: RelativeDateTimeFormatter = { let f = RelativeDateTimeFormatter(); f.unitsStyle = .full; return f }()

    static func ago(_ date: Date) -> String {
        if abs(date.timeIntervalSinceNow) < 60 { return "Just now" }
        return relative.localizedString(for: date, relativeTo: Date())
    }
}
