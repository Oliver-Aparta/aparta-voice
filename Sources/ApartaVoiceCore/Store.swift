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
    guard FileManager.default.fileExists(atPath: file.path) else { return StoreData() }
    do {
      return try Self.decoder.decode(StoreData.self, from: Data(contentsOf: file))
    } catch {
      // Keep the unreadable file for recovery instead of overwriting it.
      try? FileManager.default.copyItem(at: file, to: file.appendingPathExtension("broken-\(Int(Date().timeIntervalSince1970))"))
      return StoreData()
    }
  }

  /// Deletes recordings that no transcript points to, e.g. after a crash mid-dictation.
  /// Call it only while no dictation is running. Returns how many files were removed.
  @discardableResult public func removeOrphanAudio(keeping names: Set<String>) -> Int {
    let fm = FileManager.default
    // An empty history or a backup of an unreadable store may mean the transcripts were lost, not deleted:
    // then the recordings are the only copy left and stay.
    let stored = (try? fm.contentsOfDirectory(atPath: directory.path)) ?? []
    guard !names.isEmpty, !stored.contains(where: { $0.hasPrefix("store.json.broken-") }) else { return 0 }
    let files = (try? fm.contentsOfDirectory(atPath: audioDirectory.path)) ?? []
    var removed = 0
    for name in files where !names.contains(name) {
      if (try? fm.removeItem(at: audioDirectory.appendingPathComponent(name))) != nil { removed += 1 }
    }
    return removed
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
