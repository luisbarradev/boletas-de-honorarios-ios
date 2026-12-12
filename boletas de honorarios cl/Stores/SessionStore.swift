import Foundation
import Observation
import SwiftData

@Observable
final class SessionStore {
    enum AuthState: Equatable {
        case signedOut
        case locked
        case signedIn(rut: String)
    }

    var state: AuthState = .signedOut
    var isAuthenticating = false
    var authError: String?
    var taxpayerName: String = ""

    var biometricLockEnabled: Bool {
        didSet { UserDefaults.standard.set(biometricLockEnabled, forKey: Self.biometricKey) }
    }

    var hideAmounts: Bool {
        didSet { UserDefaults.standard.set(hideAmounts, forKey: Self.hideAmountsKey) }
    }

    private(set) var client: BHClient?

    private static let biometricKey = "bh.biometricLockEnabled"
    private static let hideAmountsKey = "bh.hideAmounts"

    init() {
        self.biometricLockEnabled = UserDefaults.standard.bool(forKey: Self.biometricKey)
        self.hideAmounts = UserDefaults.standard.bool(forKey: Self.hideAmountsKey)
    }

    func restoreSavedSessionIfAvailable() async {
        guard case .signedOut = state else { return }
        guard let saved = KeychainStore.load() else { return }

        guard let rut = try? RUT(saved.rut, validateCheckDigit: false),
              let creds = try? Credentials(rut: rut, password: saved.password) else {
            return
        }

        self.client = BHClient(credentials: creds)
        if biometricLockEnabled {
            self.state = .locked
        } else {
            self.state = .signedIn(rut: rut.formatted)
        }
    }

    func unlockWithBiometrics() async {
        let ok = await BiometricGate.authenticate()
        if ok, let client {
            let rut = client.credentials.rut.formatted
            state = .signedIn(rut: rut)
        }
    }

    func lockIfNeeded() {
        if biometricLockEnabled, case .signedIn = state {
            state = .locked
        }
    }

    func signIn(rutString: String, password: String, rememberInKeychain: Bool, enableBiometrics: Bool) async {
        authError = nil
        isAuthenticating = true
        defer { isAuthenticating = false }

        do {
            let rut = try RUT(rutString)
            let creds = try Credentials(rut: rut, password: password)
            let newClient = BHClient(credentials: creds)
            try await newClient.login()

            if rememberInKeychain {
                try? KeychainStore.save(rut: rut.plain, password: password)
                biometricLockEnabled = enableBiometrics
            } else {
                KeychainStore.clear()
                biometricLockEnabled = false
            }

            self.client = newClient
            self.state = .signedIn(rut: rut.formatted)
        } catch let error as BHError {
            authError = error.localizedDescription
        } catch {
            authError = error.localizedDescription
        }
    }

    func signOut(modelContext: ModelContext?, pdfStore: PDFStore?, reportsStore: ReportsStore?) async {
        if let client {
            await client.logout()
        }
        KeychainStore.clear()
        biometricLockEnabled = false
        client = nil
        taxpayerName = ""
        authError = nil
        reportsStore?.clearMemory()
        pdfStore?.clearCache()

        if let modelContext {
            try? modelContext.delete(model: CachedAnnualReport.self)
            try? modelContext.delete(model: CachedMonthlyReport.self)
            try? modelContext.save()
        }

        state = .signedOut
    }
}
