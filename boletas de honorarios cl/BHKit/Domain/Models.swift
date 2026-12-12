import Foundation

public struct Credentials: Sendable {
    public let rut: RUT
    public let password: String

    public init(rut: RUT, password: String) throws(BHError) {
        guard !password.isEmpty else { throw .emptyPassword }
        self.rut = rut
        self.password = password
    }
}

public enum Month: Int, CaseIterable, Sendable, Codable, Identifiable, Comparable {
    case january = 1, february, march, april, may, june
    case july, august, september, october, november, december

    public var id: Int { rawValue }

    public static func < (lhs: Month, rhs: Month) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public var siiAbbreviation: String {
        switch self {
        case .january: return "ene"
        case .february: return "feb"
        case .march: return "mar"
        case .april: return "abr"
        case .may: return "may"
        case .june: return "jun"
        case .july: return "jul"
        case .august: return "ago"
        case .september: return "sep"
        case .october: return "oct"
        case .november: return "nov"
        case .december: return "dic"
        }
    }

    public var shortName: String { siiAbbreviation.capitalized }

    public var fullName: String {
        switch self {
        case .january: return "Enero"
        case .february: return "Febrero"
        case .march: return "Marzo"
        case .april: return "Abril"
        case .may: return "Mayo"
        case .june: return "Junio"
        case .july: return "Julio"
        case .august: return "Agosto"
        case .september: return "Septiembre"
        case .october: return "Octubre"
        case .november: return "Noviembre"
        case .december: return "Diciembre"
        }
    }

    public var twoDigitString: String {
        String(format: "%02d", rawValue)
    }
}

public enum InvoiceStatus: Sendable, Codable, Hashable {
    case valid          // SII "N" (vigente)
    case voided         // SII "S" (anulada)
    case unknown(String)

    public init(siiCode: String) {
        switch siiCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "N", "VIGENTE": self = .valid
        case "S", "ANUL", "ANULADA": self = .voided
        default: self = .unknown(siiCode)
        }
    }

    public var displayTitle: String {
        switch self {
        case .valid: return "Vigente"
        case .voided: return "Anulada"
        case .unknown(let raw): return raw.isEmpty ? "Desconocido" : raw
        }
    }
}

public struct Totals: Sendable, Codable, Hashable {
    public let grossFee: Int
    public let thirdPartyWithholding: Int
    public let taxpayerWithholding: Int
    public let startFolio: Int?
    public let endFolio: Int?
    public let issuedCount: Int
    public let voidedCount: Int
    public let netAmount: Int

    public var totalWithholding: Int { thirdPartyWithholding + taxpayerWithholding }

    public init(
        grossFee: Int = 0,
        thirdPartyWithholding: Int = 0,
        taxpayerWithholding: Int = 0,
        startFolio: Int? = nil,
        endFolio: Int? = nil,
        issuedCount: Int = 0,
        voidedCount: Int = 0,
        netAmount: Int = 0
    ) {
        self.grossFee = grossFee
        self.thirdPartyWithholding = thirdPartyWithholding
        self.taxpayerWithholding = taxpayerWithholding
        self.startFolio = startFolio
        self.endFolio = endFolio
        self.issuedCount = issuedCount
        self.voidedCount = voidedCount
        self.netAmount = netAmount
    }
}

public struct MonthSummary: Sendable, Codable, Hashable, Identifiable {
    public let month: Month
    public let totals: Totals
    public var id: Month { month }

    public init(month: Month, totals: Totals) {
        self.month = month
        self.totals = totals
    }
}

public struct AnnualReport: Sendable, Codable, Hashable {
    public let taxpayerName: String
    public let rut: String
    public let year: Int
    public let isProfessionalPartnership: Bool
    public let totals: Totals
    public let months: [MonthSummary]

    public init(
        taxpayerName: String,
        rut: String,
        year: Int,
        isProfessionalPartnership: Bool,
        totals: Totals,
        months: [MonthSummary]
    ) {
        self.taxpayerName = taxpayerName
        self.rut = rut
        self.year = year
        self.isProfessionalPartnership = isProfessionalPartnership
        self.totals = totals
        self.months = months
    }
}

public struct Invoice: Sendable, Codable, Hashable, Identifiable {
    public let number: Int
    public let issuerName: String
    public let issueDateString: String
    public let issueDate: Date?
    public let recipientRUT: String
    public let recipientName: String
    public let totalFee: Int
    public let issuerWithholding: Int
    public let recipientWithholding: Int
    public let netAmount: Int
    public let status: InvoiceStatus
    public let rawStatus: String
    public let voidDateString: String?
    public let barcode: String
    public let isProfessionalPartnership: Bool
    public let deliveryEmail: String?

    public var id: String { barcode.isEmpty ? "folio-\(number)-\(issueDateString)" : barcode }
    public var totalWithholding: Int { issuerWithholding + recipientWithholding }

