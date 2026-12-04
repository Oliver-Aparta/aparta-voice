# Aparta Voice

**System-wide dictation for macOS. Fully local.**
Hold a key, speak, release: clean text appears at the cursor of the active app.

> **Status:** early setup. The repository structure is in place; code, docs and legal texts follow.

## Features

<!-- TODO: short list of what the app does -->

## Requirements

<!-- TODO: macOS version, Xcode version, Apple Silicon -->

## Installation

<!-- TODO: release download and build from source -->

## Usage

<!-- TODO: key bindings table -->

## Project structure

```text
aparta-voice/
├── Sources/
│   ├── ApartaVoice/            macOS app (SwiftUI): UI, hotkey, recording, text insertion
│   └── ApartaVoiceCore/        core without UI: pipeline, engines, storage
├── Tests/
│   └── ApartaVoiceCoreTests/   tests for the core
├── Vendor/                     third-party code, vendored unchanged
├── resources/                  icons, fonts, license texts for the app bundle
├── scripts/                    build, test and release scripts
├── docs/                       architecture, development, legal, security, research
└── .github/                    workflows, issue and PR templates
```

## Documentation

| Topic | File |
|---|---|
| Architecture | [docs/architecture.md](docs/architecture.md) |
| Development | [docs/development.md](docs/development.md) |

## Roadmap

- macOS app (first target)
- Windows support (later)

## Contributing

<!-- TODO: link CONTRIBUTING.md -->

## License

<!-- TODO: license and NOTICE -->
