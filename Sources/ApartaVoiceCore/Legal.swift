import Foundation

// MARK: Retention

public enum Retention {
  /// Periods offered in the settings; 0 keeps everything.
  public static let choices = [7, 30, 90, 365, 0]

  public static func title(_ days: Int) -> String {
    switch days {
    case 0: "Unbegrenzt"
    case 7: "7 Tage"
    case 365: "1 Jahr"
    default: "\(days) Tage"
    }
  }

  /// Transcripts created before the cutoff.
  public static func expired(_ transcripts: [Transcript], days: Int, now: Date = Date()) -> [Transcript] {
    guard days > 0, let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: now) else { return [] }
    return transcripts.filter { $0.createdAt < cutoff }
  }
}

extension StoreData {
  /// Drops expired transcripts and returns the audio files that belonged to them.
  public mutating func pruneHistory(now: Date = Date()) -> [String] {
    let old = Retention.expired(transcripts, days: settings.retentionDays, now: now)
    guard !old.isEmpty else { return [] }
    let ids = Set(old.map(\.id))
    transcripts.removeAll { ids.contains($0.id) }
    return old.compactMap(\.audioFile)
  }
}

// MARK: Legal notice

/// Operator details for the legal notice (§ 5 DDG). Only needed once the app is offered
/// publicly in a business-like way, for example with a paywall. Fill in before such a release;
/// until all required fields are set, the app shows no legal notice at all instead of a half one.
public struct LegalNotice: Sendable, Equatable {
  public var name: String
  /// Address where documents can be served: street, postcode, city. A PO box is not enough.
  public var address: [String]
  public var email: String
  public var phone: String?
  public var vatID: String?

  public init(name: String, address: [String], email: String, phone: String? = nil, vatID: String? = nil) {
    self.name = name; self.address = address; self.email = email; self.phone = phone; self.vatID = vatID
  }

  public static let current = LegalNotice(name: "", address: [], email: "")

  public var isComplete: Bool {
    let filled = { (s: String) in !s.trimmingCharacters(in: .whitespaces).isEmpty }
    return filled(name) && address.filter(filled).count >= 2 && email.contains("@")
  }
}

// MARK: Privacy notice

public struct LegalSection: Sendable, Identifiable {
  public var id: String { title }
  public let title: String
  public let body: String
}

public enum PrivacyNotice {
  public static let updated = "31.10.2026"

  public static let sections: [LegalSection] = [
    LegalSection(
      title: "Kurz gesagt",
      body: "Aparta Voice verarbeitet Sprache und Text ausschließlich auf diesem Mac. Es gibt kein Konto, keine Telemetrie, keine Analyse, keine Absturzberichte und keinen Server des Entwicklers. Der Entwickler erhält keine Daten von dir."),
    LegalSection(
      title: "Was auf diesem Mac gespeichert wird",
      body: "Diktat-Verlauf, Wörterbuch, Snippets, Stile, Notizen und Einstellungen liegen in „~/Library/Application Support/Aparta Voice/store.json“, nur für deinen Benutzer lesbar. Aufnahmen (WAV) werden nur gespeichert, wenn du „Aufnahmen speichern“ einschaltest. Ein API-Schlüssel für ein lokales Sprachmodell liegt im macOS-Schlüsselbund, nie in der Datei oder im Export."),
    LegalSection(
      title: "Wie lange",
      body: "Diktate und Aufnahmen werden nach der gewählten Aufbewahrungsfrist automatisch gelöscht (Standard für neue Installationen: 30 Tage). Du kannst den Verlauf jederzeit vollständig löschen, alle Daten als JSON exportieren oder den Datenordner im Finder entfernen."),
    LegalSection(
      title: "Mikrofon und Bedienungshilfen",
      body: "Das Mikrofon ist nur aktiv, solange du diktierst. Mit den Bedienungshilfen fügt Aparta Voice Text ein und liest danach das Textfeld der Ziel-App, um deine Korrekturen als Wörterbuch-Vorschläge zu lernen. Passwortfelder werden übersprungen, der gelesene Feldtext wird nicht gespeichert. Das Lernen lässt sich im Wörterbuch ausschalten."),
    LegalSection(
      title: "Internet",
      body: "Nur wenn du ein Modell lädst, verbindet sich die App mit Hugging Face (huggingface.co, Hugging Face Inc., USA), um die Datei herunterzuladen. Dabei sieht Hugging Face wie jeder Webserver deine IP-Adresse; es gilt dessen Datenschutzerklärung. Apple-Sprachpakete lädt macOS selbst. Optionale Engines und Sprachmodelle (VoiceStudio, Ollama, LM Studio) sind technisch auf localhost beschränkt, Weiterleitungen an andere Hosts werden blockiert."),
    LegalSection(
      title: "Andere Personen",
      body: "Aparta Voice ist für das Diktieren deiner eigenen Stimme gedacht. Nimm Gespräche anderer nicht ohne deren Einverständnis auf; das nichtöffentlich gesprochene Wort ist in Deutschland strafrechtlich geschützt (§ 201 StGB)."),
    LegalSection(
      title: "Deine Rechte",
      body: "Da alle Daten nur auf deinem Mac liegen, hast du selbst die volle Kontrolle: einsehen im Verlauf, berichtigen, exportieren und löschen in den Einstellungen unter Datenschutz. Der Entwickler kann auf diese Daten nicht zugreifen und sie daher weder herausgeben noch löschen."),
  ]
}

