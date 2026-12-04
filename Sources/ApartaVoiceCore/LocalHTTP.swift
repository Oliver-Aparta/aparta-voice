import Foundation

// Optional engines and language models may only talk to this Mac. One address check and one session for all of them.
public enum LocalHTTP {
  static let hosts: Set<String> = ["localhost", "127.0.0.1", "::1", "[::1]"]

  /// The URL if it is http(s) on a loopback host without user info; nil for anything that could leave the machine.
  public static func url(_ string: String) -> URL? {
    guard let url = URL(string: string), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
      let host = url.host(percentEncoded: false)?.lowercased(), hosts.contains(host), url.user == nil
    else { return nil }
    return url
  }

  /// Ephemeral (nothing cached on disk), no proxy, and no redirects: a local server must not be able
  /// to forward audio or text to another host.
  public static let session: URLSession = {
    let config = URLSessionConfiguration.ephemeral
    config.connectionProxyDictionary = [:]
    return URLSession(configuration: config, delegate: NoRedirects(), delegateQueue: nil)
  }()

  final class NoRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(
      _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest
    ) async -> URLRequest? { nil }
  }
}
