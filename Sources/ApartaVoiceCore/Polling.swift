import Foundation

// How often the app looks at things that can change behind its back. Each check wakes the app and,
// when a value changes, redraws views; so checks run rarely and only while someone can see the result.
public enum Polling {
  /// Permissions and engine status on the start page. Returning to the app refreshes at once anyway.
  public static let statusSeconds: Double = 15
  /// Models page; the VoiceStudio probe asks up to four local ports.
  public static let modelsSeconds: Double = 15

  /// A hidden, minimized or fully covered window needs no fresh status.
  public static func shouldRefresh(windowVisible: Bool) -> Bool { windowVisible }

  /// The still waveform of the resting pill preview (was a 20 fps animation).
  public static let restLevels: [Float] = (0..<9).map { i in Float(0.22 + 0.22 * sin(Double(i) * 0.8)) }
}
