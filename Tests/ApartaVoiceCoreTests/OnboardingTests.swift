import Foundation
import Testing
@testable import ApartaVoiceCore

@Suite struct OnboardingTests {
  @Test func fiveStepsInOrder() {
    #expect(OnboardingStep.allCases.map(\.title) == ["Willkommen", "Mikrofon", "Bedienungshilfen", "Spracherkennung", "Ausprobieren"])
    #expect(OnboardingStep.microphone.progress == "Schritt 2 von 5")
    #expect(OnboardingStep.welcome.next == .microphone && OnboardingStep.tryIt.next == nil)
    #expect(OnboardingStep.welcome.previous == nil && OnboardingStep.model.previous == .accessibility)
    #expect(OnboardingStep.allCases.allSatisfy { $0.id == $0.rawValue })
  }

  @Test(arguments: [(-3, OnboardingStep.welcome), (0, .welcome), (2, .accessibility), (4, .tryIt), (99, .tryIt)])
  func resumeClampsTheSavedStep(saved: Int, step: OnboardingStep) {
    #expect(OnboardingStep.resume(saved) == step)
  }

  /// New installs see the setup; people updating from a version without it do not.
  @Test func onlyNewInstallsSeeTheSetup() throws {
    #expect(!Settings().onboardingDone && Settings().onboardingStep == 0)
    let old = try JSONDecoder().decode(Settings.self, from: Data(#"{"name": "Oliver"}"#.utf8))
    #expect(old.onboardingDone)
    var s = Settings()
    s.onboardingStep = 3
    let back = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s))
    #expect(!back.onboardingDone && back.onboardingStep == 3)
  }

  @Test func accessibilityHelpAfterTenSeconds() {
    #expect(!Onboarding.showAccessibilityHelp(waited: 9.9))
    #expect(Onboarding.showAccessibilityHelp(waited: 10))
  }

  @Test(arguments: [
    (["fr-DE", "de-DE"], "fr"), (["de_AT"], "de"), (["ja-JP", "en-US"], "en"), (["ja-JP"], "de"), ([String](), "de"), (["PL"], "pl"),
  ])
  func preselectsTheMacLanguage(preferred: [String], expected: String) {
    #expect(Onboarding.defaultLanguage(preferred: preferred) == expected)
  }

  @Test func threeModelCardsForGerman() {
    let cards = Onboarding.modelCards(languages: ["de"], memoryGB: 16)
    #expect(cards.map(\.kind) == [.recommended, .faster, .accurate])
    #expect(cards.map(\.model.id) == ["parakeet-ultra", "canary-180m-flash", "canary-1b-v2"])
    #expect(cards.map(\.kind.title) == ["Empfohlen", "Schneller", "Genauer"])
    #expect(Set(cards.map(\.id)).count == 3)
  }

  @Test func cardsCoverEveryChosenLanguage() {
    let cards = Onboarding.modelCards(languages: ["de", "ja"], memoryGB: 16)
    #expect(cards.map(\.model.id) == ["qwen3-asr-0.6b", "whisper-small", "qwen3-asr-1.7b"])
    #expect(cards.allSatisfy { $0.model.supportsAll(["de", "ja"]) })
    #expect(Onboarding.modelCards(languages: ["xx"], memoryGB: 16).isEmpty)
  }

  @Test func blockerOrder() {
    let ok = EngineStatus(ok: true, detail: "Apple")
    let loading = EngineStatus(ok: false, detail: "Sprachpaket Deutsch wird beim ersten Diktat geladen")
    #expect(Onboarding.blocker(microphone: false, accessibility: false, engine: loading) == "Mikrofon fehlt")
    #expect(Onboarding.blocker(microphone: true, accessibility: false, engine: ok) == "Bedienungshilfen fehlen")
    #expect(Onboarding.blocker(microphone: true, accessibility: true, engine: loading) == loading.detail)
    #expect(Onboarding.blocker(microphone: true, accessibility: true, engine: ok) == nil)
  }

  @Test func tryItHelpNamesTheCause() {
    #expect(Onboarding.tryItHelp(status: nil, pasted: false) == nil)
    #expect(Onboarding.tryItHelp(status: .ok, pasted: true) == nil)
    #expect(Onboarding.tryItHelp(status: .ok, pasted: false)?.contains("Bedienungshilfen") == true)
    #expect(Onboarding.tryItHelp(status: .empty, pasted: false)?.contains("Mikrofon") == true)
    #expect(Onboarding.tryItHelp(status: .cancelled, pasted: false) != nil)
    #expect(Onboarding.tryItHelp(status: .error, pasted: false) != nil)
  }

  @Test func typedTextIsNoSuccess() {
    #expect(Onboarding.tryItSucceeded(status: .ok, pasted: true))
    #expect(!Onboarding.tryItSucceeded(status: nil, pasted: true))
    #expect(!Onboarding.tryItSucceeded(status: .ok, pasted: false))
    #expect(!Onboarding.tryItSucceeded(status: .empty, pasted: true))
    #expect(!Onboarding.tryItSucceeded(status: .error, pasted: true))
  }

  @Test func firstWinComparesWithTyping() throws {
    #expect(Onboarding.firstWin(words: 0, durationMs: 3000) == nil)
    let win = try #require(Onboarding.firstWin(words: 12, durationMs: 4200))
    #expect(win.spokenSeconds == 4 && win.typedSeconds == 18 && win.factor == 4)
    #expect(win.headline == "Geschafft: 12 Wörter in 4 Sekunden.")
    #expect(win.detail == "Getippt hätte das etwa 18 Sekunden gedauert, also rund 4-mal so lange.")
  }

  @Test func firstWinStaysHonestWhenSpeakingWasSlow() throws {
    let win = try #require(Onboarding.firstWin(words: 1, durationMs: 300))
    #expect(win.spokenSeconds == 1 && win.typedSeconds == 2 && win.factor == 2)
    #expect(win.headline == "Geschafft: 1 Wort in 1 Sekunde.")
    let slow = try #require(Onboarding.firstWin(words: 2, durationMs: 9000))
    #expect(slow.factor == 1)
    #expect(slow.detail == "Getippt hätte das etwa 3 Sekunden gedauert. Bei längeren Texten wächst der Vorsprung.")
    #expect(Onboarding.FirstWin(words: 1, spokenSeconds: 0, typedSeconds: 1).factor == 1)
  }

  @Test func oneTipPerEarlyDictationThenQuiet() {
    #expect(Onboarding.tip(afterDictations: 0) == nil)
    #expect(Onboarding.tip(afterDictations: 1) == Onboarding.tips[0])
    #expect(Onboarding.tip(afterDictations: Onboarding.tips.count) == Onboarding.tips.last)
    #expect(Onboarding.tip(afterDictations: Onboarding.tips.count + 1) == nil)
    #expect(Set(Onboarding.tips).count == Onboarding.tips.count)
  }
}

