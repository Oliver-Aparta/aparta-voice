import Foundation
import Testing
@testable import ApartaVoiceCore

private let calendar: Calendar = {
  var c = Calendar(identifier: .gregorian)
  c.timeZone = TimeZone(identifier: "Europe/Berlin")!
  return c
}()

private func at(_ day: Int, _ hour: Int = 12, month: Int = 12) -> Date {
  calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
}

private func make(_ text: String, _ date: Date, app: String = "Mail", change: (inout Transcript) -> Void = { _ in }) -> Transcript {
  var t = Transcript()
  t.finalText = text
  t.rawText = "äh " + text
  t.createdAt = date
  t.appName = app
  t.words = Pipeline.countWords(text)
  t.durationMs = 6000
  change(&t)
  return t
}

@Suite struct HistoryListTests {
  private let data = [
    make("Hallo Welt", at(16, 20)),
    make("Zweiter Text", at(16, 9), app: "Notizen") { $0.flagged = true },
    make("", at(15), app: "") { $0.status = .error; $0.rawText = "" },
  ]

  private func texts(_ l: HistoryList) -> [String] {
    l.items.compactMap { if case let .row(t, _, _) = $0 { t.finalText } else { nil } }
  }

  @Test func groupsByDayNewestFirstAndMarksTheCardEdges() {
    let l = HistoryList(data, calendar: calendar)
    #expect(l.items == [
      .day(at(16, 0)), .row(data[0], first: true, last: false), .row(data[1], first: false, last: true),
      .day(at(15, 0)), .row(data[2], first: true, last: true),
    ])
    #expect(Set(l.items.map(\.id)).count == l.items.count)
  }

  @Test(arguments: [("hallo", "Hallo Welt"), ("  NOTIZ ", "Zweiter Text"), ("äh zweiter", "Zweiter Text")])
  func searchesTextRawTextAndApp(_ query: String, _ hit: String) {
    #expect(texts(HistoryList(data, query: query, calendar: calendar)) == [hit])
  }

  @Test func filters() {
    #expect(texts(HistoryList(data, filter: .flagged, calendar: calendar)) == ["Zweiter Text"])
    #expect(texts(HistoryList(data, filter: .problems, calendar: calendar)) == [""])
    #expect(HistoryList(data, query: "hallo", filter: .flagged, calendar: calendar).isEmpty)
    #expect(HistoryList().isEmpty && HistoryList([]).isEmpty)
    #expect(HistoryFilter.allCases.map(\.id) == ["Alle", "Markiert", "Probleme"])
  }
}

@Suite struct HistoryStatsTests {
  @Test func countsOnlySuccessfulDictations() {
    let s = HistoryStats([
      make("eins zwei", at(16)) { $0.category = .email; $0.fixes = Fixes(dictionary: 1, cleanup: 2) },
      make("drei", at(16)) { $0.fixes = Fixes(dictionary: 0, cleanup: 1) },
      make("weg", at(16)) { $0.status = .cancelled },
    ], calendar: calendar)
    #expect(s.count == 2 && s.words == 3 && s.durationMs == 12_000)
    #expect(s.fixes == Fixes(dictionary: 1, cleanup: 3))
    #expect(s.byCategory == [.email: 1, .other: 1])
    #expect(s.byDay == [at(16, 0): .init(count: 2, words: 3, durationMs: 12_000)])
  }

  @Test func speedAndSavedMinutes() {
    let s = HistoryStats([make("x", at(16)) { $0.words = 400; $0.durationMs = 120_000 }], calendar: calendar)
    #expect(s.wordsPerMinute == 200 && s.minutesSaved == 8)
    let short = HistoryStats([make("x", at(16)) { $0.durationMs = 3000 }], calendar: calendar)
    #expect(short.wordsPerMinute == 0)
    let slow = HistoryStats([make("x", at(16)) { $0.words = 1; $0.durationMs = 600_000 }], calendar: calendar)
    #expect(slow.minutesSaved == 0)
  }

