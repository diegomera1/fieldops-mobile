import Foundation
import Security

/// The token is never stored in SQLite, UserDefaults or the photo cache.
struct SecureAccess {
  private let namespace: String

  init(namespace: String) { self.namespace = namespace }
  private var query: [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "dev.diegomera.fieldops.lab." + namespace,
      kSecAttrAccount as String: "active-session",
      kSecAttrSynchronizable as String: false,
    ]
  }
  func read() throws -> Credential? {
    var request = query
    request[kSecReturnData as String] = true
    request[kSecMatchLimit as String] = kSecMatchLimitOne
    var value: CFTypeRef?
    let status = SecItemCopyMatching(request as CFDictionary, &value)
    if status == errSecItemNotFound { return nil }
    guard status == errSecSuccess, let data = value as? Data else { throw FieldError.localStorage }
    return try JSONDecoder().decode(Credential.self, from: data)
  }
  func set(_ session: Credential) throws {
    let data = try JSONEncoder().encode(session)
    let values: [String: Any] = [
      kSecValueData as String: data,
      kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
    ]
    var status = SecItemUpdate(query as CFDictionary, values as CFDictionary)
    if status == errSecItemNotFound {
      let entry = query.merging(values, uniquingKeysWith: { _, new in new })
      status = SecItemAdd(entry as CFDictionary, nil)
    }
    guard status == errSecSuccess else { throw FieldError.localStorage }
  }
  func clear() throws {
    let status = SecItemDelete(query as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else {
      throw FieldError.localStorage
    }
  }
  @MainActor
  func openStore(_ person: Profile) throws -> LocalStore {
    let fm = FileManager.default
    let base = try fm.url(
      for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
    let key = Photograph.hash(Data((person.id + "|" + person.team).utf8))
    var folder = base.appendingPathComponent(namespace, isDirectory: true).appendingPathComponent(
      key, isDirectory: true)
    let attributes: [FileAttributeKey: Any] = [.protectionKey: FileProtectionType.complete]
    try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: attributes)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try folder.setResourceValues(values)
    let file = folder.appendingPathComponent("route.sqlite")
    let store = try LocalStore(file: file, owner: person)
    try fm.setAttributes(attributes, ofItemAtPath: file.path)
    return store
  }
}
