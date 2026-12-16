import Foundation

/// Writes the store on a background queue, one write after the other, so encoding a long history
/// never blocks the interface. Of several waiting versions only the newest is written.
public final class StoreWriter: @unchecked Sendable {
  private let write: @Sendable (StoreData) throws -> Void
  private let onError: @Sendable (Error) -> Void
  private let queue = DispatchQueue(label: "aparta-voice.store", qos: .utility)
  private let lock = NSLock()
  private var pending: StoreData?

  public convenience init(store: FileStore, onError: @escaping @Sendable (Error) -> Void = { _ in }) {
    // FileStore is immutable after init; the queue keeps its writes in order.
    nonisolated(unsafe) let store = store
    self.init(onError: onError) { try store.save($0) }
  }

  init(onError: @escaping @Sendable (Error) -> Void = { _ in }, write: @escaping @Sendable (StoreData) throws -> Void) {
    self.onError = onError
    self.write = write
  }

  public func save(_ data: StoreData) {
    lock.withLock { pending = data }
    queue.async { self.writePending() }
  }

  /// Saves and returns only when the data is on disk. For quitting the app.
  public func saveNow(_ data: StoreData) {
    lock.withLock { pending = data }
    queue.sync { writePending() }
  }

  private func writePending() {
    let data = lock.withLock {
      defer { pending = nil }
      return pending
    }
    guard let data else { return }
    do { try write(data) } catch { onError(error) }
  }
}
