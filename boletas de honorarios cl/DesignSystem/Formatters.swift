import Foundation

enum CLPFormatter {
    private static let clLocale = Locale(identifier: "es_CL")

    static func currency(_ amount: Int) -> String {
        amount.formatted(.currency(code: "CLP").locale(clLocale).precision(.fractionLength(0)))
    }

    static func compactCurrency(_ amount: Int) -> String {
        if abs(amount) >= 1_000_000 {
            let millions = Double(amount) / 1_000_000.0
            return String(format: "$%.1fM", millions)
        } else if abs(amount) >= 1_000 {
            let thousands = Double(amount) / 1_000.0
            return String(format: "$%.0fk", thousands)
        }
        return currency(amount)
    }

    static func relativeDate(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = clLocale
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

/// Ley 21.133 — Escala progresiva de retención de boletas de honorarios en Chile.
enum RetentionCalculator {
    static let supportedYears: [Int] = [2024, 2025, 2026, 2027, 2028]

    static func rate(for year: Int) -> Decimal {
        switch year {
        case ...2023: return Decimal(string: "0.13")!
        case 2024: return Decimal(string: "0.1375")!
        case 2025: return Decimal(string: "0.145")!
        case 2026: return Decimal(string: "0.1525")!
        case 2027: return Decimal(string: "0.16")!
        default: return Decimal(string: "0.17")!
        }
    }

    static func ratePercentString(for year: Int) -> String {
        let pct = NSDecimalNumber(decimal: rate(for: year) * 100).doubleValue
        if pct.truncatingRemainder(dividingBy: 1) == 0 {
            return String(format: "%.0f%%", pct)
        }
        return String(format: "%.2f%%", pct).replacingOccurrences(of: ".", with: ",")
    }

    struct Result: Equatable {
        let gross: Int
        let withholding: Int
        let net: Int
        let rate: Decimal
    }

    static func fromGross(_ gross: Int, year: Int) -> Result {
        guard gross > 0 else { return Result(gross: 0, withholding: 0, net: 0, rate: rate(for: year)) }
        let r = rate(for: year)
        let withholding = NSDecimalNumber(decimal: Decimal(gross) * r)
            .rounding(accordingToBehavior: NSDecimalNumberHandler(
                roundingMode: .plain, scale: 0, raiseOnExactness: false,
                raiseOnOverflow: false, raiseOnUnderflow: false, raiseOnDivideByZero: false
            )).intValue
        return Result(gross: gross, withholding: withholding, net: gross - withholding, rate: r)
    }

    static func fromNet(_ net: Int, year: Int) -> Result {
        guard net > 0 else { return Result(gross: 0, withholding: 0, net: 0, rate: rate(for: year)) }
        let r = rate(for: year)
        let factor = Decimal(1) - r
        let rawGross = NSDecimalNumber(decimal: Decimal(net) / factor)
            .rounding(accordingToBehavior: NSDecimalNumberHandler(
                roundingMode: .up, scale: 0, raiseOnExactness: false,
                raiseOnOverflow: false, raiseOnUnderflow: false, raiseOnDivideByZero: false
            )).intValue
        // Verify inverse so gross - round(gross * rate) matches target net cleanly
        var candidate = rawGross
        while candidate > 1 && fromGross(candidate - 1, year: year).net >= net {
            candidate -= 1
        }
        return fromGross(candidate, year: year)
    }
}

struct ChileRegion: Identifiable, Hashable {
    let code: String
    let name: String
    let communes: [ChileCommune]
    var id: String { code }
}

struct ChileCommune: Identifiable, Hashable {
    let code: String
    let name: String
    var id: String { code }
}

/// Regiones y principales comunas con códigos SII (coinciden con `cod_region` y `cbo_comuna` de SII).
enum ChileGeography {
    static let regions: [ChileRegion] = [
        ChileRegion(code: "13", name: "Metropolitana de Santiago", communes: [
            ChileCommune(code: "13101", name: "SANTIAGO"),
            ChileCommune(code: "15108", name: "PROVIDENCIA"),
            ChileCommune(code: "15103", name: "LAS CONDES"),
            ChileCommune(code: "15105", name: "ÑUÑOA"),
            ChileCommune(code: "15109", name: "VITACURA"),
            ChileCommune(code: "15104", name: "LO BARNECHEA"),
            ChileCommune(code: "15102", name: "LA REINA"),
            ChileCommune(code: "15106", name: "PEÑALOLÉN"),
            ChileCommune(code: "15107", name: "MACUL"),
            ChileCommune(code: "14109", name: "MAIPÚ"),
            ChileCommune(code: "14107", name: "QUINTA NORMAL"),
            ChileCommune(code: "13159", name: "RECOLETA"),
            ChileCommune(code: "13167", name: "INDEPENDENCIA"),
            ChileCommune(code: "16106", name: "LA FLORIDA"),
            ChileCommune(code: "16165", name: "PUENTE ALTO"),
            ChileCommune(code: "16107", name: "SAN MIGUEL"),
            ChileCommune(code: "16103", name: "SAN BERNARDO"),
        ]),
        ChileRegion(code: "5", name: "Valparaíso", communes: [
            ChileCommune(code: "5301", name: "VALPARAÍSO"),
            ChileCommune(code: "5302", name: "VIÑA DEL MAR"),
            ChileCommune(code: "5309", name: "CONCÓN"),
            ChileCommune(code: "5303", name: "QUILPUÉ"),
            ChileCommune(code: "5304", name: "VILLA ALEMANA"),
        ]),
        ChileRegion(code: "8", name: "Biobío", communes: [
            ChileCommune(code: "8101", name: "CONCEPCIÓN"),
            ChileCommune(code: "8102", name: "TALCAHUANO"),
            ChileCommune(code: "8111", name: "SAN PEDRO DE LA PAZ"),
            ChileCommune(code: "8301", name: "LOS ÁNGELES"),
        ]),
        ChileRegion(code: "6", name: "O'Higgins", communes: [
            ChileCommune(code: "6101", name: "RANCAGUA"),
            ChileCommune(code: "6201", name: "SAN FERNANDO"),
        ]),
        ChileRegion(code: "7", name: "Maule", communes: [
            ChileCommune(code: "7201", name: "TALCA"),
            ChileCommune(code: "7101", name: "CURICÓ"),
        ]),
        ChileRegion(code: "16", name: "Ñuble", communes: [
            ChileCommune(code: "8401", name: "CHILLÁN"),
        ]),
        ChileRegion(code: "9", name: "La Araucanía", communes: [
            ChileCommune(code: "9201", name: "TEMUCO"),
        ]),
        ChileRegion(code: "14", name: "Los Ríos", communes: [
            ChileCommune(code: "10101", name: "VALDIVIA"),
        ]),
        ChileRegion(code: "10", name: "Los Lagos", communes: [
            ChileCommune(code: "10301", name: "PUERTO MONTT"),
            ChileCommune(code: "10201", name: "OSORNO"),
        ]),
        ChileRegion(code: "4", name: "Coquimbo", communes: [
            ChileCommune(code: "4101", name: "LA SERENA"),
            ChileCommune(code: "4102", name: "COQUIMBO"),
        ]),
        ChileRegion(code: "2", name: "Antofagasta", communes: [
            ChileCommune(code: "2201", name: "ANTOFAGASTA"),
            ChileCommune(code: "2301", name: "CALAMA"),
        ]),
        ChileRegion(code: "1", name: "Tarapacá", communes: [
            ChileCommune(code: "1201", name: "IQUIQUE"),
        ]),
        ChileRegion(code: "15", name: "Arica y Parinacota", communes: [
            ChileCommune(code: "1101", name: "ARICA"),
        ]),
        ChileRegion(code: "3", name: "Atacama", communes: [
            ChileCommune(code: "3201", name: "COPIAPÓ"),
        ]),
        ChileRegion(code: "11", name: "Aysén", communes: [
            ChileCommune(code: "11201", name: "COYHAIQUE"),
        ]),
        ChileRegion(code: "12", name: "Magallanes", communes: [
            ChileCommune(code: "12201", name: "PUNTA ARENAS"),
        ]),
    ]
}
