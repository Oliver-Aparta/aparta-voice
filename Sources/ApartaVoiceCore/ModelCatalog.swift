import Foundation

// Speech models the local engine (transcribe.cpp) can run. Downloads are opt-in, pinned to a revision
// and checked with sha256. Licenses were read from the Hugging Face metadata of the original model
// and of the GGUF conversion on 21.11.2026; only licenses that allow redistribution are listed.
public struct CatalogModel: Sendable, Identifiable, Equatable, Hashable {
  public enum Tier: String, Sendable { case recommended, more }

  public let id: String
  public let name: String
  /// One line for the list: what the model is good at.
  public let summary: String
  public let author: String
  /// Original model on Hugging Face, e.g. "nvidia/canary-1b-v2".
  public let upstream: String
  public let license: String
  /// GGUF conversion by handy-computer, pinned to a revision.
  public let repo: String
  public let revision: String
  public let file: String
  public let sha256: String
  public let bytes: Int64
  /// ISO 639-1 codes; `["*"]` stands for the roughly 99 languages of Whisper.
  public let languages: [String]
  public let tier: Tier

  public var downloadURL: URL { URL(string: "https://huggingface.co/\(repo)/resolve/\(revision)/\(file)")! }
  public var upstreamURL: String { "https://huggingface.co/\(upstream)" }
  public var multilingual: Bool { languages == ["*"] }

  public func supports(_ language: String) -> Bool {
    multilingual ? CatalogModel.whisperLanguages.contains(language) : languages.contains(language)
  }

  /// The languages Whisper knows (its tokenizer list), plus ISO aliases the app may use (jv, fil, nb).
  /// `["*"]` means these, not any code at all.
  public static let whisperLanguages: Set<String> = [
    "en", "zh", "de", "es", "ru", "ko", "fr", "ja", "pt", "tr", "pl", "ca", "nl", "ar", "sv", "it", "id", "hi", "fi", "vi",
    "he", "uk", "el", "ms", "cs", "ro", "da", "hu", "ta", "no", "th", "ur", "hr", "bg", "lt", "la", "mi", "ml", "cy", "sk",
    "te", "fa", "lv", "bn", "sr", "az", "sl", "kn", "et", "mk", "br", "eu", "is", "hy", "ne", "mn", "bs", "kk", "sq", "sw",
    "gl", "mr", "pa", "si", "km", "sn", "yo", "so", "af", "oc", "ka", "be", "tg", "sd", "gu", "am", "yi", "lo", "uz", "fo",
    "ht", "ps", "tk", "nn", "mt", "sa", "lb", "my", "bo", "tl", "mg", "as", "tt", "haw", "ln", "ha", "ba", "jw", "su", "yue",
    "jv", "fil", "nb",
  ]
  public func supportsAll(_ ids: [String]) -> Bool { !ids.isEmpty && ids.allSatisfy(supports) }

  /// "740 MB" or "2,2 GB", as people read file sizes.
  public var sizeText: String { ModelCatalog.sizeText(bytes) }

  /// Memory a Mac should have to run the model next to other apps: the weights plus work space,
  /// rounded up to the next usual Mac size. A rule of thumb, not measured per model.
  public var minMemoryGB: Int {
    let needed = Double(bytes) * 1.6 / 1e9 + 4
    return ModelCatalog.memorySizes.first { Double($0) >= needed } ?? ModelCatalog.memorySizes.last!
  }

  public var languageText: String {
    if multilingual { return "99 Sprachen" }
    if languages.count > 3 { return "\(languages.count) Sprachen" }
    let names = languages.map { Languages.named($0)?.name ?? Locale(identifier: "de").localizedString(forLanguageCode: $0) ?? $0 }
    return names.joined(separator: ", ")
  }
}

public enum ModelCatalog {
  static let memorySizes = [8, 16, 24, 32, 48, 64]

