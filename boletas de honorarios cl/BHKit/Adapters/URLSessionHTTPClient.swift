import Foundation

public actor URLSessionHTTPClient: HTTPClient {
    private let session: URLSession
    private let cookieStorage: HTTPCookieStorage?
    private let retryStatusCodes: Set<Int> = [429, 500, 502, 503, 504]

    public init() {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = true
        config.httpCookieAcceptPolicy = .always
        config.httpAdditionalHeaders = SIIEndpoints.defaultHeaders
        config.waitsForConnectivity = false
        self.cookieStorage = config.httpCookieStorage
        self.session = URLSession(configuration: config)
    }

    public func send(_ request: HTTPRequest) async throws(BHError) -> HTTPResponse {
        guard SIIEndpoints.isAllowedHost(request.url) else {
            throw .unexpectedResponse
        }

        var components = URLComponents(url: request.url, resolvingAgainstBaseURL: false)
        if !request.queryItems.isEmpty {
            let existing = components?.queryItems ?? []
            components?.queryItems = existing + request.queryItems
        }
        guard let finalURL = components?.url else {
            throw .unexpectedResponse
        }

        var urlRequest = URLRequest(url: finalURL)
        urlRequest.httpMethod = request.method.rawValue
        urlRequest.timeoutInterval = request.timeout

        for (key, value) in request.headers {
            urlRequest.setValue(value, forHTTPHeaderField: key)
        }

        if let formBody = request.formBody {
            urlRequest.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            urlRequest.httpBody = Self.encodeFormURLEncodedLatin1(formBody)
        }

        let maxAttempts = (request.allowRetry && request.method == .get) ? 3 : 1
        var attempt = 0

        #if DEBUG
        let formKeys = request.formBody?.keys.sorted().joined(separator: ", ") ?? ""
        BHLogger.logHTTP("➡️ \(request.method.rawValue) \(finalURL.absoluteString)\(formKeys.isEmpty ? "" : " [form keys: \(formKeys)]")")
        #endif

        while true {
            attempt += 1
            if Task.isCancelled { throw .cancelled }
            let start = Date()

            do {
                let (data, response) = try await session.data(for: urlRequest)
                guard let http = response as? HTTPURLResponse else {
                    throw BHError.unexpectedResponse
                }

                #if DEBUG
                let elapsedMs = Int(Date().timeIntervalSince(start) * 1000)
                let finalStr = http.url?.absoluteString ?? finalURL.absoluteString
                let ct = http.value(forHTTPHeaderField: "Content-Type") ?? "-"
                let cookieNames = (cookieStorage?.cookies ?? []).map { "\($0.name)@\($0.domain)" }.joined(separator: ", ")
                BHLogger.logHTTP("⬅️ \(http.statusCode) (\(elapsedMs)ms, \(data.count)B, \(ct)) \(finalStr)")
                if !cookieNames.isEmpty {
                    BHLogger.logHTTP("🍪 cookies: [\(cookieNames)]")
                }
                #endif

                if retryStatusCodes.contains(http.statusCode), attempt < maxAttempts {
                    BHLogger.logHTTP("🔁 Retry \(attempt)/\(maxAttempts) for HTTP \(http.statusCode)")
                    let delayNs = UInt64(0.6 * pow(2.0, Double(attempt - 1)) * 1_000_000_000)
                    try? await Task.sleep(nanoseconds: delayNs)
                    continue
                }

                var headerMap: [String: String] = [:]
                for (k, v) in http.allHeaderFields {
                    headerMap[String(describing: k)] = String(describing: v)
                }

                return HTTPResponse(
                    url: http.url,
                    statusCode: http.statusCode,
                    headers: headerMap,
                    data: data
                )
            } catch let bhError as BHError {
                throw bhError
            } catch is CancellationError {
                throw .cancelled
            } catch let urlError as URLError {
                BHLogger.logError("❌ URLError \(urlError.code.rawValue): \(urlError.localizedDescription) on \(finalURL.absoluteString)")
                if urlError.code == .cancelled { throw .cancelled }
                if attempt < maxAttempts {
                    let delayNs = UInt64(0.6 * pow(2.0, Double(attempt - 1)) * 1_000_000_000)
                    try? await Task.sleep(nanoseconds: delayNs)
                    continue
                }
                throw .network(urlError.code)
            } catch {
                throw .unexpectedResponse
            }
        }
    }

    public func setCookie(name: String, value: String, domain: String, path: String, maxAgeSeconds: TimeInterval) async {
        let props: [HTTPCookiePropertyKey: Any] = [
            .name: name,
            .value: value,
            .domain: domain,
            .path: path,
            .secure: "TRUE",
            .expires: Date().addingTimeInterval(maxAgeSeconds),
        ]
        if let cookie = HTTPCookie(properties: props) {
            cookieStorage?.setCookie(cookie)
        }
    }

    public func clearCookies() async {
        cookieStorage?.cookies?.forEach { cookieStorage?.deleteCookie($0) }
    }

    /// Form-encodes key/value pairs using ISO-8859-1 bytes (matching SII's CGI expectation).
    private static func encodeFormURLEncodedLatin1(_ params: [String: String]) -> Data {
        func escape(_ string: String) -> String {
            let bytes = string.data(using: .isoLatin1) ?? Data(string.utf8)
            var out = ""
            out.reserveCapacity(bytes.count)
            for byte in bytes {
                switch byte {
                case 0x30...0x39, 0x41...0x5A, 0x61...0x7A, 0x2D, 0x2E, 0x5F, 0x7E:
                    out.append(Character(UnicodeScalar(byte)))
                case 0x20:
                    out.append("+")
                default:
                    out.append(String(format: "%%%02X", byte))
                }
            }
            return out
        }

        let body = params
            .map { "\(escape($0.key))=\(escape($0.value))" }
            .joined(separator: "&")
        return Data(body.utf8)
    }
}
