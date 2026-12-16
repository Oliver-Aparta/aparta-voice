import Foundation

// What the history and statistics pages show, computed once per change instead of once per redraw.

public enum HistoryFilter: String, CaseIterable, Identifiable, Sendable {
  case all = "Alle", flagged = "Markiert", problems = "Probleme"
  public var id: String { rawValue }

  func matches(_ t: Transcript) -> Bool {
    switch self {
    case .all: true
    case .flagged: t.flagged
    case .problems: t.status != .ok
    }
  }
}

/// The history as one flat list: a day header, then that day's dictations. Flat, so a lazy stack builds
/// only the rows on screen; nested per-day stacks would build a whole day at once.
public struct HistoryList: Sendable, Equatable {
  public enum Item: Identifiable, Sendable, Equatable {
    case day(Date)
    case row(Transcript, first: Bool, last: Bool)

    public enum ID: Hashable, Sendable { case day(Date), row(UUID) }
    public var id: ID {
      switch self {
      case let .day(d): .day(d)
      case let .row(t, _, _): .row(t.id)
      }
    }
  }

  public private(set) var items: [Item] = []
  public var isEmpty: Bool { items.isEmpty }

  public init() {}

  public init(_ transcripts: [Transcript], query: String = "", filter: HistoryFilter = .all, calendar: Calendar = .current) {
    let q = query.trimmingCharacters(in: .whitespaces).lowercased()
    let hits = transcripts.filter { t in
      filter.matches(t) && (q.isEmpty || t.finalText.lowercased().contains(q) || t.rawText.lowercased().contains(q) || t.appName.lowercased().contains(q))
    }
    let byDay = Dictionary(grouping: hits) { calendar.startOfDay(for: $0.createdAt) }
    items.reserveCapacity(hits.count + byDay.count)
    for day in byDay.keys.sorted(by: >) {
      let rows = byDay[day]!
      items.append(.day(day))
      for (i, t) in rows.enumerated() { items.append(.row(t, first: i == 0, last: i == rows.count - 1)) }
    }
  }
}

/// Totals over all successful dictations, collected in a single pass.
public struct HistoryStats: Sendable, Equatable {
  public struct Day: Sendable, Equatable {
    public var count = 0
    public var words = 0
    public var durationMs = 0
    public init(count: Int = 0, words: Int = 0, durationMs: Int = 0) {
      self.count = count
      self.words = words
      self.durationMs = durationMs
    }
  }

  public private(set) var count = 0
  public private(set) var words = 0
  public private(set) var durationMs = 0
  public private(set) var fixes = Fixes()
  public private(set) var byDay: [Date: Day] = [:]
  public private(set) var byCategory: [AppCategory: Int] = [:]
  public private(set) var byApp: [String: Int] = [:]
  private let calendar: Calendar

  public init(_ transcripts: [Transcript], calendar: Calendar = .current) {
    self.calendar = calendar
    for t in transcripts where t.status == .ok {
      count += 1
      words += t.words
      durationMs += t.durationMs
      fixes.dictionary += t.fixes.dictionary
      fixes.cleanup += t.fixes.cleanup
      byCategory[t.category, default: 0] += 1
      if !t.appName.isEmpty { byApp[t.appName, default: 0] += 1 }
      let day = calendar.startOfDay(for: t.createdAt)
      byDay[day, default: Day()].count += 1
      byDay[day, default: Day()].words += t.words
      byDay[day, default: Day()].durationMs += t.durationMs
    }
  }

  /// Minutes saved against typing at 40 WpM.
  public var minutesSaved: Int { max(0, Int((Double(words) / 40 - Double(durationMs) / 60_000).rounded())) }

  public var wordsPerMinute: Int { durationMs > 3000 ? Int(Double(words) / (Double(durationMs) / 60_000)) : 0 }

  /// The most used apps; equal counts are ordered by name so the line does not jump around.
  public func topApps(_ n: Int) -> [(name: String, count: Int)] {
    byApp.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(n).map { (name: $0.key, count: $0.value) }
  }

  /// Days in a row up to today; a day without a dictation yet does not break the streak.
  public func currentStreak(now: Date = Date()) -> Int {
    var day = calendar.startOfDay(for: now)
    if byDay[day] == nil { day = calendar.date(byAdding: .day, value: -1, to: day)! }
    var n = 0
    while byDay[day] != nil {
      n += 1
      day = calendar.date(byAdding: .day, value: -1, to: day)!
    }
    return n
  }

  public var longestStreak: Int {
    var best = 0, run = 0
    var prev: Date?
    for d in byDay.keys.sorted() {
      if let p = prev, calendar.dateComponents([.day], from: p, to: d).day == 1 { run += 1 } else { run = 1 }
      best = max(best, run)
      prev = d
    }
    return best
  }
}
