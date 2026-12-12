import Foundation

public actor BHClient {
    public let credentials: Credentials
    private let siiService: SIIService
    private let parser: ReportParser
    private var isLoggedIn = false

    public init(
        credentials: Credentials,
        http: any HTTPClient = URLSessionHTTPClient(),
        authenticator: any Authenticating = SIIPasswordAuthenticator(),
        parser: ReportParser = ReportParser()
    ) {
        self.credentials = credentials
        self.siiService = SIIService(http: http, authenticator: authenticator, credentials: credentials)
        self.parser = parser
    }

    public func login() async throws(BHError) {
        try await siiService.login()
        isLoggedIn = true
    }

    public func logout() async {
        await siiService.logout()
        isLoggedIn = false
    }

    // MARK: - Reports & PDF (auto re-login once if session expired)

    public func annualReport(year: Int) async throws -> AnnualReport {
        BHLogger.logClient("📊 Fetching annual report for \(year)")
        return try await withAutoRelogin {
            let html = try await self.siiService.getAnnualReportHTML(year: year)
            let report = try self.parser.parseAnnualReport(from: html)
            BHLogger.logClient("✅ Annual \(year): issued=\(report.totals.issuedCount), voided=\(report.totals.voidedCount), gross=\(report.totals.grossFee)")
            return report
        }
    }

    public func monthlyReport(year: Int, month: Month) async throws -> MonthlyReport {
        BHLogger.logClient("📄 Fetching monthly report for \(month.twoDigitString)/\(year)")
        return try await withAutoRelogin {
            let html = try await self.siiService.getMonthlyReportHTML(year: year, month: month, page: 0)
            let report = try self.parser.parseMonthlyReport(from: html)
            BHLogger.logClient("✅ Monthly \(month.twoDigitString)/\(year): total=\(report.totalInvoices), fees=\(report.totalFees)")
            return report
        }
    }

    public func pdf(for invoice: Invoice) async throws -> InvoicePDF {
        let data = try await withAutoRelogin {
            try await self.siiService.downloadInvoicePDF(barcode: invoice.barcode)
        }
        return InvoicePDF(invoiceNumber: invoice.number, barcode: invoice.barcode, data: data)
    }

    public func pdf(barcode: String, invoiceNumber: Int = 0) async throws -> InvoicePDF {
        let data = try await withAutoRelogin {
            try await self.siiService.downloadInvoicePDF(barcode: barcode)
        }
        return InvoicePDF(invoiceNumber: invoiceNumber, barcode: barcode, data: data)
    }

    // MARK: - Issuance (2-step: preview -> issue; never auto-retry final issue)

    public func issuanceContext(withholdingType: WithholdingType = .recipient) async throws -> IssuanceContext {
        try await withAutoRelogin {
            let initHTML = try await self.siiService.getIssuanceInitHTML(modo: 1)
            let formHTML = try await self.siiService.getIssuanceFormHTML(withholdingType: withholdingType, modo: 1)
            return try self.parser.parseIssuanceContext(initHTML: initHTML, formHTML: formHTML)
        }
    }

    public func previewInvoice(_ draft: InvoiceDraft) async throws -> IssuancePreview {
        try validateDraft(draft)
        let context = try await issuanceContext(withholdingType: draft.withholdingType)

        let address: IssuerAddress
        if let preferredID = draft.issuerAddressID {
            guard let found = context.addresses.first(where: { $0.addressID == preferredID }) else {
                throw BHError.validation("Domicilio de emisor no encontrado.")
            }
            address = found
        } else if let first = context.addresses.first {
            address = first
        } else {
            throw BHError.validation("El emisor no tiene domicilios registrados en el SII.")
        }

        let (day, month, year): (String, String, String)
        if let customDate = draft.issueDate {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = TimeZone(identifier: "America/Santiago") ?? .current
            let comps = cal.dateComponents([.day, .month, .year], from: customDate)
            day = String(format: "%02d", comps.day ?? 1)
            month = String(format: "%02d", comps.month ?? 1)
            year = String(comps.year ?? 2026)
        } else {
            day = context.currentDay
            month = context.currentMonth
            year = context.currentYear
        }

        let glosaFlag = draft.showActivityGloss ? "si" : "no"
        let rowCount = max(4, draft.services.count)
        let communeName = draft.recipient.communeName.trimmingCharacters(in: .whitespacesAndNewlines)

        var formData: [String: String] = [
            "dia_actual": context.currentDay,
            "mes_actual": context.currentMonth,
            "anio_actual": context.currentYear,
            "rut_arrastre": credentials.rut.numberString,
            "dv_arrastre": credentials.rut.checkDigit,
            "sin_destinatario": "NO",
            "OptTipoRetencion": draft.withholdingType.rawValue,
            "hdn_muestra_glosa": glosaFlag,
            "hdn_glosa_actividad": context.activityGloss,
            "rdb_glosa": glosaFlag,
            "cbo_domicilio": address.addressID,
            "txt_comuna": "",
            "txt_telefono": address.phone,
            "txt_fax": address.fax,
            "cbo_dia_boleta": day,
            "cbo_mes_boleta": month,
            "cbo_anio_boleta": year,
            "txt_rut_destinatario": draft.recipient.rut.numberString,
            "txt_dv_destinatario": draft.recipient.rut.checkDigit,
            "txt_nombres_destinatario": draft.recipient.name.trimmingCharacters(in: .whitespacesAndNewlines),
            "txt_domicilio_destinatario": draft.recipient.address.trimmingCharacters(in: .whitespacesAndNewlines),
            "cod_region": draft.recipient.regionCode,
            "cbo_comuna": draft.recipient.communeCode,
            "txt_comuna_destinatario": communeName.isEmpty ? draft.recipient.address.trimmingCharacters(in: .whitespacesAndNewlines) : communeName,
            "cantidad_filas_ingreso": String(rowCount),
        ]

        for i in 1...rowCount {
            if i <= draft.services.count {
                let line = draft.services[i - 1]
                formData["desc_prestacion_\(i)"] = line.description.trimmingCharacters(in: .whitespacesAndNewlines)
                formData["valor_prestacion_\(i)"] = String(line.amount)
            } else {
                formData["desc_prestacion_\(i)"] = ""
                formData["valor_prestacion_\(i)"] = ""
            }
        }

        let html = try await siiService.postIssuancePreviewHTML(formData: formData)
        return try parser.parseIssuancePreview(from: html)
    }

    public func issueInvoice(_ preview: IssuancePreview) async throws(BHError) -> IssuedInvoice {
        guard !preview.confirmPayload.isEmpty else {
            throw .validation("La previsualización no contiene datos de confirmación válidos.")
        }
        guard isLoggedIn else {
            throw .sessionExpired
        }
        let html = try await siiService.postIssuanceConfirmHTML(confirmPayload: preview.confirmPayload)
        return try parser.parseIssuedInvoice(from: html, preview: preview)
    }

    // MARK: - Voiding (2-step: preview -> void; never auto-retry final void)

    public func previewVoidInvoice(number: Int, reason: VoidReason) async throws -> VoidPreview {
        guard number > 0 else {
            throw BHError.validation("El número de boleta debe ser mayor a 0.")
        }
        return try await withAutoRelogin {
            _ = try await self.siiService.getVoidInitHTML()
            let html = try await self.siiService.postVoidPreviewHTML(invoiceNumber: number, reason: reason)
            return try self.parser.parseVoidPreview(from: html, reason: reason)
        }
    }

    public func voidInvoice(_ preview: VoidPreview) async throws(BHError) -> VoidReceipt {
        guard !preview.confirmPayload.isEmpty else {
            throw .validation("La previsualización de anulación no es válida.")
        }
        guard isLoggedIn else {
            throw .sessionExpired
        }
        let html = try await siiService.postVoidConfirmHTML(confirmPayload: preview.confirmPayload)
        return try parser.parseVoidReceipt(from: html, invoiceNumber: preview.number)
    }

    // MARK: - Private

    private func ensureLoggedIn() async throws(BHError) {
        if !isLoggedIn {
            try await login()
        }
    }

    private func withAutoRelogin<T: Sendable>(_ operation: () async throws -> T) async throws -> T {
        try await ensureLoggedIn()
        do {
            return try await operation()
        } catch BHError.sessionExpired {
            BHLogger.logAuth("♻️ Session expired — attempting automatic re-login")
            try await login()
            return try await operation()
        }
    }

    private func validateDraft(_ draft: InvoiceDraft) throws(BHError) {
        if draft.recipient.rut.number == credentials.rut.number {
            throw .validation("No puedes emitir una boleta hacia tu propio RUT.")
        }
        if draft.recipient.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw .validation("El nombre del receptor es obligatorio.")
        }
        if draft.recipient.address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw .validation("El domicilio del receptor es obligatorio.")
        }
        if draft.services.isEmpty {
            throw .validation("Agrega al menos una prestación.")
        }
        for (idx, line) in draft.services.enumerated() {
            let desc = line.description.trimmingCharacters(in: .whitespacesAndNewlines)
            if desc.isEmpty {
                throw .validation("La descripción de la prestación \(idx + 1) es obligatoria.")
            }
            if desc.count > 100 {
                throw .validation("La descripción de la prestación \(idx + 1) supera los 100 caracteres.")
            }
            if line.amount <= 0 || line.amount > 99_999_999 {
                throw .validation("El monto de la prestación \(idx + 1) debe estar entre $1 y $99.999.999.")
            }
        }
    }
}
