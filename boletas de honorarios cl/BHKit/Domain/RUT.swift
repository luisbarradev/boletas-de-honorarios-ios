import Foundation

public struct RUT: Hashable, Sendable, Codable, CustomStringConvertible {
    public let number: Int
    public let checkDigit: String

    public var numberString: String { String(number) }

    public var plain: String { "\(number)-\(checkDigit)" }

    public var formatted: String {
        let digits = String(number)
        var groups: [String] = []
        var end = digits.endIndex
        while end > digits.startIndex {
            let start = digits.index(end, offsetBy: -3, limitedBy: digits.startIndex) ?? digits.startIndex
            groups.append(String(digits[start..<end]))
            end = start
        }
        return "\(groups.reversed().joined(separator: "."))-\(checkDigit)"
    }

    public var description: String { formatted }

    public init(_ raw: String, validateCheckDigit: Bool = true) throws(BHError) {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ".", with: "")
            .uppercased()

        let numPart: String
        let dvPart: String

        if let dashIdx = cleaned.lastIndex(of: "-") {
            numPart = String(cleaned[..<dashIdx])
            dvPart = String(cleaned[cleaned.index(after: dashIdx)...])
        } else if cleaned.count >= 2 {
            numPart = String(cleaned.dropLast())
            dvPart = String(cleaned.suffix(1))
        } else {
            throw .invalidRUT
        }

        guard !numPart.isEmpty,
              let parsedNum = Int(numPart),
              parsedNum > 0,
              dvPart.count == 1,
              ("0"..."9").contains(dvPart) || dvPart == "K" else {
            throw .invalidRUT
        }

        if validateCheckDigit && Self.expectedCheckDigit(for: parsedNum) != dvPart {
            throw .invalidRUT
        }

        self.number = parsedNum
        self.checkDigit = dvPart
    }

    public init(number: Int, checkDigit: String, validateCheckDigit: Bool = true) throws(BHError) {
        try self.init("\(number)-\(checkDigit)", validateCheckDigit: validateCheckDigit)
    }

    public static func expectedCheckDigit(for number: Int) -> String {
        var n = number
        var sum = 0
        var factor = 2
        while n > 0 {
            sum += (n % 10) * factor
            n /= 10
            factor = factor == 7 ? 2 : factor + 1
        }
        let remainder = 11 - (sum % 11)
        switch remainder {
        case 11: return "0"
        case 10: return "K"
        default: return String(remainder)
        }
    }

    /// Formats a partially typed RUT string (e.g. "123456785" -> "12.345.678-5") for TextField input.
    public static func formatInput(_ input: String) -> String {
        let allowed = input.uppercased().filter { $0.isNumber || $0 == "K" }
        guard allowed.count > 1 else { return allowed }
        let dv = String(allowed.suffix(1))
        let body = String(allowed.dropLast())
        var groups: [String] = []
        var end = body.endIndex
        while end > body.startIndex {
            let start = body.index(end, offsetBy: -3, limitedBy: body.startIndex) ?? body.startIndex
            groups.append(String(body[start..<end]))
            end = start
        }
        return "\(groups.reversed().joined(separator: "."))-\(dv)"
    }
}