  @Test func topAppsAreStableOnTies() {
    let s = HistoryStats(["B", "A", "C", "C", ""].map { make("x", at(16), app: $0) }, calendar: calendar)
    #expect(s.topApps(2).map(\.name) == ["C", "A"] && s.topApps(9).map(\.count) == [2, 1, 1])
  }

  @Test func streaks() {
    let s = HistoryStats([16, 15, 14, 10, 9, 8, 7].map { make("x", at($0)) }, calendar: calendar)
    #expect(s.currentStreak(now: at(16, 23)) == 3)
    #expect(s.currentStreak(now: at(17, 8)) == 3, "nothing dictated yet today")
    #expect(s.currentStreak(now: at(18)) == 0)
    #expect(s.longestStreak == 4)
    let empty = HistoryStats([], calendar: calendar)
    #expect(empty.currentStreak() == 0 && empty.longestStreak == 0 && empty.topApps(5).isEmpty)
  }

  @Test func streakSurvivesTheClockChange() {
    // 25 October 2026 has 25 hours in Germany.
    let s = HistoryStats([24, 25, 26].map { make("x", at($0, month: 10)) }, calendar: calendar)
    #expect(s.longestStreak == 3 && s.currentStreak(now: at(26, month: 10)) == 3)
  }
}

@Suite struct StoreWriterTests {
  private final class Log: @unchecked Sendable {
    private let lock = NSLock()
    private var names: [String] = []
    func add(_ s: String) { lock.withLock { names.append(s) } }
    var all: [String] { lock.withLock { names } }
  }

  private func data(_ name: String) -> StoreData {
    var d = StoreData()
    d.settings.name = name
    return d
  }

  @Test func saveNowIsOnDiskWhenItReturns() {
    let dir = TempDir()
    let store = FileStore(directory: dir.url)
    let writer = StoreWriter(store: store)
    writer.save(data("alt"))
    writer.saveNow(data("neu"))
    #expect(store.load().settings.name == "neu")
  }

  @Test func savesWithoutBlockingAndSkipsOutdatedVersions() {
    let log = Log()
    let started = DispatchSemaphore(value: 0), go = DispatchSemaphore(value: 0)
    let writer = StoreWriter { d in
      if d.settings.name == "1" { started.signal(); go.wait() }
      log.add(d.settings.name)
    }
    writer.save(data("1"))
    started.wait()
    // Returns although the first write is still running.
    writer.save(data("2"))
    writer.save(data("3"))
    #expect(log.all.isEmpty)
    go.signal()
    writer.saveNow(data("4"))
    #expect(log.all.first == "1" && log.all.last == "4" && !log.all.contains("2"))
  }

  @Test func aFailedWriteDoesNotStopLaterOnes() {
    let log = Log()
    let writer = StoreWriter(onError: { log.add("error: \($0.localizedDescription)") }) { d in
      if d.settings.name == "broken" { throw EngineError("full") }
      log.add(d.settings.name)
    }
    writer.saveNow(data("broken"))
    writer.saveNow(data("good"))
    #expect(log.all == ["error: full", "good"])
  }
}

@Suite struct PatternCacheTests {
  @Test func samePatternIsCompiledOnceAndCaseModesStayApart() {
    #expect(Pipeline.regex("apa-cache") === Pipeline.regex("apa-cache"))
    #expect(Pipeline.sub("A a", "a", "x") == "A x")
    #expect(Pipeline.sub("A a", "a", "x", caseInsensitive: true) == "x x")
  }

  @Test func snippetInsideASentenceIsReplaced() {
    let s = Snippet(trigger: "meine adresse", text: "Musterweg 1")
    let r = Pipeline.applySnippets("Schick es an Meine Adresse bitte", [s, Snippet(trigger: " ", text: "nie")])
    #expect(r.text == "Schick es an Musterweg 1 bitte" && r.used == [s.id])
  }
}
