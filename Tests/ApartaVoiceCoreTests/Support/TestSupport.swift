import Foundation
import Network
import Testing
@testable import ApartaVoiceCore

extension Tag {
  /// Talks to a real local HTTP server inside the test process.
  @Tag static var http: Self
  /// Starts a child process.
  @Tag static var process: Self
  /// Touches the login keychain.
  @Tag static var keychain: Self
  /// Needs real speech models on this Mac; only runs with APARTA_INTEGRATION=1.
  @Tag static var integration: Self
}

enum Env {
  static var integration: Bool { ProcessInfo.processInfo.environment["APARTA_INTEGRATION"] == "1" }
}

/// A fresh directory that is removed again when the value goes away.
final class TempDir: @unchecked Sendable {
  let url: URL

  init() {
    url = FileManager.default.temporaryDirectory.appendingPathComponent("aparta-tests-\(UUID().uuidString)", isDirectory: true)
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
  }

  deinit { try? FileManager.default.removeItem(at: url) }

  func file(_ name: String, _ contents: String = "") throws -> URL {
    let f = url.appendingPathComponent(name)
    try FileManager.default.createDirectory(at: f.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(contents.utf8).write(to: f)
    return f
  }

  /// A shell script that can stand in for a command line tool.
  func executable(_ name: String, _ script: String) throws -> URL {
    let f = try file(name, "#!/bin/sh\n" + script + "\n")
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: f.path)
    return f
  }

  /// A short 16 kHz WAV in the format the engines read.
  func wav(_ name: String = "clip.wav", seconds: Double = 0.1) throws -> URL {
    let f = url.appendingPathComponent(name)
    let n = Int(seconds * Double(Wav.sampleRate))
    try Wav.write((0..<n).map { Float(sin(Double($0) / 8)) * 0.3 }, to: f)
    return f
  }
}

/// A minimal HTTP/1.1 server on 127.0.0.1 with a random port, answering every request with the handler.
/// Lets the engines' real URLSession code run against a real socket, including headers, bodies and redirects.
final class LoopbackServer: @unchecked Sendable {
  struct Request: Sendable {
    let method: String
    let path: String
    let headers: [String: String]
    let body: Data

    func header(_ name: String) -> String? { headers[name.lowercased()] }
    var text: String { String(decoding: body, as: UTF8.self) }
    var json: [String: Any]? { (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] }
  }

  struct Response: Sendable {
    var status = 200
    var headers: [String: String] = [:]
    var body = Data()

    static func json(_ text: String, status: Int = 200) -> Response {
      Response(status: status, headers: ["Content-Type": "application/json"], body: Data(text.utf8))
    }

    static func redirect(to url: String) -> Response { Response(status: 302, headers: ["Location": url]) }
  }

  private let listener: NWListener
  private let queue = DispatchQueue(label: "apa.tests.loopback")
  private let handler: @Sendable (Request) -> Response
  private let lock = NSLock()
  private var received: [Request] = []
  private(set) var port: UInt16 = 0

  var url: String { "http://127.0.0.1:\(port)" }
  var requests: [Request] { lock.withLock { received } }

  init(_ handler: @escaping @Sendable (Request) -> Response) async throws {
    self.handler = handler
    let params = NWParameters.tcp
    params.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
    listener = try NWListener(using: params)
    listener.newConnectionHandler = { [weak self] connection in self?.serve(connection) }
    port = try await withCheckedThrowingContinuation { (cont: CheckedContinuation<UInt16, Error>) in
      let once = Once()
      listener.stateUpdateHandler = { [listener] state in
        switch state {
        case .ready: once.run { cont.resume(returning: listener.port?.rawValue ?? 0) }
        case .failed(let error): once.run { cont.resume(throwing: error) }
        default: break
        }
      }
      listener.start(queue: queue)
    }
  }

  deinit { listener.cancel() }

  private func serve(_ connection: NWConnection) {
    connection.start(queue: queue)
    receive(connection, buffer: Data())
  }

  private func receive(_ connection: NWConnection, buffer: Data) {
    connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] chunk, _, done, error in
      guard let self else { return }
      var buffer = buffer
      if let chunk { buffer.append(chunk) }
      if let request = Self.parse(buffer) {
        self.lock.withLock { self.received.append(request) }
        self.respond(connection, self.handler(request))
      } else if done || error != nil {
        connection.cancel()
      } else {
        self.receive(connection, buffer: buffer)
      }
    }
  }

  /// The complete request, or nil while headers or body are still arriving.
  static func parse(_ data: Data) -> Request? {
    guard let end = data.range(of: Data("\r\n\r\n".utf8)) else { return nil }
    let head = String(decoding: data[..<end.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
    let line = head[0].split(separator: " ")
    var headers: [String: String] = [:]
    for h in head.dropFirst() {
      guard let colon = h.firstIndex(of: ":") else { continue }
      headers[h[..<colon].lowercased()] = h[h.index(after: colon)...].trimmingCharacters(in: .whitespaces)
    }
    let length = Int(headers["content-length"] ?? "0") ?? 0
    let body = data[end.upperBound...]
    guard body.count >= length else { return nil }
    return Request(method: String(line[0]), path: String(line[1]), headers: headers, body: Data(body.prefix(length)))
  }

  private func respond(_ connection: NWConnection, _ r: Response) {
    var head = "HTTP/1.1 \(r.status) \(HTTPURLResponse.localizedString(forStatusCode: r.status))\r\n"
    for (k, v) in r.headers { head += "\(k): \(v)\r\n" }
    head += "Content-Length: \(r.body.count)\r\nConnection: close\r\n\r\n"
    connection.send(content: Data(head.utf8) + r.body, completion: .contentProcessed { _ in connection.cancel() })
  }
}

/// Runs a closure at most once, from any thread.
final class Once: @unchecked Sendable {
  private let lock = NSLock()
  private var done = false

  func run(_ body: () -> Void) {
    let first = lock.withLock {
      defer { done = true }
      return !done
    }
    if first { body() }
  }
}

extension Settings {
  /// Default settings with a few fields changed, for one test case.
  static func with(_ change: (inout Settings) -> Void) -> Settings {
    var s = Settings()
    change(&s)
    return s
  }
}
