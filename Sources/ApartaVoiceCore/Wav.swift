import Foundation

public enum Wav {
  public static let sampleRate = 16_000

  // 16 kHz mono 16-bit PCM: what every local engine accepts.
  public static func write(_ samples: [Float], to url: URL) throws {
    var data = Data(capacity: 44 + samples.count * 2)
    func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
    func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
    let bytes = UInt32(samples.count * 2)
    data.append(contentsOf: Array("RIFF".utf8)); u32(36 + bytes)
    data.append(contentsOf: Array("WAVEfmt ".utf8)); u32(16); u16(1); u16(1)
    u32(UInt32(sampleRate)); u32(UInt32(sampleRate * 2)); u16(2); u16(16)
    data.append(contentsOf: Array("data".utf8)); u32(bytes)
    for s in samples {
      let v = Int16(max(-1, min(1, s)) * 32767)
      withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) }
    }
    try data.write(to: url, options: [.atomic])
  }

  /// Reads a 16-bit mono WAV as written by `write` back into samples in [-1, 1].
  public static func read(_ url: URL) throws -> [Float] {
    let data = try Data(contentsOf: url)
    func u32(_ at: Int) -> Int { Int(data[at..<at + 4].withUnsafeBytes { $0.loadUnaligned(as: UInt32.self).littleEndian }) }
    var at = 12
    while at + 8 <= data.count {
      let size = u32(at + 4)
      if data[at..<at + 4].elementsEqual("data".utf8) {
        let end = min(data.count, at + 8 + size)
        return data[(at + 8)..<end].withUnsafeBytes { raw in
          (0..<raw.count / 2).map { Float(Int16(littleEndian: raw.loadUnaligned(fromByteOffset: $0 * 2, as: Int16.self))) / 32768 }
        }
      }
      at += 8 + size + (size & 1)
    }
    throw EngineError("WAV ohne Audiodaten")
  }

  public static func rms(_ samples: ArraySlice<Float>) -> Float {
    guard !samples.isEmpty else { return 0 }
    return (samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)).squareRoot()
  }
}
