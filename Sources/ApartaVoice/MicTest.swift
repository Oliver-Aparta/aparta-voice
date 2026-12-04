import ApartaVoiceCore
import AppKit
import CoreAudio

// `open -n "Aparta Voice.app" --args --mic-test`: records a few seconds from every microphone option with the
// app's own permission and transcribes it, so recording problems can be checked without the hotkey.
// The report goes to ~/Library/Application Support/Aparta Voice/mictest.txt.
@MainActor
enum MicTest {
  static var requested: Bool { ProcessInfo.processInfo.arguments.contains("--mic-test") }

  static func run(model: AppModel) async {
    var lines = ["Aparta Voice Mikrofontest \(Date().formatted(date: .numeric, time: .standard))"]
    lines.append("Standard-Eingang: \(AudioRecorder.defaultInputName)")
    let options = [Microphone(id: "", name: "Automatisch")] + AudioRecorder.microphones()
    for mic in options {
      let recorder = AudioRecorder()
      do {
        try recorder.start(microphoneUID: mic.id)
        try? await Task.sleep(for: .seconds(4))
        let samples = recorder.stop()
        let seconds = Double(samples.count) / Double(Wav.sampleRate)
        let db = 20 * log10(max(Wav.rms(samples[...]), 1e-9))
        var line = "\(mic.name): \(String(format: "%.1f", seconds)) s, \(String(format: "%.0f", db)) dB, Gerät \(recorder.deviceName)"
        if seconds >= 0.35, Wav.rms(samples[...]) >= 0.002 {
          let wav = FileManager.default.temporaryDirectory.appendingPathComponent("mictest.wav")
          try? Wav.write(samples, to: wav)
          let text = (try? await AppleEngine().transcribe(wav: wav, settings: model.settings, vocabulary: [])) ?? "(Fehler)"
          line += " → „\(text)“"
        } else {
          line += " → Nichts gehört"
        }
        lines.append(line)
      } catch {
        lines.append("\(mic.name): Start fehlgeschlagen: \(error.localizedDescription)")
      }
      try? await Task.sleep(for: .seconds(1))
    }
    let url = model.audioURL("x").deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("mictest.txt")
    try? lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
    NSApp.terminate(nil)
  }
}
