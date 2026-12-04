import Testing
@testable import ApartaVoiceCore

@Suite struct PollingTests {
  @Test func checksAreRareAndOnlyWhenVisible() {
    #expect(Polling.statusSeconds >= 10 && Polling.modelsSeconds >= 10)
    #expect(Polling.shouldRefresh(windowVisible: true))
    #expect(!Polling.shouldRefresh(windowVisible: false))
  }

  @Test func restingWaveformIsStillAndVisible() {
    #expect(Polling.restLevels.count == 9)
    #expect(Polling.restLevels.allSatisfy { $0 >= 0 && $0 <= 0.44 })
    #expect(Set(Polling.restLevels).count > 1)
  }
}
