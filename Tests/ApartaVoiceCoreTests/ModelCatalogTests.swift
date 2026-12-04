import Foundation
import Testing
@testable import ApartaVoiceCore

@Suite struct ModelCatalogTests {
  /// Every entry can be downloaded safely: pinned revision, sha256, a GGUF file and a unique id.
  @Test func everyModelIsPinned() {
    let all = ModelCatalog.all
    #expect(all.count >= 20)
    #expect(Set(all.map(\.id)).count == all.count)
    #expect(Set(all.map(\.file)).count == all.count)
    for m in all {
      #expect(m.revision.count == 40, "\(m.name): Revision")
      #expect(m.sha256.count == 64 && m.sha256.allSatisfy(\.isHexDigit), "\(m.name): sha256")
      #expect(m.file.hasSuffix(".gguf") && m.repo.hasPrefix("handy-computer/"), "\(m.name): Datei")
      #expect(m.bytes > 10_000_000 && !m.languages.isEmpty && !m.summary.isEmpty, "\(m.name): Angaben")
      #expect(m.downloadURL.host == "huggingface.co" && m.downloadURL.scheme == "https")
      #expect(m.downloadURL.path.contains("/resolve/\(m.revision)/"))
    }
  }

  /// Only licenses that allow passing the files on, also commercially; no NC, SA or "other".
  @Test func onlyOpenLicenses() {
    let allowed: Set = ["MIT", "Apache 2.0", "CC BY 4.0"]
    #expect(ModelCatalog.all.allSatisfy { allowed.contains($0.license) })
    #expect(ModelCatalog.all.allSatisfy { $0.upstreamURL.hasPrefix("https://huggingface.co/") && !$0.author.isEmpty })
  }

  /// The existing Parakeet download stays the same file, so nobody downloads it twice.
  @Test func ultraMatchesTheEngine() throws {
    let ultra = try #require(ModelCatalog.named("parakeet-ultra"))
    #expect(ultra.file == ParakeetEngine.ultra.file && ultra.sha256 == ParakeetEngine.ultra.sha256)
    #expect(ultra.repo == ParakeetEngine.ultra.repo && ultra.tier == .recommended)
    #expect(ModelCatalog.file(ParakeetEngine.ultra.file) == ultra)
    #expect(ModelCatalog.all.prefix(8).allSatisfy { $0.tier == .recommended })
  }

  @Test func sizesReadLikeFinder() {
    #expect(ModelCatalog.sizeText(740_363_168) == "740 MB")
    #expect(ModelCatalog.sizeText(2_185_030_624) == "2,2 GB")
    #expect(ModelCatalog.sizeText(999_600_000) == "1,0 GB")
    #expect(ModelCatalog.named("moonshine-base")?.sizeText == "77 MB")
  }

  @Test func memoryRuleOfThumb() throws {
    #expect(try #require(ModelCatalog.named("parakeet-ultra")).minMemoryGB == 8)
    #expect(try #require(ModelCatalog.named("voxtral-mini-3b")).minMemoryGB == 16)
    #expect(ModelCatalog.all.allSatisfy { ModelCatalog.memorySizes.contains($0.minMemoryGB) })
  }

  @Test func languages() throws {
    let whisper = try #require(ModelCatalog.named("whisper-large-v3-turbo"))
    #expect(whisper.multilingual && whisper.supports("sw") && whisper.languageText == "99 Sprachen")
    let canary = try #require(ModelCatalog.named("canary-180m-flash"))
    #expect(canary.supportsAll(["de", "en"]) && !canary.supportsAll(["de", "pl"]) && !canary.supportsAll([]))
    #expect(canary.languageText == "4 Sprachen")
    #expect(try #require(ModelCatalog.named("gigaam-v3")).languageText == "Russisch")
    #expect(try #require(ModelCatalog.named("breeze-asr-25")).languageText.contains("Englisch"))
  }

  @Test func filterBySearchAndLanguage() {
    #expect(ModelCatalog.filter(query: "whisper").count == 5)
    #expect(ModelCatalog.filter(query: "  NVIDIA ").allSatisfy { $0.author.contains("NVIDIA") })
    let german = ModelCatalog.filter(languages: ["de"], everything: false)
    #expect(german.allSatisfy { $0.supports("de") } && !german.contains { $0.id == "gigaam-v3" })
    #expect(ModelCatalog.filter(languages: ["de"]).count == ModelCatalog.all.count)
    #expect(ModelCatalog.filter(query: "gibt es nicht").isEmpty)
  }

