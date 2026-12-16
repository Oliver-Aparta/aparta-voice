// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "ApartaVoice",
  platforms: [.macOS("26.0")],
  targets: [
    // transcribe.cpp (MIT, the engine Handy uses): prebuilt native library plus its Swift wrapper,
    // vendored unchanged from bindings/swift at v0.4.1 (see Vendor/TranscribeCpp/LICENSE).
    .binaryTarget(
      name: "CTranscribe",
      url: "https://github.com/handy-computer/transcribe.cpp/releases/download/v0.4.1/TranscribeCpp.xcframework.zip",
      checksum: "fb5646e564036a6c49659e3efcf72eb567af20da31b8569045c9a08181d35126"),
    .target(
      name: "TranscribeCpp", dependencies: ["CTranscribe"], path: "Vendor/TranscribeCpp", exclude: ["LICENSE"],
      linkerSettings: [
        .linkedLibrary("c++"), .linkedLibrary("z"), .linkedFramework("Accelerate"),
        .linkedFramework("Metal"), .linkedFramework("MetalKit"),
      ]),
    .target(name: "ApartaVoiceCore", dependencies: ["TranscribeCpp"]),
    .executableTarget(name: "ApartaVoice", dependencies: ["ApartaVoiceCore"]),
    .testTarget(name: "ApartaVoiceCoreTests", dependencies: ["ApartaVoiceCore"]),
    .testTarget(name: "ApartaVoiceTests", dependencies: ["ApartaVoice", "ApartaVoiceCore"]),
  ],
  swiftLanguageModes: [.v5]
)