  static let eu25 = ["bg", "hr", "cs", "da", "nl", "en", "et", "fi", "fr", "de", "el", "hu", "it", "lv", "lt", "mt", "pl", "pt", "ro", "ru", "sk", "sl", "es", "sv", "uk"]
  static let qwen = [
    "zh", "en", "yue", "ar", "de", "fr", "es", "pt", "id", "it", "ko", "ru", "th", "vi", "ja", "tr", "hi", "ms", "nl", "sv", "da", "fi", "pl", "cs", "fil",
    "fa", "el", "ro", "hu", "mk",
  ]

  private static func m(
    _ id: String, _ name: String, _ summary: String, author: String, upstream: String, license: String,
    repo: String, revision: String, file: String, sha256: String, bytes: Int64, languages: [String], tier: CatalogModel.Tier = .more
  ) -> CatalogModel {
    CatalogModel(
      id: id, name: name, summary: summary, author: author, upstream: upstream, license: license,
      repo: "handy-computer/" + repo, revision: revision, file: file, sha256: sha256, bytes: bytes, languages: languages, tier: tier)
  }

  /// Recommended models first, then the rest; inside each group by usefulness for German.
  public static let all: [CatalogModel] = [
    m(
      "parakeet-ultra", "Parakeet Ultra", "Genau bei Fachbegriffen, bleibt bei Deutsch. Unsere Empfehlung.",
      author: "Moondream (M87 Labs), basierend auf NVIDIA Parakeet TDT 0.6B v3", upstream: "moondream/parakeet-ultra", license: "CC BY 4.0",
      repo: "parakeet-ultra-gguf", revision: ParakeetEngine.ultra.revision, file: ParakeetEngine.ultra.file,
      sha256: ParakeetEngine.ultra.sha256, bytes: 740_363_168, languages: eu25, tier: .recommended),
    m(
      "parakeet-tdt-0.6b-v3", "Parakeet TDT 0.6B v3", "Schnell und solide in 25 europäischen Sprachen.",
      author: "NVIDIA", upstream: "nvidia/parakeet-tdt-0.6b-v3", license: "CC BY 4.0",
      repo: "parakeet-tdt-0.6b-v3-gguf", revision: "d8d8c32cb2017c57e5307767343e97870f8a7f53", file: "parakeet-tdt-0.6b-v3-Q8_0.gguf",
      sha256: "5859f77944efcd8eafa23a6350731960b2b55b2203df51f319665c807d802cc7", bytes: 739_508_576, languages: eu25, tier: .recommended),
    m(
      "canary-180m-flash", "Canary 180M Flash", "Sehr klein und schnell, gut für ältere Macs.",
      author: "NVIDIA", upstream: "nvidia/canary-180m-flash", license: "CC BY 4.0",
      repo: "canary-180m-flash-gguf", revision: "8b01fc77ac169a0a05c5c0332bbfe54acf65c26f", file: "canary-180m-flash-Q8_0.gguf",
      sha256: "f942ab746040b531a29ab78ca3afc8dc9564efd8e4c942b5541e53644be9c408", bytes: 218_447_648, languages: ["en", "de", "es", "fr"],
      tier: .recommended),
    m(
      "canary-1b-v2", "Canary 1B v2", "Genauer als die kleinen Modelle, 25 europäische Sprachen.",
      author: "NVIDIA", upstream: "nvidia/canary-1b-v2", license: "CC BY 4.0",
      repo: "canary-1b-v2-gguf", revision: "692af661b140183b60e44f55ad03c59e1e77d078", file: "canary-1b-v2-Q8_0.gguf",
      sha256: "224f83d1bc487b3303b495a7d6874912fdece93de19d1a04b550829c30a5d289", bytes: 1_144_290_016, languages: eu25, tier: .recommended),
    m(
      "qwen3-asr-0.6b", "Qwen3-ASR 0.6B", "30 Sprachen, stark bei Asiatisch und Arabisch.",
      author: "Qwen Team, Alibaba Cloud", upstream: "Qwen/Qwen3-ASR-0.6B", license: "Apache 2.0",
      repo: "Qwen3-ASR-0.6B-gguf", revision: "7e7c69a577fa2725dfedbe34b5e999336e30a19b", file: "Qwen3-ASR-0.6B-Q8_0.gguf",
      sha256: "f081b2d5e23bd669d92cc331d722a8a0681943b8e6f34b48996fd5c319b5acd8", bytes: 850_423_456, languages: qwen, tier: .recommended),
    m(
      "qwen3-asr-1.7b", "Qwen3-ASR 1.7B", "Sehr genau in 30 Sprachen, braucht mehr Speicher.",
      author: "Qwen Team, Alibaba Cloud", upstream: "Qwen/Qwen3-ASR-1.7B", license: "Apache 2.0",
      repo: "Qwen3-ASR-1.7B-gguf", revision: "0e0a596e3959c3f3f2ab7d443a5b6f0f4a4bba6f", file: "Qwen3-ASR-1.7B-Q8_0.gguf",
      sha256: "9a0d81792dfea2d5f278b8a63deb3ea6e02139ce42c2301f32ea19c4f77526b7", bytes: 2_185_030_624, languages: qwen, tier: .recommended),
    m(
      "cohere-transcribe-03-2026", "Cohere Transcribe", "Sehr genau in 14 Sprachen, groß.",
      author: "Cohere Labs", upstream: "CohereLabs/cohere-transcribe-03-2026", license: "Apache 2.0",
      repo: "cohere-transcribe-03-2026-gguf", revision: "7353b6040bdc1be9e5a3823d99d5fe12afe88264", file: "cohere-transcribe-03-2026-Q8_0.gguf",
      sha256: "931916663432fd895423a4291a8400221802b288967ca2d435fc5e3141c9e71e", bytes: 2_410_655_232,
      languages: ["en", "fr", "de", "es", "it", "pt", "nl", "pl", "el", "ar", "ja", "zh", "vi", "ko"], tier: .recommended),
    m(
      "whisper-large-v3-turbo", "Whisper Large v3 Turbo", "Für fast jede Sprache der Welt, gute Allzweckwahl.",
      author: "OpenAI", upstream: "openai/whisper-large-v3-turbo", license: "MIT",
      repo: "whisper-large-v3-turbo-gguf", revision: "18ada752005f5fddef499256f9a458d0b37a203a", file: "whisper-large-v3-turbo-Q8_0.gguf",
      sha256: "257aa7ec9121c22c167d5e2c49e3e76b4ba0e6e27ebc13074eba0a80f8190220", bytes: 886_381_728, languages: ["*"], tier: .recommended),

    m(
      "parakeet-primeline", "Parakeet Primeline", "Parakeet, auf Deutsch nachtrainiert.",
      author: "primeline, basierend auf NVIDIA Parakeet TDT 0.6B v3", upstream: "primeline/parakeet-primeline", license: "CC BY 4.0",
      repo: "parakeet-primeline-gguf", revision: "cf04224dee82c8ad7184e99562680f2926c82bf7", file: "parakeet-primeline-Q8_0.gguf",
      sha256: "dbd1ec2985aea64d16550a0068ea9153c0bc01955bf2a5c18b74ca213546d3cd", bytes: 739_508_640, languages: eu25),
    m(
      "canary-1b-flash", "Canary 1B Flash", "Schnelle Canary-Fassung für Deutsch, Englisch, Spanisch, Französisch.",
      author: "NVIDIA", upstream: "nvidia/canary-1b-flash", license: "CC BY 4.0",
      repo: "canary-1b-flash-gguf", revision: "c1a2a0729e7fe5c0ac99b5919fe274930b1b0793", file: "canary-1b-flash-Q8_0.gguf",
      sha256: "b23202a996d716c8d90c2c0da708ef72c9d340eda0e90c9e4a4436064de980ea", bytes: 1_048_131_424, languages: ["en", "de", "es", "fr"]),
    m(
      "granite-speech-4.1-2b", "Granite Speech 4.1 2B", "Genau in 6 Sprachen, mittelgroß.",
      author: "IBM", upstream: "ibm-granite/granite-speech-4.1-2b", license: "Apache 2.0",
      repo: "granite-speech-4.1-2b-gguf", revision: "6c6a92dfc36d2b9eda767ef2fb2320237672c4b6", file: "granite-speech-4.1-2b-Q8_0.gguf",
      sha256: "f6054d4ceb6c4e1984a8d72de8f947d360731a4672311f6ce7b9110cce691369", bytes: 2_559_878_944,
      languages: ["en", "fr", "de", "es", "pt", "ja"]),
    m(
      "voxtral-mini-3b", "Voxtral Mini 3B", "Großes Sprachmodell für Audio, 8 Sprachen. Braucht viel Speicher.",
      author: "Mistral AI", upstream: "mistralai/Voxtral-Mini-3B-2507", license: "Apache 2.0",
      repo: "Voxtral-Mini-3B-2507-gguf", revision: "3d4e8e74a2ada47b400b2957575b2a9c058efe80", file: "Voxtral-Mini-3B-2507-Q4_K_M.gguf",
      sha256: "3a6717aa8f8989108d260cbd237584289eec43cc987e10133c33643515936205", bytes: 2_984_721_056,
      languages: ["en", "fr", "de", "es", "it", "pt", "nl", "hi"]),
    m(
      "voxtral-mini-4b-realtime", "Voxtral Mini 4B Realtime", "13 Sprachen, für Live-Text gebaut. Braucht viel Speicher.",
      author: "Mistral AI", upstream: "mistralai/Voxtral-Mini-4B-Realtime-2602", license: "Apache 2.0",
      repo: "Voxtral-Mini-4B-Realtime-2602-gguf", revision: "7fd3d424fc558edca2c53808578b0541ef52a81a", file: "Voxtral-Mini-4B-Realtime-2602-Q4_K_M.gguf",
      sha256: "39dc1f65539373a406edea7490505822d77c12edff521744678717eef4da4723", bytes: 2_830_493_984,
      languages: ["en", "fr", "es", "de", "ru", "zh", "ja", "it", "pt", "nl", "ar", "hi", "ko"]),
    m(
      "whisper-large-v3", "Whisper Large v3", "Das große Whisper, langsamer als Turbo.",
      author: "OpenAI", upstream: "openai/whisper-large-v3", license: "Apache 2.0",
      repo: "whisper-large-v3-gguf", revision: "274ad1d1cf680b7ee53cc70f78461394cd3a344b", file: "whisper-large-v3-Q8_0.gguf",
      sha256: "2fa1a5f179f8a511a53e2108db270aa4af3ce08cd976af4180e2854666bb4ba3", bytes: 1_668_741_440, languages: ["*"]),
    m(
      "whisper-medium", "Whisper Medium", "Mittelweg aus Größe und Genauigkeit.",
      author: "OpenAI", upstream: "openai/whisper-medium", license: "Apache 2.0",
      repo: "whisper-medium-gguf", revision: "60cfb00405a9a5bb85ee347ef93b68df7a311dc5", file: "whisper-medium-Q8_0.gguf",
      sha256: "09e6a65e7de377aa5b10bae24608bc6f8ca2ed04b3993ef10d4a02bcd9a82adf", bytes: 831_538_144, languages: ["*"]),
    m(
      "whisper-small", "Whisper Small", "Klein, für einfache Diktate.",
      author: "OpenAI", upstream: "openai/whisper-small", license: "Apache 2.0",
      repo: "whisper-small-gguf", revision: "4afdc7942ecf1997f359deae48a63506b062eac4", file: "whisper-small-Q8_0.gguf",
      sha256: "9b9c8811bbcc82a7766f0fb0925614bdacb0923b2cc630daeac17108b655b860", bytes: 269_751_136, languages: ["*"]),
    m(
      "whisper-base", "Whisper Base", "Winzig und schnell, aber ungenau.",
      author: "OpenAI", upstream: "openai/whisper-base", license: "Apache 2.0",
      repo: "whisper-base-gguf", revision: "42fcd2077de47c36d779309e0e91b76ec620f56d", file: "whisper-base-Q8_0.gguf",
      sha256: "81c069428bc8a24551a8169cf31cf09bcfd9d4cf50389ae281323c9aa9648c81", bytes: 84_962_880, languages: ["*"]),
    m(
      "canary-qwen-2.5b", "Canary-Qwen 2.5B", "Sehr genau, nur Englisch.",
      author: "NVIDIA", upstream: "nvidia/canary-qwen-2.5b", license: "CC BY 4.0",
      repo: "canary-qwen-2.5b-gguf", revision: "a4480da236b7d99d7a12186868de021ef4ff5ced", file: "canary-qwen-2.5b-Q8_0.gguf",
      sha256: "d89aad1285d5bd5aa441c464d3a4cf37bd5474f70705408e71558d8627415b34", bytes: 2_797_548_928, languages: ["en"]),
    m(
      "granite-speech-5.0-470m-turboctc", "Granite Speech 5.0 TurboCTC", "Schnell und klein, nur Englisch.",
      author: "IBM", upstream: "ibm-granite/granite-speech-5.0-470m-turboctc", license: "Apache 2.0",
      repo: "granite-speech-5.0-470m-turboctc-gguf", revision: "0cf5be9f4bcd479989e6a24d142094d34d552daa",
      file: "granite-speech-5.0-470m-turboctc-Q8_0.gguf",
      sha256: "0408fe0b33be19af5be423d8ba6b43768608b6f065e1ac97b78c84b55c140738", bytes: 505_606_496, languages: ["en"]),
    m(
      "parakeet-tdt-ctc-110m", "Parakeet 110M", "Das kleinste Parakeet, nur Englisch.",
      author: "NVIDIA", upstream: "nvidia/parakeet-tdt_ctc-110m", license: "CC BY 4.0",
      repo: "parakeet-tdt_ctc-110m-gguf", revision: "1c3f0d5378fdd358905cc410a93ed9e64f52d170", file: "parakeet-tdt_ctc-110m-Q8_0.gguf",
      sha256: "7dd44c74a331d788a4e5f8b16913b3feb29ced22cf5613aad0e0f6cd30516296", bytes: 135_373_280, languages: ["en"]),
    m(
      "moonshine-base", "Moonshine Base", "Winzig, für schwache Macs, nur Englisch.",
      author: "Useful Sensors", upstream: "UsefulSensors/moonshine-base", license: "MIT",
      repo: "moonshine-base-gguf", revision: "124f8cf8d3c1c56ad0f6ebc44aaafc0622e62d97", file: "moonshine-base-Q8_0.gguf",
      sha256: "7f0027dfd857d310b63a85ef57cadf183da712cc374f85a648f8bc18aaa2efc8", bytes: 77_476_480, languages: ["en"]),
    m(
      "gigaam-v3", "GigaAM v3", "Spezialist für Russisch.",
      author: "SberDevices (ai-sage)", upstream: "ai-sage/GigaAM-v3", license: "MIT",
      repo: "gigaam-v3-e2e-rnnt-gguf", revision: "3efd5b39882ceadca5570a8fb9fa1a2c801d6d6d", file: "gigaam-v3-e2e-rnnt-Q8_0.gguf",
      sha256: "78d63b47723b7f8d78c6113a6ef983b5a86e2a86f6c273e1f5cb6967b1c4467a", bytes: 273_724_832, languages: ["ru"]),
    m(
      "breeze-asr-25", "Breeze ASR 25", "Spezialist für Mandarin (Taiwan) gemischt mit Englisch.",
      author: "MediaTek Research", upstream: "MediaTek-Research/Breeze-ASR-25", license: "Apache 2.0",
      repo: "Breeze-ASR-25-gguf", revision: "c827f209c3fcb4956f49f9935ae04a0d88b7fae9", file: "Breeze-ASR-25-Q8_0.gguf",
      sha256: "1650c163cd1623d13b585368ffd87d7e669c5ff23014511e0fa91bb4ce994756", bytes: 1_667_964_224, languages: ["zh", "en"]),
  ]