  @Test func recommendationFollowsLanguagesAndMemory() {
    #expect(ModelCatalog.recommended(for: ["de"], memoryGB: 16)?.id == "parakeet-ultra")
    #expect(ModelCatalog.recommended(for: ["de", "en"], memoryGB: 8)?.id == "parakeet-ultra")
    #expect(ModelCatalog.recommended(for: ["de", "ja"], memoryGB: 16)?.id == "qwen3-asr-0.6b")
    #expect(ModelCatalog.recommended(for: ["de", "sw"], memoryGB: 16)?.id == "whisper-large-v3-turbo")
    #expect(ModelCatalog.recommended(for: ["xx"], memoryGB: 64) == nil)
    #expect(ModelCatalog.recommended(for: ["de"], memoryGB: 4)?.id == "parakeet-ultra")
  }

  @Test(arguments: [
    "https://huggingface.co/handy-computer/canary-1b-v2-gguf/resolve/692af661b140183b60e44f55ad03c59e1e77d078/canary-1b-v2-Q4_K_M.gguf",
    "https://huggingface.co/someone/model/blob/main/sub/model.GGUF",
  ])
  func acceptsHuggingFaceLinks(_ text: String) throws {
    let link = try #require(ModelCatalog.parseLink(" \(text)\n"))
    #expect(link.downloadURL.host == "huggingface.co")
    #expect(link.downloadURL.path.contains("/resolve/\(link.revision)/"))
  }

  @Test func parsedLinkParts() throws {
    let link = try #require(ModelCatalog.parseLink("https://huggingface.co/a/b/blob/main/sub/m.gguf"))
    #expect(link == ModelCatalog.Link(repo: "a/b", revision: "main", file: "sub/m.gguf"))
  }

  @Test(arguments: [
    "http://huggingface.co/a/b/resolve/main/m.gguf",
    "https://huggingface.co.evil.com/a/b/resolve/main/m.gguf",
    "https://evil.com/a/b/resolve/main/m.gguf",
    "https://user@huggingface.co/a/b/resolve/main/m.gguf",
    "https://huggingface.co:8443/a/b/resolve/main/m.gguf",
    "https://huggingface.co/a/b/resolve/main/m.bin",
    "https://huggingface.co/a/b/tree/main/m.gguf",
    "https://huggingface.co/a/b/resolve/main/../m.gguf",
    "https://huggingface.co/a/b",
    "kein Link",
  ])
  func rejectsOtherLinks(_ text: String) {
    #expect(ModelCatalog.parseLink(text) == nil)
  }

  @Test func noticesNameEveryDownloadableModel() {
    let notices = ModelCatalog.notices
    #expect(notices.count == ModelCatalog.all.count - 2)
    #expect(notices.allSatisfy { $0.url.hasPrefix("https://huggingface.co/") && $0.note?.contains("handy-computer") == true })
    #expect(ThirdPartyNotices.withModels.count == ThirdPartyNotices.all.count + notices.count)
    let names = ThirdPartyNotices.withModels.map(\.name)
    #expect(Set(names).count == names.count)
  }

  @Test func runOptionsOnlyHintWhatTheModelKnows() {
    let t = LocalModelTraits(languages: ["de", "en"], vocabulary: true)
    #expect(t.options(languages: ["de"], vocabulary: ["APA"]).language == "de")
    #expect(t.options(languages: ["de", "en"], vocabulary: []).language == nil)
    #expect(t.options(languages: ["pl"], vocabulary: []).language == nil)
    #expect(t.options(languages: ["de"], vocabulary: ["APA"]).vocabulary == ["APA"])
    #expect(t.options(languages: ["de"], vocabulary: Array(repeating: "x", count: 150)).vocabulary.count == 100)
    let plain = LocalModelTraits(languages: [], vocabulary: false)
    #expect(plain.options(languages: ["de"], vocabulary: ["APA"]).language == nil)
    #expect(plain.options(languages: ["de"], vocabulary: ["APA"]).vocabulary.isEmpty)
  }
}
