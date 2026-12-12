import Foundation
import OSLog

enum BHLogger {
    #if DEBUG
    static let http = Logger(subsystem: "luisfranciscobarra.boletas-de-honorarios-cl", category: "BHKit.HTTP")
    static let auth = Logger(subsystem: "luisfranciscobarra.boletas-de-honorarios-cl", category: "BHKit.Auth")
    static let client = Logger(subsystem: "luisfranciscobarra.boletas-de-honorarios-cl", category: "BHKit.Client")
    #endif

    static nonisolated func logHTTP(_ message: String) {
        #if DEBUG
        http.debug("\(message, privacy: .public)")
        #endif
    }

    static nonisolated func logAuth(_ message: String) {
        #if DEBUG
        auth.debug("\(message, privacy: .public)")
        #endif
    }

    static nonisolated func logClient(_ message: String) {
        #if DEBUG
        client.debug("\(message, privacy: .public)")
        #endif
    }

    static nonisolated func logError(_ message: String) {
        #if DEBUG
        client.error("\(message, privacy: .public)")
        #endif
    }
}
