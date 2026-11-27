import XCTest
@testable import PandaPaste

@MainActor
final class HistoryInsightsTests: XCTestCase {
  func testBuildsMostUsedRepeatedFavoritesAndStreaks() {
    let pinned = item(title: "Pinned note", copies: 2, lastCopiedAt: date("2026-03-10 09:00:00"), pinned: true)
    let frequent = item(title: "Frequent note", copies: 5, lastCopiedAt: date("2026-03-12 11:00:00"))
    let another = item(title: "Another note", copies: 3, lastCopiedAt: date("2026-03-11 10:00:00"))

    let insights = HistoryInsightsBuilder.build(from: [pinned, frequent, another])

    XCTAssertEqual(insights.mostUsed.map(\.title), ["Frequent note", "Another note", "Pinned note"])
    XCTAssertEqual(insights.repeatedCopies.map(\.title), ["Frequent note", "Another note", "Pinned note"])
    XCTAssertEqual(insights.favorites.first?.title, "Pinned note")
    XCTAssertEqual(insights.streak.currentDays, 3)
    XCTAssertEqual(insights.streak.longestDays, 3)
    XCTAssertEqual(insights.streak.activeDays, 3)
  }

  private func item(title: String, copies: Int, lastCopiedAt: Date, pinned: Bool = false) -> HistoryItemDecorator {
    let item = HistoryItem()
    Storage.shared.context.insert(item)
    item.contents = [
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.string.rawValue,
        value: title.data(using: .utf8)
      )
    ]
    item.title = item.generateTitle()
    item.numberOfCopies = copies
    item.lastCopiedAt = lastCopiedAt
    if pinned {
      item.pin = "b"
    }
    return HistoryItemDecorator(item)
  }

  private func date(_ value: String) -> Date {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = .current
    formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
    return formatter.date(from: value)!
  }
}
