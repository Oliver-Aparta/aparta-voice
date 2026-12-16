import Foundation
import Security

// Secrets (an optional LLM API key) live in the login keychain, never in store.json.
public enum Keychain {
  static let service = AppIdentity.bundleID
  /// Service names of earlier bundle IDs (newest first); a value found there is moved to `service` once.
  static let legacyServices = ["github.oliver-aparta.apa-voice", "de.apa.voice"]

  public static func get(_ account: String) -> String { get(account, service: service, legacy: legacyServices) }

  /// Reads `service`; if empty, moves the first value found under `legacy` over to `service`.
  static func get(_ account: String, service: String, legacy: [String]) -> String {
    for name in [service] + legacy {
      let value = get(account, service: name)
      guard !value.isEmpty else { continue }
      if name != service { set(account, value, service: service, legacy: legacy) }
      return value
    }
    return ""
  }

  static func get(_ account: String, service: String) -> String {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
      kSecAttrAccount as String: account, kSecReturnData as String: true,
    ]
    var out: AnyObject?
    guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return "" }
    return String(data: data, encoding: .utf8) ?? ""
  }

  /// Returns false when the Keychain refused the write; the previous value then stays in place.
  @discardableResult public static func set(_ account: String, _ value: String) -> Bool { set(account, value, service: service, legacy: legacyServices) }

  /// Also clears the old services once the new one holds `value`; a deleted key must not come back from there.
  @discardableResult static func set(_ account: String, _ value: String, service: String, legacy: [String]) -> Bool {
    guard set(account, value, service: service) else { return false }
    return legacy.map { set(account, "", service: $0) }.allSatisfy { $0 }
  }

  @discardableResult static func set(_ account: String, _ value: String, service: String) -> Bool {
    let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    guard !value.isEmpty else {
      let status = SecItemDelete(base as CFDictionary)
      return status == errSecSuccess || status == errSecItemNotFound
    }
    let data = Data(value.utf8)
    let updated = SecItemUpdate(base as CFDictionary, [kSecValueData as String: data] as CFDictionary)
    guard updated == errSecItemNotFound else { return updated == errSecSuccess }
    var add = base
    add[kSecValueData as String] = data
    return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
  }
}