  public static func named(_ id: String) -> CatalogModel? { all.first { $0.id == id } }
  public static func file(_ name: String) -> CatalogModel? { all.first { $0.file == name } }

  /// The list as the models page shows it: matching the search, for the chosen languages unless `everything`.
  public static func filter(_ models: [CatalogModel] = all, query: String = "", languages: [String] = [], everything: Bool = true) -> [CatalogModel] {
    let q = query.trimmingCharacters(in: .whitespaces).lowercased()
    return models.filter { m in
      let text = q.isEmpty || m.name.lowercased().contains(q) || m.summary.lowercased().contains(q) || m.author.lowercased().contains(q)
      return text && (everything || languages.isEmpty || m.supportsAll(languages))
    }
  }

  /// One model to suggest for the chosen languages on a Mac with this much memory, or nil when
  /// Apple's built-in engine is the better choice (no local model covers all of them).
  public static func recommended(for languages: [String], memoryGB: Int) -> CatalogModel? {
    let order = ["parakeet-ultra", "qwen3-asr-0.6b", "whisper-large-v3-turbo", "canary-180m-flash"]
    return order.compactMap(named).first { $0.supportsAll(languages) && $0.minMemoryGB <= max(memoryGB, 8) }
  }

  public static func sizeText(_ bytes: Int64) -> String {
    let mb = Double(bytes) / 1_000_000
    if mb.rounded() < 1000 { return "\(Int(mb.rounded())) MB" }
    let gb = (mb / 100).rounded() / 10
    return String(format: "%.1f GB", gb).replacingOccurrences(of: ".", with: ",")
  }

