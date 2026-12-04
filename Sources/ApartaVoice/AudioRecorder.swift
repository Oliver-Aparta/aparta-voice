@preconcurrency import AVFoundation
import ApartaVoiceCore
import CoreAudio
import os

private let log = Logger(subsystem: "github.oliver-aparta.aparta-voice", category: "audio")

struct Microphone: Identifiable, Hashable {
  var id: String  // CoreAudio device UID
  var name: String
  var bluetooth = false  // Recording from it switches headphones to the low-quality call profile.
}

// Captures the microphone and keeps 16 kHz mono samples in memory; publishes levels for the waveform.
// Uses AVCaptureSession, not AVAudioEngine: the engine first binds the default input and starts the default
// output, which flips Bluetooth headphones into the call profile (HFP) even when another mic is selected.
// A capture session opens only the chosen microphone, so music keeps playing unchanged on any output.
@MainActor
final class AudioRecorder {
  var onLevel: ((Float) -> Void)? {
    didSet { sink.onLevel = onLevel }
  }
  private(set) var isRecording = false
  private var session: AVCaptureSession?
  private let buffer = SampleBuffer()
  private lazy var sink = CaptureSink(buffer: buffer)
  private let queue = DispatchQueue(label: "github.oliver-aparta.aparta-voice.capture")

  static func microphones() -> [Microphone] {
    discovery().map { Microphone(id: $0.uniqueID, name: $0.localizedName, bluetooth: isBluetooth($0)) }
  }

  static func requestPermission() async -> Bool {
    await AVCaptureDevice.requestAccess(for: .audio)
  }

  static var defaultInputName: String { AVCaptureDevice.default(for: .audio)?.localizedName ?? "keiner" }

  private(set) var deviceName = ""

  static var permission: AVAuthorizationStatus { AVCaptureDevice.authorizationStatus(for: .audio) }

  private static func discovery() -> [AVCaptureDevice] {
    AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified).devices
  }

  private static func isBluetooth(_ device: AVCaptureDevice) -> Bool {
    let t = UInt32(bitPattern: device.transportType)
    return t == kAudioDeviceTransportTypeBluetooth || t == kAudioDeviceTransportTypeBluetoothLE
  }

  // "Automatisch": the system default input, unless that is a Bluetooth headset. Its microphone would
  // switch the headphones to the call profile, so music sounds hollow or stops. The built-in microphone
  // keeps playback untouched; without one we fall back to the default.
  private static func device(forUID uid: String) -> AVCaptureDevice? {
    if !uid.isEmpty, let chosen = AVCaptureDevice(uniqueID: uid) { return chosen }
    guard let fallback = AVCaptureDevice.default(for: .audio) else { return discovery().first }
    guard isBluetooth(fallback) else { return fallback }
    let builtIn = discovery().first { UInt32(bitPattern: $0.transportType) == kAudioDeviceTransportTypeBuiltIn }
    return builtIn ?? fallback
  }

  func start(microphoneUID: String) throws {
    guard !isRecording else { return }
    guard let device = Self.device(forUID: microphoneUID) else { throw EngineError("Kein Mikrofon verfügbar") }
    log.info("Recording from \(device.localizedName, privacy: .public)")
    deviceName = device.localizedName
    let session = AVCaptureSession()
    let input: AVCaptureDeviceInput
    do { input = try AVCaptureDeviceInput(device: device) } catch { throw EngineError("Mikrofon „\(device.localizedName)“ nicht verfügbar") }
    let output = AVCaptureAudioDataOutput()
    output.audioSettings = [
      AVFormatIDKey: kAudioFormatLinearPCM,
      AVSampleRateKey: Double(Wav.sampleRate),
      AVNumberOfChannelsKey: 1,
      AVLinearPCMBitDepthKey: 32,
      AVLinearPCMIsFloatKey: true,
      AVLinearPCMIsNonInterleaved: false,
      AVLinearPCMIsBigEndianKey: false,
    ]
    guard session.canAddInput(input), session.canAddOutput(output) else { throw EngineError("Kein Mikrofon verfügbar") }
    session.addInput(input)
    session.addOutput(output)
    output.setSampleBufferDelegate(sink, queue: queue)
    buffer.reset()
    session.startRunning()
    self.session = session
    isRecording = true
  }

  func stop() -> [Float] {
    if let session {
      session.stopRunning()
      // Drain callbacks still queued so the last words are kept.
      queue.sync {}
    }
    session = nil
    isRecording = false
    return buffer.take()
  }
}

final class CaptureSink: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
  var onLevel: ((Float) -> Void)?
  private let buffer: SampleBuffer

  init(buffer: SampleBuffer) { self.buffer = buffer }

  func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
    guard let block = CMSampleBufferGetDataBuffer(sampleBuffer) else { return }
    let count = CMBlockBufferGetDataLength(block) / MemoryLayout<Float>.size
    guard count > 0 else { return }
    var chunk = [Float](repeating: 0, count: count)
    guard chunk.withUnsafeMutableBytes({ CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: $0.count, destination: $0.baseAddress!) }) == kCMBlockBufferNoErr else { return }
    buffer.append(chunk)
    // Decibel curve: -55 dB (room noise) maps to 0, -15 dB (loud speech) to 1.
    let db = 20 * log10(max(Wav.rms(chunk[...]), 1e-6))
    let level = min(1, max(0, (db + 55) / 40))
    let onLevel = onLevel
    Task { @MainActor in onLevel?(level) }
  }
}

final class SampleBuffer: @unchecked Sendable {
  private var samples: [Float] = []
  private let lock = NSLock()
  func append(_ s: [Float]) { lock.withLock { samples.append(contentsOf: s) } }
  func reset() { lock.withLock { samples.removeAll(keepingCapacity: true) } }
  func take() -> [Float] { lock.withLock { defer { samples = [] }; return samples } }
}