    public init(
        number: Int,
        issuerName: String,
        issueDateString: String,
        issueDate: Date?,
        recipientRUT: String,
        recipientName: String,
        totalFee: Int,
        issuerWithholding: Int,
        recipientWithholding: Int,
        netAmount: Int,
        status: InvoiceStatus,
        rawStatus: String,
        voidDateString: String?,
        barcode: String,
        isProfessionalPartnership: Bool = false,
        deliveryEmail: String? = nil
    ) {
        self.number = number
        self.issuerName = issuerName
        self.issueDateString = issueDateString
        self.issueDate = issueDate
        self.recipientRUT = recipientRUT
        self.recipientName = recipientName
        self.totalFee = totalFee
        self.issuerWithholding = issuerWithholding
        self.recipientWithholding = recipientWithholding
        self.netAmount = netAmount
        self.status = status
        self.rawStatus = rawStatus
        self.voidDateString = voidDateString
        self.barcode = barcode
        self.isProfessionalPartnership = isProfessionalPartnership
        self.deliveryEmail = deliveryEmail
    }
}

public struct MonthlyReport: Sendable, Codable, Hashable {
    public let taxpayerName: String
    public let rut: String
    public let year: Int
    public let month: Month
    public let totalInvoices: Int
    public let totalFees: Int
    public let totalIssuerWithholding: Int
    public let totalRecipientWithholding: Int
    public let totalNetAmount: Int
    public let invoices: [Invoice]

    public var totalWithholding: Int { totalIssuerWithholding + totalRecipientWithholding }

    public init(
        taxpayerName: String,
        rut: String,
        year: Int,
        month: Month,
        totalInvoices: Int,
        totalFees: Int,
        totalIssuerWithholding: Int,
        totalRecipientWithholding: Int,
        totalNetAmount: Int,
        invoices: [Invoice]
    ) {
        self.taxpayerName = taxpayerName
        self.rut = rut
        self.year = year
        self.month = month
        self.totalInvoices = totalInvoices
        self.totalFees = totalFees
        self.totalIssuerWithholding = totalIssuerWithholding
        self.totalRecipientWithholding = totalRecipientWithholding
        self.totalNetAmount = totalNetAmount
        self.invoices = invoices
    }
}

public struct InvoicePDF: Sendable, Hashable {
    public let invoiceNumber: Int
    public let barcode: String
    public let data: Data

    public init(invoiceNumber: Int, barcode: String, data: Data) {
        self.invoiceNumber = invoiceNumber
        self.barcode = barcode
        self.data = data
    }
}

// MARK: - Issuance & Voiding

public enum WithholdingType: String, CaseIterable, Sendable, Codable, Identifiable {
    case recipient = "RETRECEPTOR"
    case issuer = "RETCONTRIBUYENTE"

    public var id: String { rawValue }

    public var displayTitle: String {
        switch self {
        case .recipient: return "Retiene el receptor"
        case .issuer: return "Retiene el emisor (yo)"
        }
    }

    public var subtitle: String {
        switch self {
        case .recipient: return "Habitual cuando emites a empresas o personas jurídicas."
        case .issuer: return "Declaras y pagas el PPM tú mismo en tu F29."
        }
    }
}

public enum VoidReason: String, CaseIterable, Sendable, Codable, Identifiable {
    case notPaid = "1"
    case serviceNotProvided = "2"
    case typo = "3"

    public var id: String { rawValue }

    public var displayTitle: String {
        switch self {
        case .notPaid: return "No se efectuó el pago de los servicios"
        case .serviceNotProvided: return "No se efectuó la prestación de servicios"
        case .typo: return "Error en la digitación"
        }
    }
}

public struct ServiceLine: Sendable, Codable, Hashable, Identifiable {
    public let id: UUID
    public var description: String
    public var amount: Int

    public init(id: UUID = UUID(), description: String, amount: Int) {
        self.id = id
        self.description = description
        self.amount = amount
    }
}

public struct Recipient: Sendable, Codable, Hashable {
    public var rut: RUT
    public var name: String
    public var address: String
    public var regionCode: String
    public var communeCode: String
    public var communeName: String

    public init(
        rut: RUT,
        name: String,
        address: String,
        regionCode: String,
        communeCode: String,
        communeName: String = ""
    ) {
        self.rut = rut
        self.name = name
        self.address = address
        self.regionCode = regionCode
        self.communeCode = communeCode
        self.communeName = communeName
    }
}

public struct IssuerAddress: Sendable, Codable, Hashable, Identifiable {
    public let addressID: String
    public let description: String
    public let communeCode: String
    public let phone: String
    public let fax: String

    public var id: String { addressID }

    public init(
        addressID: String,
        description: String,
        communeCode: String,
        phone: String = "",
        fax: String = ""
    ) {
        self.addressID = addressID
        self.description = description
        self.communeCode = communeCode
        self.phone = phone
        self.fax = fax
    }
}

public struct IssuanceContext: Sendable, Codable, Hashable {
    public let taxpayerName: String
    public let rut: String
    public let activityGloss: String
    public let isProfessionalPartnership: Bool
    public let withholdingType: WithholdingType
    public let currentDay: String
    public let currentMonth: String
    public let currentYear: String
    public let lastInvoiceNumber: Int?
    public let lastInvoiceDate: String?
    public let addresses: [IssuerAddress]

