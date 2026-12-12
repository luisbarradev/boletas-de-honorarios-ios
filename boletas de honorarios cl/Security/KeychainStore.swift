import Foundation
import Security

enum KeychainStore {
    private static let service = "luisfranciscobarra.boletas-de-honorarios-cl.sii"
    private static let rutAccount = "sii.rut"
    private static let passwordAccount = "sii.password"

    static func save(rut: String, password: String) throws {
        try setString(rut, for: rutAccount)
        try setString(password, for: passwordAccount)
    }

    static func load() -> (rut: String, password: String)? {
        guard let rut = getString(for: rutAccount),
              let password = getString(for: passwordAccount),
              !rut.isEmpty, !password.isEmpty else {
            return nil
        }
        return (rut, password)
    }

    static func clear() {
        delete(account: rutAccount)
        delete(account: passwordAccount)
    }

    private static func setString(_ value: String, for account: String) throws {
        let data = Data(value.utf8)
        delete(account: account)

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            kSecValueData as String: data,
        ]
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
    }

    private static func getString(for account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    private static func delete(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}