// MARK: Third-party notices

public struct ThirdPartyNotice: Sendable, Identifiable {
  public var id: String { name }
  public let name: String
  public let author: String
  public let license: String
  public let url: String
  public var note: String?
  /// Full license text shipped in Contents/Resources/licenses (copied from resources/licenses by build-app.sh).
  /// Nil for models, which are downloaded on request and not part of the app.
  public var licenseFile: String?
}

/// Where the app points to outside itself. The legal notice lives on the website, not in the app or the
/// public repository, so no private address ends up in the code. Until the domain is set the link stays hidden.
public enum AppLinks {
  /// Website root without trailing slash, e.g. "https://aparta-voice.de". Empty until the domain is decided.
  public static let website = ""
  public static let source = URL(string: "https://github.com/Oliver-Aparta/aparta-voice")!

  public static var legalNotice: URL? { page("impressum", on: website) }
  public static var privacy: URL? { page("datenschutz", on: website) }

  /// A page on the website, or nil while there is no website or it is not https.
  static func page(_ path: String, on site: String) -> URL? {
    guard let base = URL(string: site), base.scheme == "https", base.host != nil else { return nil }
    return base.appendingPathComponent(path)
  }
}

/// License of Aparta Voice itself. LICENSE and NOTICE ship in Contents/Resources/licenses (see build-app.sh).
public enum AppLicense {
  public static let name = "Apache License 2.0"
  public static let files = ["LICENSE", "NOTICE"]
  public static let url = "https://www.apache.org/licenses/LICENSE-2.0"
  public static let summary =
    "Der Quellcode von Aparta Voice steht unter der Apache License 2.0. Name und Logo „Aparta Voice“ sind davon ausgenommen; abgewandelte Fassungen brauchen einen eigenen Namen."
}

public enum ThirdPartyNotices {
  /// Everything Settings → Legal lists: bundled components first, then every model the catalog can download.
  public static var withModels: [ThirdPartyNotice] { all + ModelCatalog.notices }

  public static let all: [ThirdPartyNotice] = [
    ThirdPartyNotice(
      name: "transcribe.cpp", author: "The transcribe.cpp authors", license: "MIT", url: "https://github.com/handy-computer/transcribe.cpp",
      licenseFile: "transcribe.cpp.txt"),
    ThirdPartyNotice(
      name: "ggml", author: "The ggml authors", license: "MIT", url: "https://github.com/ggml-org/ggml",
      note: "Teil von transcribe.cpp.", licenseFile: "ggml.txt"),
    ThirdPartyNotice(
      name: "miniz", author: "Rich Geldreich, RAD Game Tools, Valve Software", license: "MIT", url: "https://github.com/richgel999/miniz",
      note: "Teil von transcribe.cpp.", licenseFile: "miniz.txt"),
    ThirdPartyNotice(
      name: "Silero VAD", author: "Silero Team", license: "MIT", url: "https://github.com/snakers4/silero-vad",
      note: "Teil von transcribe.cpp.", licenseFile: "silero-vad.txt"),
    ThirdPartyNotice(
      name: "Parakeet TDT 0.6B v3", author: "NVIDIA", license: "CC BY 4.0", url: "https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3",
      note: "Als GGUF quantisiert von handy-computer (huggingface.co/handy-computer/parakeet-tdt-0.6b-v3-gguf). Wird nur auf Wunsch geladen."),
    ThirdPartyNotice(
      name: "Parakeet Ultra", author: "Moondream (M87 Labs), basierend auf Parakeet TDT 0.6B v3 von NVIDIA", license: "CC BY 4.0",
      url: "https://huggingface.co/moondream/parakeet-ultra",
      note: "Von Moondream nachtrainiert. Als GGUF quantisiert von handy-computer (huggingface.co/handy-computer/parakeet-ultra-gguf). Wird nur auf Wunsch geladen."),
    ThirdPartyNotice(
      name: "Whisper-Modelle (ggml)", author: "OpenAI (Modelle), Georgi Gerganov (ggml-Umwandlung)", license: "MIT",
      url: "https://huggingface.co/ggerganov/whisper.cpp", note: "Ins ggml-Format umgewandelt, sonst unverändert. Wird nur auf Wunsch geladen."),
    ThirdPartyNotice(
      name: "DM Sans", author: "The DM Sans Project Authors", license: "SIL Open Font License 1.1", url: "https://github.com/googlefonts/dm-fonts",
      licenseFile: "dm-sans-ofl.txt"),
  ]
}
