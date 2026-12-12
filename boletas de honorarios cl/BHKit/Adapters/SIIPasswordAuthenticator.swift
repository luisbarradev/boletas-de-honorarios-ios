import Foundation

public struct SIIPasswordAuthenticator: Authenticating, Sendable {
    public nonisolated init() {}

    public func login(credentials: Credentials, using http: any HTTPClient) async throws(BHError) {
        BHLogger.logAuth("🔐 Starting SII login for RUT \(credentials.rut.formatted)")
        // 1. Preload cookies from login page (non-fatal)
        _ = try? await http.send(HTTPRequest(
            url: SIIEndpoints.loginRefererURL,
            method: .get,
            timeout: 15,
            allowRetry: false
        ))

        // 2. Submit credentials to CAutInicio.cgi
        let payload: [String: String] = [
            "rut": credentials.rut.numberString,
            "dv": credentials.rut.checkDigit,
            "referencia": SIIEndpoints.homeURL.absoluteString,
            "411": "",
            "rutcntr": credentials.rut.formatted,
            "clave": credentials.password,
        ]

        let loginResp = try await http.send(HTTPRequest(
            url: SIIEndpoints.loginPostURL,
            method: .post,
            formBody: payload,
            headers: [
                "Origin": SIIEndpoints.originZeus,
                "Referer": SIIEndpoints.loginReferer,
            ],
            timeout: 20,
            allowRetry: false
        ))

        guard loginResp.isOK else {
            throw .server(statusCode: loginResp.statusCode)
        }

        // 2b. Check if CAutInicio returned an explicit SII error page (e.g. max concurrent sessions or bad password)
        if let siiError = Self.extractLoginErrorMessage(from: loginResp.htmlString) {
            BHLogger.logError("❌ SII login rejected: \(siiError)")
            throw .siiMessage(siiError)
        }

        // 3. Follow JS location.replace(...) or fallback to Mi SII home
        let finalResp = try await followJSRedirectOrHome(loginResp, using: http)
        guard finalResp.isOK else {
            throw .server(statusCode: finalResp.statusCode)
        }

        guard Self.looksLikeHome(finalResp) else {
            BHLogger.logError("❌ SII login validation failed (looksLikeHome=false, url=\(finalResp.url?.absoluteString ?? "-"))")
            throw .invalidCredentials
        }
        BHLogger.logAuth("✅ SII login verified (url=\(finalResp.url?.absoluteString ?? "-"))")
    }

    private func followJSRedirectOrHome(_ response: HTTPResponse, using http: any HTTPClient) async throws(BHError) -> HTTPResponse {
        let html = response.htmlString
        if let redirectURL = Self.extractJSRedirectURL(from: html),
           SIIEndpoints.isAllowedHost(redirectURL) {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(secondsFromGMT: 0)
            formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
            let expValue = formatter.string(from: Date().addingTimeInterval(7200))

            await http.setCookie(
                name: "NETSCAPE_LIVEWIRE.locexp",
                value: expValue,
                domain: ".sii.cl",
                path: "/",
                maxAgeSeconds: 7200
            )
            return try await http.send(HTTPRequest(url: redirectURL, method: .get, timeout: 15, allowRetry: true))
        }

        return try await http.send(HTTPRequest(url: SIIEndpoints.homeURL, method: .get, timeout: 15, allowRetry: true))
    }

    static func extractJSRedirectURL(from html: String) -> URL? {
        guard let regex = try? NSRegularExpression(
            pattern: #"location\.replace\(\s*["']([^"']+)["']\s*\)"#,
            options: [.caseInsensitive]
        ) else {
            return nil
        }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        guard let match = regex.firstMatch(in: html, range: range),
              match.numberOfRanges > 1,
              let urlRange = Range(match.range(at: 1), in: html) else {
            return nil
        }
        return URL(string: String(html[urlRange]))
    }

    static func looksLikeHome(_ response: HTTPResponse) -> Bool {
        if let url = response.url {
            let full = url.absoluteString.lowercased()
            if full.contains("ingresorutclave") || full.contains("cautinicio") {
                return false
            }
        }
        let text = response.htmlString.lowercased()
        if text.contains("ingresorutclave") || text.count < 500 {
            return false
        }
        let markers = ["mi sii", "servicios online", "situación tributaria"]
        return markers.contains { text.contains($0) }
    }

    static func extractLoginErrorMessage(from html: String) -> String? {
        let lower = html.lowercased()
        if lower.contains("superado el máximo de sesiones")
            || lower.contains("superado el maximo de sesiones")
            || lower.contains("500.720.27") {
            return "Superaste el máximo de sesiones activas en el SII. Espera unos minutos o cierra sesiones abiertas en sii.cl."
        }
        if lower.contains("clave tributaria ingresada no corresponde") || lower.contains("clave incorrecta") {
            return "RUT o Clave Tributaria incorrectos."
        }
        if lower.contains("clave tributaria se encuentra bloqueada") {
            return "Tu Clave Tributaria se encuentra bloqueada en el SII."
        }
        if lower.contains("el código de este mensaje es") || lower.contains("el codigo de este mensaje es") {
            let plain = ReportParser.stripHTML(html)
            if !plain.isEmpty {
                return String(plain.prefix(260))
            }
        }
        return nil
    }
}
