import Foundation

// Single JSON file with atomic writes in ~/Library/Application Support/Aparta Voice.
public final class FileStore {
  public let directory: URL
  public let audioDirectory: URL
  let file: URL

  public init(directory: URL) {
    self.directory = directory
    audioDirectory = directory.appendingPathComponent("Audio", isDirectory: true)
    file = directory.appendingPathComponent("store.json")
    try? FileManager.default.createDirectory(at: audioDirectory, withIntermediateDirectories: true)
    // Transcripts and recordings are private: only this user may open the folder.
    try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
  }

  static let directoryName = "Aparta Voice"
  /// The app was called "APA Voice" before.
  static let legacyDirectoryName = "APA Voice"

  /// Moves the folder of the old app name over on first use.
  public static var defaultDirectory: URL {
    let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    let directory = support.appendingPathComponent(directoryName, isDirectory: true)
    moveLegacy(support.appendingPathComponent(legacyDirectoryName, isDirectory: true), to: directory)
    return directory
  }

  /// Moves `old` to `new` once, only if `new` does not exist yet.
  static func moveLegacy(_ old: URL, to new: URL) {
    let fm = FileManager.default
    guard fm.fileExists(atPath: old.path), !fm.fileExists(atPath: new.path) else { return }
    try? fm.moveItem(at: old, to: new)
  }

  static let encoder: JSONEncoder = {
    let e = JSONEncoder()
    e.outputFormatting = [.prettyPrinted, .sortedKeys]
    e.dateEncodingStrategy = .iso8601
    return e
  }()

  static let decoder: JSONDecoder = {
    let d = JSONDecoder()
    d.dateDecodingStrategy = .iso8601
    return d
  }()

  public func load() -> StoreData {
    guard let data = try? Data(contentsOf: file) else { return StoreData() }
    do {
      return try Self.decoder.decode(StoreData.self, from: data)
    } catch {
      // Keep the unreadable file for recovery instead of overwriting it.
      try? FileManager.default.copyItem(at: file, to: file.appendingPathExtension("broken-\(Int(Date().timeIntervalSince1970))"))
      return StoreData()
    }
  }

  public func save(_ data: StoreData) throws {
    var copy = data
    copy.settings.llmKey = ""  // kept in the keychain
    try Self.encoder.encode(copy).write(to: file, options: [.atomic])
  }

  public func export(_ data: StoreData, to url: URL) throws {
    var copy = data
    copy.settings.llmKey = ""
    try Self.encoder.encode(copy).write(to: url, options: [.atomic])
  }
}
