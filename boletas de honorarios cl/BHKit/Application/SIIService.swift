import Foundation

public struct SIIService: Sendable {
    private let http: any HTTPClient
    private let authenticator: any Authenticating
    private let credentials: Credentials

    public nonisolated init(http: any HTTPClient, authenticator: any Authenticating, credentials: Credentials) {
        self.http = http
        self.authenticator = authenticator
        self.credentials = credentials
    }

    public func login() async throws(BHError) {
        try await authenticator.login(credentials: credentials, using: http)
    }

    public func logout() async {
        BHLogger.logAuth("🚪 Closing SII session via \(SIIEndpoints.logoutURL.absoluteString)")
        _ = try? await http.send(HTTPRequest(
            url: SIIEndpoints.logoutURL,
            method: .get,
            headers: [
                "Referer": SIIEndpoints.homeURL.absoluteString,
            ],
            timeout: 10,
            allowRetry: false
        ))
        await http.clearCookies()
        BHLogger.logAuth("✅ Local cookies cleared")
    }

    // MARK: - Reports & PDF

    public func getAnnualReportHTML(year: Int) async throws(BHError) -> String {
        let resp = try await http.send(HTTPRequest(
            url: SIIEndpoints.annualReportURL,
            method: .get,
            queryItems: [
                URLQueryItem(name: "rut_arrastre", value: credentials.rut.numberString),
                URLQueryItem(name: "dv_arrastre", value: credentials.rut.checkDigit),
                URLQueryItem(name: "cbanoinformeanual", value: String(year)),
            ],
            timeout: 15,
            allowRetry: true
        ))
        guard resp.isOK else { throw .server(statusCode: resp.statusCode) }
        return resp.htmlString
    }

    public func getMonthlyReportHTML(year: Int, month: Month, page: Int = 0) async throws(BHError) -> String {
        let resp = try await http.send(HTTPRequest(
            url: SIIEndpoints.monthlyReportURL,
            method: .get,
            queryItems: [
                URLQueryItem(name: "cbanoinformemensual", value: String(year)),
                URLQueryItem(name: "cbmesinformemensual", value: month.twoDigitString),
                URLQueryItem(name: "dv_arrastre", value: credentials.rut.checkDigit),
                URLQueryItem(name: "pagina_solicitada", value: String(page)),
                URLQueryItem(name: "rut_arrastre", value: credentials.rut.numberString),
            ],
            timeout: 15,
            allowRetry: true
        ))
        guard resp.isOK else { throw .server(statusCode: resp.statusCode) }
        return resp.htmlString
    }

    public func downloadInvoicePDF(barcode: String) async throws(BHError) -> Data {
        let resp = try await http.send(HTTPRequest(
            url: SIIEndpoints.invoicePDFURL,
            method: .get,
            queryItems: [
                URLQueryItem(name: "txt_codigobarras", value: barcode),
                URLQueryItem(name: "veroriginal", value: "si"),
                URLQueryItem(name: "origen", value: "PROPIOS"),
                URLQueryItem(name: "enviar", value: "si"),
            ],
            timeout: 20,
            allowRetry: true
        ))
        guard resp.isOK else { throw .server(statusCode: resp.statusCode) }
        guard resp.contentType.lowercased().contains("application/pdf") else {
            throw .sessionExpired
        }
        return resp.data
    }

    // MARK: - Issuance (E0–E3)

    public func getIssuanceInitHTML(modo: Int = 1) async throws(BHError) -> String {
        let resp = try await http.send(HTTPRequest(
            url: SIIEndpoints.issuanceInitURL,
            method: .get,
            queryItems: [URLQueryItem(name: "modo", value: String(modo))],
            timeout: 20,
            allowRetry: true
        ))
        guard resp.isOK else { throw .server(statusCode: resp.statusCode) }
        return resp.htmlString
    }

    public func getIssuanceFormHTML(withholdingType: WithholdingType, modo: Int = 1) async throws(BHError) -> String {
        let referer = "\(SIIEndpoints.issuanceInitURL.absoluteString)?modo=\(modo)"
        let resp = try await http.send(HTTPRequest(
            url: SIIEndpoints.issuanceFormURL,
            method: .post,
            formBody: [
                "rut_arrastre": credentials.rut.numberString,
                "dv_arrastre": credentials.rut.checkDigit,
                "sin_destinatario": "NO",
                "OptTipoRetencion": withholdingType.rawValue,
            ],
            headers: SIIEndpoints.loaHeaders(referer: referer),
            timeout: 20,
            allowRetry: false
        ))
        guard resp.isOK else { throw .server(statusCode: resp.statusCode) }
        return resp.htmlString
    }

    public func postIssuancePreviewHTML(formData: [String: String]) async throws(BHError) -> String {
        let resp = try await http.send(HTTPRequest(
            url: SIIEndpoints.issuancePreviewURL,
            method: .post,
            formBody: formData,
            headers: SIIEndpoints.loaHeaders(referer: SIIEndpoints.issuanceFormURL.absoluteString),
            timeout: 20,
            allowRetry: false
        ))
        guard resp.isOK else { throw .server(statusCode: resp.statusCode) }
        return resp.htmlString
    }

    public func postIssuanceConfirmHTML(confirmPayload: [String: String]) async throws(BHError) -> String {
        let resp = try await http.send(HTTPRequest(
            url: SIIEndpoints.issuanceConfirmURL,
            method: .post,
            formBody: confirmPayload,
            headers: SIIEndpoints.loaHeaders(referer: SIIEndpoints.issuancePreviewURL.absoluteString),
            timeout: 20,
            allowRetry: false
        ))
        guard resp.isOK else { throw .server(statusCode: resp.statusCode) }
        return resp.htmlString
    }

    // MARK: - Voiding (A0–A2)

    public func getVoidInitHTML() async throws(BHError) -> String {
        let resp = try await http.send(HTTPRequest(
            url: SIIEndpoints.voidInitURL,
            method: .get,
            timeout: 20,
            allowRetry: true
        ))
        guard resp.isOK else { throw .server(statusCode: resp.statusCode) }
        return resp.htmlString
    }

    public func postVoidPreviewHTML(invoiceNumber: Int, reason: VoidReason) async throws(BHError) -> String {
        let resp = try await http.send(HTTPRequest(
            url: SIIEndpoints.voidPreviewURL,
            method: .post,
            formBody: [
                "rut_arrastre": credentials.rut.numberString,
                "dv_arrastre": credentials.rut.checkDigit,
                "origen": "SEXTO",
                "Txt_BoletaAnular": String(invoiceNumber),
                "OptCausaAnulacion": reason.rawValue,
            ],
            headers: SIIEndpoints.loaHeaders(referer: SIIEndpoints.voidInitURL.absoluteString),
            timeout: 20,
            allowRetry: false
        ))
        guard resp.isOK else { throw .server(statusCode: resp.statusCode) }
        return resp.htmlString
    }

    public func postVoidConfirmHTML(confirmPayload: [String: String]) async throws(BHError) -> String {
        let resp = try await http.send(HTTPRequest(
            url: SIIEndpoints.voidConfirmURL,
            method: .post,
            formBody: confirmPayload,
            headers: SIIEndpoints.loaHeaders(referer: SIIEndpoints.voidPreviewURL.absoluteString),
            timeout: 20,
            allowRetry: false
        ))
        guard resp.isOK else { throw .server(statusCode: resp.statusCode) }
        return resp.htmlString
    }
}