    public init(
        taxpayerName: String,
        rut: String,
        activityGloss: String,
        isProfessionalPartnership: Bool,
        withholdingType: WithholdingType,
        currentDay: String,
        currentMonth: String,
        currentYear: String,
        lastInvoiceNumber: Int? = nil,
        lastInvoiceDate: String? = nil,
        addresses: [IssuerAddress] = []
    ) {
        self.taxpayerName = taxpayerName
        self.rut = rut
        self.activityGloss = activityGloss
        self.isProfessionalPartnership = isProfessionalPartnership
        self.withholdingType = withholdingType
        self.currentDay = currentDay
        self.currentMonth = currentMonth
        self.currentYear = currentYear
        self.lastInvoiceNumber = lastInvoiceNumber
        self.lastInvoiceDate = lastInvoiceDate
        self.addresses = addresses
    }
}

public struct InvoiceDraft: Sendable, Hashable {
    public var recipient: Recipient
    public var services: [ServiceLine]
    public var withholdingType: WithholdingType
    public var issueDate: Date?
    public var showActivityGloss: Bool
    public var issuerAddressID: String?

    public init(
        recipient: Recipient,
        services: [ServiceLine],
        withholdingType: WithholdingType = .recipient,
        issueDate: Date? = nil,
        showActivityGloss: Bool = false,
        issuerAddressID: String? = nil
    ) {
        self.recipient = recipient
        self.services = services
        self.withholdingType = withholdingType
        self.issueDate = issueDate
        self.showActivityGloss = showActivityGloss
        self.issuerAddressID = issuerAddressID
    }
}

public struct IssuancePreview: Sendable, Hashable {
    public let taxpayerName: String
    public let rut: String
    public let recipientRUT: String
    public let recipientName: String
    public let recipientAddress: String
    public let recipientCommune: String
    public let issueDate: String
    public let withholdingType: WithholdingType
    public let withholdingRate: String
    public let grossAmount: Int
    public let withholdingAmount: Int
    public let netAmount: Int
    public let services: [ServiceLine]
    let confirmPayload: [String: String]

    public init(
        taxpayerName: String,
        rut: String,
        recipientRUT: String,
        recipientName: String,
        recipientAddress: String,
        recipientCommune: String,
        issueDate: String,
        withholdingType: WithholdingType,
        withholdingRate: String,
        grossAmount: Int,
        withholdingAmount: Int,
        netAmount: Int,
        services: [ServiceLine],
        confirmPayload: [String: String]
    ) {
        self.taxpayerName = taxpayerName
        self.rut = rut
        self.recipientRUT = recipientRUT
        self.recipientName = recipientName
        self.recipientAddress = recipientAddress
        self.recipientCommune = recipientCommune
        self.issueDate = issueDate
        self.withholdingType = withholdingType
        self.withholdingRate = withholdingRate
        self.grossAmount = grossAmount
        self.withholdingAmount = withholdingAmount
        self.netAmount = netAmount
        self.services = services
        self.confirmPayload = confirmPayload
    }
}

public struct IssuedInvoice: Sendable, Hashable {
    public let number: Int
    public let barcode: String
    public let issueDate: String
    public let recipientRUT: String
    public let recipientName: String
    public let grossAmount: Int
    public let withholdingAmount: Int
    public let netAmount: Int

    public init(
        number: Int,
        barcode: String,
        issueDate: String,
        recipientRUT: String,
        recipientName: String,
        grossAmount: Int,
        withholdingAmount: Int,
        netAmount: Int
    ) {
        self.number = number
        self.barcode = barcode
        self.issueDate = issueDate
        self.recipientRUT = recipientRUT
        self.recipientName = recipientName
        self.grossAmount = grossAmount
        self.withholdingAmount = withholdingAmount
        self.netAmount = netAmount
    }
}

public struct VoidPreview: Sendable, Hashable {
    public let number: Int
    public let barcode: String
    public let recipientRUT: String
    public let recipientName: String
    public let issueDate: String
    public let grossAmount: Int
    public let withholdingAmount: Int
    public let netAmount: Int
    public let reason: VoidReason
    let confirmPayload: [String: String]

    public init(
        number: Int,
        barcode: String,
        recipientRUT: String,
        recipientName: String,
        issueDate: String,
        grossAmount: Int,
        withholdingAmount: Int,
        netAmount: Int,
        reason: VoidReason,
        confirmPayload: [String: String]
    ) {
        self.number = number
        self.barcode = barcode
        self.recipientRUT = recipientRUT
        self.recipientName = recipientName
        self.issueDate = issueDate
        self.grossAmount = grossAmount
        self.withholdingAmount = withholdingAmount
        self.netAmount = netAmount
        self.reason = reason
        self.confirmPayload = confirmPayload
    }
}

public struct VoidReceipt: Sendable, Hashable {
    public let number: Int
    public let transactionNumber: String
    public let message: String

    public init(number: Int, transactionNumber: String, message: String) {
        self.number = number
        self.transactionNumber = transactionNumber
        self.message = message
    }
}
