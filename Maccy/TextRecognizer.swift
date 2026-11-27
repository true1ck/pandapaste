import Foundation
import ImageIO
import Vision

/// Reads the text out of copied images, one image at a time, on a queue of its own.
///
/// `VNImageRequestHandler.perform` blocks its thread until Vision is done, and Vision needs
/// other threads to get there. Do not call it from a Swift task: that blocks the shared
/// cooperative pool, and with one task per history image every pool thread ended up waiting.
/// Nothing finished, background queues stopped and memory grew to gigabytes.
@MainActor
final class TextRecognizer {
  typealias Recognize = @Sendable (Data) -> String?

  static let shared = TextRecognizer()

  private struct Request {
    let id: UUID
    let imageData: @MainActor () -> Data?
    let continuation: CheckedContinuation<String?, Never>
  }

  private let queue = DispatchQueue(label: "com.true1ck.PandaPaste.text-recognition", qos: .utility)
  private let recognize: Recognize
  private var waiting: [Request] = []
  private var urgentID: UUID?
  private var isBusy = false

  init(recognize: @escaping Recognize = { TextRecognizer.recognizeWithVision($0) }) {
    self.recognize = recognize
  }

  /// `imageData` is asked for only when the request reaches the front of the line, so waiting
  /// requests hold no image. Returns nil if the request is cancelled before it starts.
  func text(for id: UUID, imageData: @escaping @MainActor () -> Data?) async -> String? {
    await withCheckedContinuation { continuation in
      waiting.append(Request(id: id, imageData: imageData, continuation: continuation))
      startNext()
    }
  }

  /// Runs this request next, for the image the user is looking at.
  func prioritize(_ id: UUID) {
    urgentID = id
  }

  /// Drops a waiting request. One that has already started runs to the end.
  func cancel(_ id: UUID) {
    guard let index = waiting.firstIndex(where: { $0.id == id }) else {
      return
    }

    waiting.remove(at: index).continuation.resume(returning: nil)
  }

  private func startNext() {
    while !isBusy, !waiting.isEmpty {
      let index = waiting.firstIndex(where: { $0.id == urgentID }) ?? 0
      let request = waiting.remove(at: index)

      guard let data = request.imageData() else {
        request.continuation.resume(returning: nil)
        continue
      }

      isBusy = true
      queue.async { [recognize] in
        let text = autoreleasepool { recognize(data) }
        Task { @MainActor in
          self.isBusy = false
          request.continuation.resume(returning: text)
          self.startNext()
        }
      }
    }
  }

  nonisolated static func recognizeWithVision(_ imageData: Data) -> String? {
    guard let source = CGImageSourceCreateWithData(imageData as CFData, nil),
          let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
      return nil
    }

    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = true

    do {
      try VNImageRequestHandler(cgImage: cgImage).perform([request])
    } catch {
      return nil
    }

    guard let observations = request.results else {
      return nil
    }

    let text = observations
      .compactMap { $0.topCandidates(1).first?.string }
      .joined(separator: "\n")
      .trimmingCharacters(in: .whitespacesAndNewlines)

    return text.isEmpty ? nil : text
  }
}
