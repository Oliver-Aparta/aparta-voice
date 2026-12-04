import Foundation
import Testing
@testable import ApartaVoiceCore

@Suite struct RetentionTests {
  static let now = Date(timeIntervalSince1970: 1_800_000_000)
  static func transcript(daysAgo: Double, audio: String? = nil) -> Transcript {
    var t = Transcript()
    t.createdAt = now.addingTimeInterval(-daysAgo * 86_400)
    t.audioFile = audio
    return t
  }

  @Test func newInstallsAreDataMinimal() {
    let s = Settings()
    #expect(!s.saveAudio)
    #expect(s.retentionDays == 30)
  }

  /// Stores written before the setting existed keep their history instead of losing it on update.
  @Test func oldStoresKeepEverything() throws {
    let s = try JSONDecoder().decode(Settings.self, from: Data(#"{"saveAudio": true}"#.utf8))
    #expect(s.retentionDays == 0)
    #expect(s.saveAudio)
    let roundTrip = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(Settings()))
    #expect(roundTrip.retentionDays == 30)
  }

  @Test func expiresOnlyOlderThanThePeriod() {
    let list = [Self.transcript(daysAgo: 1), Self.transcript(daysAgo: 29.9), Self.transcript(daysAgo: 31)]
    #expect(Retention.expired(list, days: 30, now: Self.now).map(\.id) == [list[2].id])
    #expect(Retention.expired(list, days: 0, now: Self.now).isEmpty)
  }

  @Test func pruneRemovesTranscriptsAndReturnsTheirAudio() {
    var data = StoreData()
    data.settings.retentionDays = 7
    data.transcripts = [Self.transcript(daysAgo: 2, audio: "new.wav"), Self.transcript(daysAgo: 8, audio: "old.wav"), Self.transcript(daysAgo: 9)]
    #expect(data.pruneHistory(now: Self.now) == ["old.wav"])
    #expect(data.transcripts.map(\.audioFile) == ["new.wav"])
    #expect(data.pruneHistory(now: Self.now).isEmpty)
  }

  @Test func everyChoiceHasADistinctTitle() {
    let titles = Retention.choices.map(Retention.title)
    #expect(Set(titles).count == titles.count)
    #expect(Retention.title(0) == "Unbegrenzt")
    #expect(Retention.title(30) == "30 Tage")
  }
}

@Suite struct LegalTextTests {
  @Test func legalNoticeNeedsNameAddressAndEmail() {
    #expect(!LegalNotice.current.isComplete || LegalNotice.current.email.contains("@"))
    #expect(!LegalNotice(name: "A", address: ["Straße 1"], email: "a@b.de").isComplete)
    #expect(!LegalNotice(name: " ", address: ["Straße 1", "12345 Ort"], email: "a@b.de").isComplete)
    #expect(!LegalNotice(name: "A", address: ["Straße 1", "12345 Ort"], email: "keine").isComplete)
    #expect(LegalNotice(name: "A", address: ["Straße 1", "12345 Ort"], email: "a@b.de", phone: "1").isComplete)
  }

  @Test func privacyNoticeIsComplete() {
    let titles = PrivacyNotice.sections.map(\.id)
    #expect(Set(titles).count == titles.count)
    #expect(PrivacyNotice.sections.allSatisfy { !$0.body.isEmpty })
    #expect(PrivacyNotice.sections.contains { $0.body.contains("huggingface.co") })
  }

  @Test func thirdPartyNoticesLinkToHTTPSSources() {
    #expect(ThirdPartyNotices.all.allSatisfy { URL(string: $0.url)?.scheme == "https" && !$0.license.isEmpty })
    #expect(ThirdPartyNotices.all.contains { $0.license == "CC BY 4.0" && $0.author == "NVIDIA" })
  }

  /// The app's own license ships next to the third-party texts.
  @Test func appLicenseShipsWithRepository() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../..").standardizedFileURL
    let license = try String(contentsOf: root.appendingPathComponent("LICENSE"), encoding: .utf8)
    #expect(license.contains("Apache License") && license.contains("Version 2.0"))
    let notice = try String(contentsOf: root.appendingPathComponent("NOTICE"), encoding: .utf8)
    #expect(notice.contains("Aparta Voice"))
    #expect(AppLicense.files == ["LICENSE", "NOTICE"])
    #expect(URL(string: AppLicense.url)?.scheme == "https")
  }

  /// Bundled components (everything that is not a downloaded model) ship their full license text.
  @Test func bundledComponentsHaveLicenseText() throws {
    let licenses = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../resources/licenses").standardizedFileURL
    let bundled = ThirdPartyNotices.all.filter { !$0.license.hasPrefix("CC") && !$0.name.hasPrefix("Whisper") }
    #expect(bundled.count == 5)
    for n in bundled {
      let file = try #require(n.licenseFile, "\(n.name) ohne Lizenztext")
      let text = try String(contentsOf: licenses.appendingPathComponent(file), encoding: .utf8)
      #expect(text.count > 500)
    }
  }

  /// The legal notice is only a link to the website, and only to an https address.
  @Test func legalNoticeLinksOnlyToHTTPS() {
    #expect(AppLinks.page("impressum", on: "") == nil)
    #expect(AppLinks.page("impressum", on: "http://aparta.example") == nil)
    #expect(AppLinks.page("impressum", on: "aparta.example") == nil)
    #expect(AppLinks.page("impressum", on: "https://aparta.example")?.absoluteString == "https://aparta.example/impressum")
    #expect(AppLinks.page("datenschutz", on: "https://aparta.example/")?.absoluteString == "https://aparta.example/datenschutz")
    #expect(AppLinks.legalNotice == AppLinks.page("impressum", on: AppLinks.website))
    #expect(AppLinks.privacy == AppLinks.page("datenschutz", on: AppLinks.website))
    #expect(AppLinks.source.scheme == "https" && AppLinks.source.host == "github.com")
  }
}
