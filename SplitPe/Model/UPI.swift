import SwiftUI
import UIKit

/// UPI apps we can hand a payment off to. Each opens with payee VPA and amount pre-filled.
enum UPIApp: String, CaseIterable, Identifiable {
    case gpay, phonepe, paytm, any

    var id: String { rawValue }

    var title: String {
        switch self {
        case .gpay: return "Google Pay"
        case .phonepe: return "PhonePe"
        case .paytm: return "Paytm"
        case .any: return "Other UPI app"
        }
    }

    var shortTitle: String {
        switch self {
        case .gpay: return "GPay"
        case .phonepe: return "PhonePe"
        case .paytm: return "Paytm"
        case .any: return "Any UPI"
        }
    }

    /// Base URLs tried in order. `upi://pay` is the NPCI-standard intent any UPI app can handle.
    var bases: [String] {
        switch self {
        case .gpay: return ["gpay://upi/pay", "tez://upi/pay"]
        case .phonepe: return ["phonepe://pay"]
        case .paytm: return ["paytmmp://pay", "paytm://upi/pay"]
        case .any: return ["upi://pay"]
        }
    }

    var monogram: String {
        switch self {
        case .gpay: return "G"
        case .phonepe: return "Pe"
        case .paytm: return "P"
        case .any: return "UPI"
        }
    }

    var tint: Color {
        switch self {
        case .gpay: return Color(red: 0.10, green: 0.37, blue: 0.85)
        case .phonepe: return Color(red: 0.37, green: 0.15, blue: 0.62)
        case .paytm: return Color(red: 0.0, green: 0.36, blue: 0.62)
        case .any: return Color(red: 0.25, green: 0.30, blue: 0.36)
        }
    }
}

struct UPIRequest {
    var payeeVPA: String
    var payeeName: String
    var amountMinor: Int
    var note: String

    func url(base: String) -> URL? {
        guard var c = URLComponents(string: base) else { return nil }
        c.queryItems = [
            URLQueryItem(name: "pa", value: payeeVPA.trimmingCharacters(in: .whitespaces)),
            URLQueryItem(name: "pn", value: payeeName),
            URLQueryItem(name: "am", value: Money.plain(amountMinor)),
            URLQueryItem(name: "cu", value: "INR"),
            URLQueryItem(name: "tn", value: String(note.prefix(50)))
        ]
        // URLComponents leaves "@" and "+" alone; UPI apps expect "@" literal but "+" encoded.
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return c.url
    }

    var genericURL: URL? { url(base: "upi://pay") }
}

enum UPI {
    private static let vpaPattern = "^[a-zA-Z0-9.\\-_]{2,256}@[a-zA-Z][a-zA-Z0-9]{1,63}$"

    static func isValidVPA(_ s: String) -> Bool {
        s.trimmingCharacters(in: .whitespaces).range(of: vpaPattern, options: .regularExpression) != nil
    }

    static func isInstalled(_ app: UPIApp) -> Bool {
        app.bases.contains { base in
            guard let url = URL(string: base) else { return false }
            return UIApplication.shared.canOpenURL(url)
        }
    }

    /// Opens the first base URL the device can handle. Calls back with false if none is installed.
    static func open(_ app: UPIApp, request: UPIRequest, completion: @escaping (Bool) -> Void) {
        let candidates = app.bases.compactMap { request.url(base: $0) }
        guard let url = candidates.first(where: { UIApplication.shared.canOpenURL($0) }) else {
            completion(false)
            return
        }
        UIApplication.shared.open(url, options: [:]) { ok in completion(ok) }
    }
}
