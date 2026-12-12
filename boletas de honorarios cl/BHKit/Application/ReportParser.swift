import Foundation

public struct ReportParser: Sendable {
    private let extractor: JSValuesExtractor

    public nonisolated init(extractor: JSValuesExtractor = JSValuesExtractor()) {
        self.extractor = extractor
    }

    // MARK: - Annual & Monthly Reports

    public nonisolated func parseAnnualReport(from html: String) throws(BHError) -> AnnualReport {
        let data = try extractXMLOrThrowSIIError(from: html)

        let totals = Totals(
            grossFee: Self.safeInt(data["tot1"]),
            thirdPartyWithholding: Self.safeInt(data["tot2"]),
            taxpayerWithholding: Self.safeInt(data["tot3"]),
            startFolio: Self.optionalInt(data["tot4"]),
            endFolio: Self.optionalInt(data["tot5"]),
            issuedCount: Self.safeInt(data["tot6"]),
            voidedCount: Self.safeInt(data["tot7"]),
            netAmount: Self.safeInt(data["sumtot"])
        )

        let months: [MonthSummary] = Month.allCases.map { month in
            let abbr = month.siiAbbreviation
            let mTotals = Totals(
                grossFee: Self.safeInt(data["\(abbr)1"]),
                thirdPartyWithholding: Self.safeInt(data["\(abbr)2"]),
                taxpayerWithholding: Self.safeInt(data["\(abbr)3"]),
                startFolio: Self.optionalInt(data["\(abbr)4"]),
                endFolio: Self.optionalInt(data["\(abbr)5"]),
                issuedCount: Self.safeInt(data["\(abbr)6"]),
                voidedCount: Self.safeInt(data["\(abbr)7"]),
                netAmount: Self.safeInt(data["sum\(abbr)"])
            )
            return MonthSummary(month: month, totals: mTotals)
        }

        let rutStr = "\(data["rut_arrastre"] ?? "")-\(data["dv_arrastre"] ?? "")"
        return AnnualReport(
            taxpayerName: (data["nombre_contribuyente"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            rut: rutStr,
            year: Self.safeInt(data["anio_consulta"]),
            isProfessionalPartnership: data["es_sociedad_profesionales"] == "SI",
            totals: totals,
            months: months
        )
    }

    public nonisolated func parseMonthlyReport(from html: String) throws(BHError) -> MonthlyReport {
        let globals = try extractXMLOrThrowSIIError(from: html)
        let items = try extractor.extractObject(from: html, named: "arr_informe_mensual")

        let totalInvoices = Self.safeInt(globals["total_boletas"])
        var invoices: [Invoice] = []
        invoices.reserveCapacity(totalInvoices)

        if totalInvoices > 0 {
            for i in 1...totalInvoices {
                let rawStatus = items["estado_\(i)"] ?? ""
                let issueDateStr = items["fechaemision_\(i)"] ?? ""
                let voidRaw = (items["fechaanulacion_\(i)"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let emailRaw = (items["email_envio_\(i)"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let recRut = "\(items["rutreceptor_\(i)"] ?? "")-\(items["dvreceptor_\(i)"] ?? "")"

                invoices.append(Invoice(
                    number: Self.safeInt(items["nroboleta_\(i)"]),
                    issuerName: (items["usuemisor_\(i)"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                    issueDateString: issueDateStr,
                    issueDate: Self.parseSIIDate(issueDateStr),
                    recipientRUT: recRut,
                    recipientName: (items["nombrereceptor_\(i)"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                    totalFee: Self.safeInt(items["totalhonorarios_\(i)"]),
                    issuerWithholding: Self.safeInt(items["retencion_emisor_\(i)"]),
                    recipientWithholding: Self.safeInt(items["retencion_receptor_\(i)"]),
                    netAmount: Self.safeInt(items["honorariosliquidos_\(i)"]),
                    status: InvoiceStatus(siiCode: rawStatus),
                    rawStatus: rawStatus,
                    voidDateString: voidRaw.isEmpty ? nil : voidRaw,
                    barcode: (items["codigobarras_\(i)"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                    isProfessionalPartnership: items["es_soc_profesional_\(i)"] == "SI",
                    deliveryEmail: emailRaw.isEmpty ? nil : emailRaw
                ))
            }
        }

        let monthInt = Self.safeInt(globals["mes_consulta"], default: 1)
        let month = Month(rawValue: monthInt) ?? .january
        let rutStr = "\(globals["rut_arrastre"] ?? "")-\(globals["dv_arrastre"] ?? "")"

        return MonthlyReport(
            taxpayerName: (globals["nombre_contribuyente"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            rut: rutStr,
            year: Self.safeInt(globals["anio_consulta"]),
            month: month,
            totalInvoices: totalInvoices,
            totalFees: Self.safeInt(globals["suma_honorarios"]),
            totalIssuerWithholding: Self.safeInt(globals["suma_retencion_emisor"]),
            totalRecipientWithholding: Self.safeInt(globals["suma_retencion_receptor"]),
            totalNetAmount: Self.safeInt(globals["suma_liquido"]),
            invoices: invoices
        )
    }

    // MARK: - Issuance (E0–E3)

    public nonisolated func parseIssuanceContext(initHTML: String, formHTML: String) throws(BHError) -> IssuanceContext {
        let initData = try extractXMLOrThrowSIIError(from: initHTML)
        let formData = try extractXMLOrThrowSIIError(from: formHTML)
        let dirData = try extractor.extractObject(from: formHTML, named: "arr_direcciones")

        var addresses: [IssuerAddress] = []
        var idx = 1
        while let id = dirData["iddir\(idx)"] {
            addresses.append(IssuerAddress(
                addressID: id.trimmingCharacters(in: .whitespacesAndNewlines),
                description: (dirData["descdir\(idx)"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                communeCode: (dirData["cod_comuna\(idx)"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                phone: (dirData["fono\(idx)"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                fax: (dirData["fax\(idx)"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            ))
            idx += 1
        }

        let wt = WithholdingType(rawValue: formData["tipo_retencion"] ?? "") ?? .recipient
        let lastNum = Self.safeInt(formData["num_ult_boleta"])
        let lastDate = (formData["fecha_ult_boleta"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        return IssuanceContext(
            taxpayerName: (formData["razon_social"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            rut: (formData["rut_contribuyente"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            activityGloss: (formData["glosa_actividad"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            isProfessionalPartnership: initData["es_sociedad_profesionales"] == "SI",
            withholdingType: wt,
            currentDay: Self.zeroPadTwo(formData["dia_actual"] ?? ""),
            currentMonth: Self.zeroPadTwo(formData["mes_actual"] ?? ""),
            currentYear: (formData["anio_actual"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            lastInvoiceNumber: lastNum > 0 ? lastNum : nil,
            lastInvoiceDate: lastDate.isEmpty ? nil : lastDate,
            addresses: addresses
        )
    }

    public nonisolated func parseIssuancePreview(from html: String) throws(BHError) -> IssuancePreview {
        let data = try extractXMLOrThrowSIIError(from: html)
        let detail = try extractor.extractObject(from: html, named: "arr_detalle_boleta")

        var services: [ServiceLine] = []
        var idx = 1
        while let desc = detail["desc_prestacion_\(idx)"] {
            services.append(ServiceLine(
                description: desc.trimmingCharacters(in: .whitespacesAndNewlines),
                amount: Self.safeInt(detail["valor_prestacion_\(idx)"])
            ))
            idx += 1
        }

        let wt = WithholdingType(rawValue: data["tipo_retencion"] ?? "") ?? .recipient
        let recipientFullName = (data["nombres_apellidos_destinatario"] ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let recipientName = recipientFullName.isEmpty
            ? (data["nombres_destinatario"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            : recipientFullName

        var payload: [String: String] = [
            "dia_actual": data["dia_actual"] ?? "",
            "mes_actual": data["mes_actual"] ?? "",
            "anio_actual": data["anio_actual"] ?? "",
            "rut_arrastre": data["rut_arrastre"] ?? "",
            "dv_arrastre": data["dv_arrastre"] ?? "",
            "OptTipoRetencion": wt.rawValue,
            "cantidad_filas_ingreso": String(services.count),
            "CantidadFilas": String(services.count),
            "cbo_domicilio": data["id_domicilio"] ?? "",
            "cbo_dia_boleta": data["dia"] ?? "",
            "cbo_mes_boleta": data["mes"] ?? "",
            "cbo_anio_boleta": data["ano"] ?? "",
            "txt_rut_destinatario": data["rut_destinatario"] ?? "",
            "txt_dv_destinatario": data["dv_destinatario"] ?? "",
            "txt_nombres_destinatario": data["nombres_apellidos_destinatario"] ?? "",
            "txt_domicilio_destinatario": data["domicilio_destinatario"] ?? "",
            "txt_comuna_destinatario": data["comuna_destinatario"] ?? "",
            "hdn_muestra_glosa": data["muestra_glosa"] ?? "no",
            "hdn_glosa_actividad": data["glosa_actividad"] ?? "",
            "sin_destinatario": data["sin_destinatario"] ?? "NO",
            "txt_email_contribuyente": data["email_contribuyente"] ?? "",
            "origen": "SEPTIMO",
        ]

        for (i, line) in services.enumerated() {
            let n = i + 1
            payload["desc_prestacion_\(n)"] = detail["desc_prestacion_\(n)"] ?? line.description
            payload["valor_prestacion_\(n)"] = detail["valor_prestacion_\(n)"] ?? String(line.amount)
        }

        let dia = Self.zeroPadTwo(data["dia"] ?? "")
        let mes = Self.zeroPadTwo(data["mes"] ?? "")
        let ano = (data["ano"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        return IssuancePreview(
            taxpayerName: (data["nombres_apellidos"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            rut: "\(data["rut_arrastre"] ?? "")-\(data["dv_arrastre"] ?? "")",
            recipientRUT: (data["rut_completo_destinatario"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            recipientName: recipientName,
            recipientAddress: (data["domicilio_destinatario"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            recipientCommune: (data["comuna_destinatario"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            issueDate: "\(dia)/\(mes)/\(ano)",
            withholdingType: wt,
            withholdingRate: (data["PorcentajeRetencion"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            grossAmount: Self.safeInt(data["Monto_Boleta"]),
            withholdingAmount: Self.safeInt(data["Monto_Retencion"]),
            netAmount: Self.safeInt(data["Monto_Liquido"]),
            services: services,
            confirmPayload: payload
        )
    }

    public nonisolated func parseIssuedInvoice(from html: String, preview: IssuancePreview) throws(BHError) -> IssuedInvoice {
        var folio: Int?
        var barcode = ""
        var issueDate = preview.issueDate

        if let data = try? extractor.extractObject(from: html, named: "xml_values") {
            let n = Self.safeInt(data["nro_boleta"] ?? data["numero_boleta"])
            if n > 0 { folio = n }
            barcode = (data["cod_barras"] ?? data["codigobarras"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if let dt = data["fecha_hora_atencion"], !dt.isEmpty {
                issueDate = dt.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        if folio == nil {
            if let m = Self.firstCapture(in: html, pattern: #"bhe_\d+-(\d+)\.html"#)
                ?? Self.firstCapture(in: html, pattern: #"BOLETA DE HONORARIOS ELECTR[OÓ]NICA\s*N\s*[°º]\s*(\d+)"#) {
                folio = Int(m)
            }
        }

        if barcode.isEmpty,
           let m = Self.firstCapture(in: html, pattern: #"txt_codigobarras=([A-Za-z0-9]+)"#) {
            barcode = m
        }

        guard let resolvedFolio = folio, resolvedFolio > 0 else {
            throw .siiMessage(Self.extractSIIErrorMessage(from: html))
        }

        return IssuedInvoice(
            number: resolvedFolio,
            barcode: barcode,
            issueDate: issueDate,
            recipientRUT: preview.recipientRUT,
            recipientName: preview.recipientName,
            grossAmount: preview.grossAmount,
            withholdingAmount: preview.withholdingAmount,
            netAmount: preview.netAmount
        )
    }

    // MARK: - Voiding (A1–A2)

    public nonisolated func parseVoidPreview(from html: String, reason: VoidReason) throws(BHError) -> VoidPreview {
        let data = try extractXMLOrThrowSIIError(from: html)
        let number = Self.safeInt(data["nro_boleta"])
        guard number > 0 else {
            throw .siiMessage(Self.extractSIIErrorMessage(from: html))
        }

        let causa = (data["codigo_causa"] ?? reason.rawValue).trimmingCharacters(in: .whitespacesAndNewlines)
        let rutCtr = (data["rut_ctr"] ?? data["rut_contribuyente"] ?? "")
            .replacingOccurrences(of: ".", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let dvCtr = (data["dv_ctr"] ?? data["dv_contribuyente"] ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let payload: [String: String] = [
            "rut_arrastre": rutCtr,
            "dv_arrastre": dvCtr,
            "Txt_CodigoCausa": causa,
            "Txt_BoletaAnular": String(number),
        ]

        let rutRec = (data["rut_receptor2"] ?? data["rut_receptor"] ?? "")
            .replacingOccurrences(of: ".", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let dvRec = (data["dv_receptor"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        var issueDate = (data["fecha_hora_atencion"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if issueDate.isEmpty, let d = data["dia_atencion"], !d.isEmpty {
            issueDate = "\(Self.zeroPadTwo(d))/\(Self.zeroPadTwo(data["mes_atencion"] ?? ""))/\(data["anio_atencion"] ?? "")"
        }

        return VoidPreview(
            number: number,
            barcode: (data["cod_barras"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            recipientRUT: rutRec.isEmpty ? "" : "\(rutRec)-\(dvRec)",
            recipientName: (data["nombres_destinatario"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            issueDate: issueDate,
            grossAmount: Self.safeInt(data["Monto_Boleta"]),
            withholdingAmount: Self.safeInt(data["Monto_Retencion"]),
            netAmount: Self.safeInt(data["Monto_Liquido"]),
            reason: reason,
            confirmPayload: payload
        )
    }

    public nonisolated func parseVoidReceipt(from html: String, invoiceNumber: Int) throws(BHError) -> VoidReceipt {
        let plainText = Self.stripHTML(html)
        let tx = Self.firstCapture(in: plainText, pattern: #"N[uú]mero de transacci[oó]n\s*:?\s*(\d+)"#)
        let msg = Self.firstCapture(in: plainText, pattern: #"(Hoy\s+\d{2}/\d{2}/\d{4},?\s+se ha anulado exitosamente[^.]*\.)"#)

        guard tx != nil || msg != nil else {
            throw .siiMessage(Self.extractSIIErrorMessage(from: html))
        }

        return VoidReceipt(
            number: invoiceNumber,
            transactionNumber: tx ?? "",
            message: msg ?? String(plainText.prefix(300))
        )
    }

    // MARK: - Helpers

    private nonisolated func extractXMLOrThrowSIIError(from html: String) throws(BHError) -> [String: String] {
        do {
            return try extractor.extractObject(from: html, named: "xml_values")
        } catch {
            let msg = Self.extractSIIErrorMessage(from: html)
            if msg.localizedCaseInsensitiveContains("ingrese su rut")
                || msg.localizedCaseInsensitiveContains("clave tributaria")
                || msg.localizedCaseInsensitiveContains("sesión ha expirado") {
                throw .sessionExpired
            }
            throw .siiMessage(msg)
        }
    }

    static nonisolated func safeInt(_ value: String?, default defaultValue: Int = 0) -> Int {
        guard let value else { return defaultValue }
        let cleaned = value
            .replacingOccurrences(of: ".", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return defaultValue }
        return Int(cleaned) ?? defaultValue
    }

    static nonisolated func optionalInt(_ value: String?) -> Int? {
        guard let value else { return nil }
        let cleaned = value
            .replacingOccurrences(of: ".", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }
        return Int(cleaned)
    }

    static nonisolated func zeroPadTwo(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count == 1 ? "0\(trimmed)" : trimmed
    }

    static nonisolated func parseSIIDate(_ value: String) -> Date? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let df = DateFormatter()
        df.locale = Locale(identifier: "es_CL")
        df.timeZone = TimeZone(identifier: "America/Santiago")
        df.dateFormat = "dd/MM/yyyy"
        return df.date(from: trimmed)
    }

    static nonisolated func stripHTML(_ html: String) -> String {
        var text = html.replacingOccurrences(
            of: #"<(script|style)\b[^>]*>[\s\S]*?</\1>"#,
            with: " ",
            options: [.regularExpression, .caseInsensitive]
        )
        text = text.replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
        let entities: [(String, String)] = [
            ("&nbsp;", " "), ("&oacute;", "ó"), ("&aacute;", "á"), ("&eacute;", "é"),
            ("&iacute;", "í"), ("&uacute;", "ú"), ("&ntilde;", "ñ"), ("&deg;", "°"),
            ("&Oacute;", "Ó"), ("&Aacute;", "Á"), ("&Eacute;", "É"), ("&Iacute;", "Í"),
            ("&Uacute;", "Ú"), ("&Ntilde;", "Ñ"), ("&amp;", "&"),
        ]
        for (entity, replacement) in entities {
            text = text.replacingOccurrences(of: entity, with: replacement)
        }
        text = text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static nonisolated func extractSIIErrorMessage(from html: String) -> String {
        let text = stripHTML(html)
        for marker in ["Sr. Contribuyente:", "Sr. Usuario:"] {
            if let range = text.range(of: marker) {
                let after = text[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
                if !after.isEmpty {
                    return String(after.prefix(300))
                }
            }
        }
        return text.isEmpty ? "Respuesta inesperada del SII." : String(text.prefix(300))
    }

    static nonisolated func firstCapture(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              match.numberOfRanges > 1,
              let captureRange = Range(match.range(at: 1), in: text) else {
            return nil
        }
        return String(text[captureRange])
    }
}
