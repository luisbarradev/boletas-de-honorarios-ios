import Foundation

public struct HTTPRequest: Sendable {
    public enum Method: String, Sendable {
        case get = "GET"
        case post = "POST"
    }

    public let url: URL
    public let method: Method
    public let queryItems: [URLQueryItem]
    public let formBody: [String: String]?
    public let headers: [String: String]
    public let timeout: TimeInterval
    public let allowRetry: Bool

    public init(
        url: URL,
        method: Method = .get,
        queryItems: [URLQueryItem] = [],
        formBody: [String: String]? = nil,
        headers: [String: String] = [:],
        timeout: TimeInterval = 15,
        allowRetry: Bool = false
    ) {
        self.url = url
        self.method = method
        self.queryItems = queryItems
        self.formBody = formBody
        self.headers = headers
        self.timeout = timeout
        self.allowRetry = allowRetry
    }
}

public struct HTTPResponse: Sendable {
    public let url: URL?
    public let statusCode: Int
    public let headers: [String: String]
    public let data: Data

    public init(url: URL?, statusCode: Int, headers: [String: String], data: Data) {
        self.url = url
        self.statusCode = statusCode
        self.headers = headers
        self.data = data
    }

    public var isOK: Bool { (200..<300).contains(statusCode) }

    public var contentType: String {
        headers.first(where: { $0.key.caseInsensitiveCompare("Content-Type") == .orderedSame })?.value ?? ""
    }

    public var htmlString: String {
        let ct = contentType.lowercased()
        if ct.contains("utf-8") || ct.contains("utf8") {
            if let utf8 = String(data: data, encoding: .utf8) {
                return utf8
            }
        }
        if ct.contains("iso-8859-1") || ct.contains("latin1") {
            if let latin1 = String(data: data, encoding: .isoLatin1) {
                return latin1
            }
        }
        // Inspect meta charset when Content-Type omits charset (e.g. CAutInicio.cgi is UTF-8, loa.sii.cl is ISO-8859-1)
        if let utf8 = String(data: data, encoding: .utf8),
           utf8.prefix(512).lowercased().contains("utf-8") {
            return utf8
        }
        if let latin1 = String(data: data, encoding: .isoLatin1) {
            return latin1
        }
        return String(data: data, encoding: .windowsCP1252) ?? String(decoding: data, as: UTF8.self)
    }
}

public protocol HTTPClient: Sendable {
    func send(_ request: HTTPRequest) async throws(BHError) -> HTTPResponse
    func setCookie(name: String, value: String, domain: String, path: String, maxAgeSeconds: TimeInterval) async
    func clearCookies() async
}

public protocol Authenticating: Sendable {
    func login(credentials: Credentials, using http: any HTTPClient) async throws(BHError)
}

public protocol JSEvaluating: Sendable {
    nonisolated func evaluateObject(script: String, variable: String) throws(BHError) -> [String: String]
}
