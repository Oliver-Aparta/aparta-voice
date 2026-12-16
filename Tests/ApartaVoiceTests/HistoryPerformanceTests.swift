import ApartaVoiceCore
import AppKit
import SwiftUI
import Testing
@testable import ApartaVoice

/// Guards against the slow history: 1,923 dictations once took 12 s to open because every row was built.
/// Counts views instead of measuring time, so the result does not depend on how fast the machine is.
@MainActor
@Suite(.serialized) struct HistoryPerformanceTests {
  private func open(_ f: Fixture, page: Page) -> NSWindow {
    f.model.page = page
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1240, height: 820), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = NSHostingView(rootView: HubView(model: f.model, dictation: f.dictation))
    draw(window)
    return window
  }

  private func draw(_ window: NSWindow) {
    window.contentView!.layoutSubtreeIfNeeded()
    window.contentView!.displayIfNeeded()
  }

  private func views(_ v: NSView) -> Int { v.subviews.reduce(1) { $0 + views($1) } }

  @Test func longHistoryBuildsNoMoreRowsThanAShortOne() {
    let short = open(Fixture(transcripts: Fixture.history(100, days: 3)), page: .history)
    let long = open(Fixture(transcripts: Fixture.history(3000, days: 60)), page: .history)
    #expect(views(long.contentView!) <= views(short.contentView!) + 50)
  }

  @Test func oneBusyDayIsLazyToo() {
    let few = open(Fixture(transcripts: Fixture.history(50, days: 1)), page: .history)
    let many = open(Fixture(transcripts: Fixture.history(2000, days: 1)), page: .history)
    #expect(views(many.contentView!) <= views(few.contentView!) + 50)
  }

  @Test func scrollingReachesLaterRowsWithoutBuildingAll() async throws {
    let window = open(Fixture(transcripts: Fixture.history(2000, days: 40)), page: .history)
    let scroll = try #require(Fixture.scrollView(in: window.contentView!))
    let clock = ContinuousClock()
    let time = clock.measure {
      for i in 1...30 {
        scroll.contentView.scroll(to: NSPoint(x: 0, y: Double(i) * 300))
        scroll.reflectScrolledClipView(scroll.contentView)
        draw(window)
      }
    }
    #expect(scroll.contentView.bounds.minY == 9000)
    #expect(views(window.contentView!) < 2000)
    print("History with 2000 dictations: \(time / 30) per 300 pt scroll step")
  }

  @Test(arguments: Page.allCases) func everyPageDraws(_ page: Page) {
    let window = open(Fixture(transcripts: Fixture.history(60, days: 5)), page: page)
    #expect(window.contentView!.fittingSize.width > 0)
  }

  @Test func emptyHistoryDraws() {
    #expect(views(open(Fixture(), page: .history).contentView!) > 1)
  }
}
