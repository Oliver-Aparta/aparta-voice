import Foundation
import os

private let log = Logger(subsystem: AppIdentity.bundleID, category: "store")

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

  static var supportDirectory: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0] }
  static var newDirectory: URL { supportDirectory.appendingPathComponent(directoryName, isDirectory: true) }
  static var legacyDirectory: URL { supportDirectory.appendingPathComponent(legacyDirectoryName, isDirectory: true) }

  /// The data folder. Reading it has no side effect, so tests and helpers never move the user's real data.
  public static var defaultDirectory: URL { currentDirectory(legacy: legacyDirectory, new: newDirectory) }

  /// The old folder stays in use while it has not been moved, so a failed move never hides the user's data.
  static func currentDirectory(legacy: URL, new: URL) -> URL { needsMove(legacy, to: new) ? legacy : new }

  /// Moves the folder of the old app name over. Call once at launch, before anything opens the data folder.
  /// After a failure the app keeps using the old folder and tries again at the next launch.
  public static func migrateLegacyDirectory() {
    do {
      try moveLegacy(legacyDirectory, to: newDirectory)
    } catch {
      log.error("Moving the old data folder failed: \(error.localizedDescription)")
    }
  }

  /// Moves `old` to `new` once, only if `new` does not exist yet.
  static func moveLegacy(_ old: URL, to new: URL) throws {
    if needsMove(old, to: new) { try FileManager.default.moveItem(at: old, to: new) }
  }

  private static func needsMove(_ old: URL, to new: URL) -> Bool {
    FileManager.default.fileExists(atPath: old.path) && !FileManager.default.fileExists(atPath: new.path)
  }

  /// Settings store chosen models as full paths; points those that moved with the folder to their new place.
  public static func updateMovedPaths(_ settings: inout Settings) {
    updateMovedPaths(&settings, from: legacyDirectory, to: defaultDirectory)
  }

  static func updateMovedPaths(_ settings: inout Settings, from old: URL, to new: URL) {
    for key in [\Settings.parakeetModel, \.whisperModel, \.whisperBinary] {
      let path = (settings[keyPath: key] as NSString).expandingTildeInPath
      guard path.hasPrefix(old.path + "/"), !FileManager.default.fileExists(atPath: path) else { continue }
      settings[keyPath: key] = new.path + path.dropFirst(old.path.count)
    }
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
