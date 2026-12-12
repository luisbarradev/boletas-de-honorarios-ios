import Foundation

enum SIIEndpoints {
    static let loginPostURL = URL(string: "https://zeusr.sii.cl/cgi_AUT2000/CAutInicio.cgi")!
    static let logoutURL = URL(string: "https://zeusr.sii.cl/cgi_AUT2000/autTermino.cgi")!
    static let loginReferer = "https://zeusr.sii.cl//AUT2000/InicioAutenticacion/IngresoRutClave.html?https://misiir.sii.cl/cgi_misii/siihome.cgi"
    static let loginRefererURL = URL(string: loginReferer)!
    static let homeURL = URL(string: "https://misiir.sii.cl/cgi_misii/siihome.cgi")!
    static let recoverPasswordURL = URL(string: "https://zeusr.sii.cl/AUT2000/InicioAutenticacion/IngresoRutClave.html")!

    static let baseIMT = "https://loa.sii.cl/cgi_IMT"
    static let originLOA = "https://loa.sii.cl"
    static let originZeus = "https://zeusr.sii.cl"

    static let annualReportURL = URL(string: "\(baseIMT)/TMBCOC_InformeAnualBhe.cgi")!
    static let monthlyReportURL = URL(string: "\(baseIMT)/TMBCOC_InformeMensualBhe.cgi")!
    static let invoicePDFURL = URL(string: "\(baseIMT)/TMBCOT_ConsultaBoletaPdf.cgi")!

    // Emisión (E0-E3)
    static let issuanceInitURL = URL(string: "\(baseIMT)/TMBECN_ValidaTimbrajeContrib.cgi")!
    static let issuanceFormURL = URL(string: "\(baseIMT)/TMBECN_PresentaDatosBoleta.cgi")!
    static let issuancePreviewURL = URL(string: "\(baseIMT)/TMBECN_ConfirmaTimbrajeContrib.cgi")!
    static let issuanceConfirmURL = URL(string: "\(baseIMT)/TMBECN_BoletaHonorariosElectronica.cgi")!

    // Anulación (A0-A2)
    static let voidInitURL = URL(string: "\(baseIMT)/TMBANU_PrevalidaAnulacion.cgi")!
    static let voidPreviewURL = URL(string: "\(baseIMT)/TMBANU_ConfirmarAnulacion.cgi")!
    static let voidConfirmURL = URL(string: "\(baseIMT)/TMBANU_RecepcionAnulacion.cgi")!

    static let defaultHeaders: [String: String] = [
        "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10.15; rv:142.0) Gecko/20100101 Firefox/142.0",
        "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
        "Accept-Language": "es-CL,es-ES;q=0.8,es;q=0.5",
        "Connection": "keep-alive",
        "Upgrade-Insecure-Requests": "1",
        "Sec-Fetch-Dest": "document",
        "Sec-Fetch-Mode": "navigate",
        "Sec-Fetch-Site": "same-origin",
        "Sec-Fetch-User": "?1",
    ]

    static func loaHeaders(referer: String) -> [String: String] {
        [
            "Referer": referer,
            "Origin": originLOA,
        ]
    }

    static func isAllowedHost(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", let host = url.host?.lowercased() else {
            return false
        }
        return host == "sii.cl" || host.hasSuffix(".sii.cl")
    }
}
