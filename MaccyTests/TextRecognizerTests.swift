import XCTest
@testable import PandaPaste

@MainActor
class TextRecognizerTests: XCTestCase {
  private final class Log: @unchecked Sendable {
    private let lock = NSLock()
    private var active = 0
    private(set) var maxActive = 0
    private(set) var order: [Int] = []

    var finished: Int { lock.withLock { order.count } }

    func begin() {
      lock.withLock {
        active += 1
        maxActive = max(maxActive, active)
      }
    }

    func end(_ id: Int) {
      lock.withLock {
        active -= 1
        order.append(id)
      }
    }
  }

  func testRunsOneAtATimeAndLoadsEachImageAtItsTurn() async {
    let run = await scripted(count: 20) { _, _ in }

    XCTAssertEqual(run.log.maxActive, 1)
    XCTAssertEqual(run.log.order, Array(0..<20))
    XCTAssertEqual(run.results.compactMap { $0 }.count, 20)
    XCTAssertEqual((0..<20).map { run.loadedAfter[$0] }, Array(0..<20))
  }

  func testPrioritizedRequestRunsNext() async {
    let run = await scripted(count: 10) { recognizer, ids in recognizer.prioritize(ids[7]) }

    XCTAssertEqual(run.log.order, [0, 7, 1, 2, 3, 4, 5, 6, 8, 9])
  }

  func testCancelledWaitingRequestNeverLoadsItsImage() async {
    let run = await scripted(count: 10) { recognizer, ids in recognizer.cancel(ids[5]) }

    XCTAssertNil(run.results[5])
    XCTAssertNil(run.loadedAfter[5])
    XCTAssertEqual(run.log.order, [0, 1, 2, 3, 4, 6, 7, 8, 9])
  }

  func testRequestsWithoutImageDoNotStallTheLine() async {
    let recognizer = TextRecognizer { _ in "unexpected" }
    let tasks = (0..<5_000).map { _ in
      Task { @MainActor in await recognizer.text(for: UUID()) { nil } }
    }

    for task in tasks {
      let text = await task.value
      XCTAssertNil(text)
    }
  }

  // Hung for ever when every history image was read at once on Swift's shared threads.
  func testReadsTextOfManyHistoryImagesAtOnce() {
    let decorators = (0..<30).map { imageDecorator("Panda clipboard \($0)") }
    let finished = expectation(description: "all images read")

    Task { @MainActor in
      decorators.forEach { $0.ensureRecognizedText() }
      for decorator in decorators {
        _ = await decorator.asyncGetRecognizedText()
      }
      finished.fulfill()
    }

    wait(for: [finished], timeout: 240)
    XCTAssertEqual(decorators.filter { $0.recognizedText?.contains("Panda") == true }.count, 30)
  }

  func testCleanupDropsWaitingRecognition() async {
    let decorators = (0..<6).map { imageDecorator("Panda clipboard \($0)") }
    decorators.forEach { $0.ensureRecognizedText() }
    await Task.yield()
    decorators[4].cleanupImages()

    for decorator in decorators where decorator !== decorators[4] {
      let text = await decorator.asyncGetRecognizedText()
      XCTAssertNotNil(text)
    }
    XCTAssertNil(decorators[4].recognizedText)
    XCTAssertNil(decorators[4].recognizedTextGenerationTask)
  }

  func testDroppedDecoratorIsFreed() {
    weak var weakDecorator: HistoryItemDecorator?

    autoreleasepool {
      let decorator = imageDecorator("Panda")
      decorator.ensureRecognizedText()
      weakDecorator = decorator
    }

    XCTAssertNil(weakDecorator)
  }

  func testHasImage() {
    XCTAssertTrue(imageDecorator("Panda").hasImage)
    XCTAssertFalse(decorator(type: .string, value: Data("foo".utf8)).hasImage)
    XCTAssertFalse(decorator(type: .tiff, value: nil).hasImage)
  }

  /// Runs `count` requests against a fake recognizer whose first job waits until `during` has run.
  private func scripted(
    count: Int,
    during: (TextRecognizer, [UUID]) -> Void
  ) async -> (log: Log, results: [String?], loadedAfter: [Int: Int]) {
    let log = Log()
    let gate = DispatchSemaphore(value: 0)
    let recognizer = TextRecognizer { data in
      let id = Int(String(bytes: data, encoding: .utf8) ?? "") ?? -1
      log.begin()
      if log.finished == 0 {
        gate.wait()
      }
      log.end(id)
      return "text \(id)"
    }
    let ids = (0..<count).map { _ in UUID() }
    var loadedAfter: [Int: Int] = [:]
    let tasks = (0..<count).map { index in
      Task { @MainActor in
        await recognizer.text(for: ids[index]) {
          loadedAfter[index] = log.finished
          return Data(String(index).utf8)
        }
      }
    }
    try? await Task.sleep(for: .milliseconds(200))
    during(recognizer, ids)
    gate.signal()

    var results: [String?] = []
    for task in tasks {
      results.append(await task.value)
    }
    return (log, results, loadedAfter)
  }

  private func imageDecorator(_ text: String) -> HistoryItemDecorator {
    let image = NSImage(size: NSSize(width: 600, height: 120), flipped: false) { rect in
      NSColor.white.setFill()
      rect.fill()
      text.draw(
        at: NSPoint(x: 20, y: 40),
        withAttributes: [.font: NSFont.systemFont(ofSize: 36), .foregroundColor: NSColor.black]
      )
      return true
    }
    return decorator(type: .tiff, value: image.tiffRepresentation)
  }

  private func decorator(type: NSPasteboard.PasteboardType, value: Data?) -> HistoryItemDecorator {
    let item = HistoryItem()
    Storage.shared.context.insert(item)
    item.contents = [HistoryItemContent(type: type.rawValue, value: value)]
    return HistoryItemDecorator(item)
  }
}