  // MARK: Own models

  /// A model file linked from Hugging Face by the user: https://huggingface.co/<owner>/<repo>/(resolve|blob)/<revision>/<file>.gguf.
  /// Only huggingface.co is accepted, so a pasted link can never send the download elsewhere.
  public struct Link: Sendable, Equatable {
    public let repo: String
    public let revision: String
    public let file: String
    public var downloadURL: URL { URL(string: "https://huggingface.co/\(repo)/resolve/\(revision)/\(file)")! }
  }

  public static func parseLink(_ text: String) -> Link? {
    guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)), url.scheme == "https",
      url.host?.lowercased() == "huggingface.co", url.user == nil, url.port == nil
    else { return nil }
    let parts = url.path.split(separator: "/").map(String.init)
    guard parts.count >= 5, ["resolve", "blob"].contains(parts[2]) else { return nil }
    let file = parts[4...].joined(separator: "/")
    let safe = { (s: String) in !s.isEmpty && s != ".." && s != "." && !s.contains("\\") }
    guard parts[0...3].allSatisfy(safe), parts[4...].allSatisfy(safe), file.lowercased().hasSuffix(".gguf") else { return nil }
    return Link(repo: "\(parts[0])/\(parts[1])", revision: parts[3], file: file)
  }

  /// Notices for the models page and Settings → Legal: who made the model and under which license.
  public static var notices: [ThirdPartyNotice] {
    all.filter { $0.id != "parakeet-ultra" && $0.id != "parakeet-tdt-0.6b-v3" }.map {
      ThirdPartyNotice(
        name: $0.name, author: $0.author, license: $0.license, url: $0.upstreamURL,
        note: "Als GGUF umgewandelt von handy-computer (huggingface.co/\($0.repo)). Wird nur auf Wunsch geladen.")
    }
  }
}
