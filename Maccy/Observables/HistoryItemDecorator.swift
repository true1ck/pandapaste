import AppKit.NSWorkspace
import Defaults
import Foundation
import Observation
import Sauce

extension Notification.Name {
  static let historyItemRecognizedTextDidChange = Notification.Name("historyItemRecognizedTextDidChange")
}

@Observable
class HistoryItemDecorator: Identifiable, Hashable, HasVisibility {
  static func == (lhs: HistoryItemDecorator, rhs: HistoryItemDecorator) -> Bool {
    return lhs.id == rhs.id
  }

  static var previewImageSize: NSSize { NSScreen.forPopup?.visibleFrame.size ?? NSSize(width: 2048, height: 1536) }
  static var thumbnailImageSize: NSSize { NSSize(width: 340, height: Defaults[.imageMaxHeight]) }

  let id = UUID()

  var title: String = ""
  var attributedTitle: AttributedString?

  var isVisible: Bool = true
  var selectionIndex: Int = -1
  var isSelected: Bool {
    return selectionIndex != -1
  }
  var shortcuts: [KeyShortcut] = []

  var application: String? {
    if item.universalClipboard {
      return "iCloud"
    }

    guard let bundle = item.application,
      let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle)
    else {
      return nil
    }

    return url.deletingPathExtension().lastPathComponent
  }

  var hasImage: Bool { item.hasImageData }

  var previewImageGenerationTask: Task<(), Error>?
  var recognizedTextGenerationTask: Task<(), Error>?
  var thumbnailImageGenerationTask: Task<(), Error>?
  var previewImage: NSImage?
  var recognizedText: String?
  var thumbnailImage: NSImage?
  var applicationImage: ApplicationImage

  // 10k characters seems to be more than enough on large displays
  var text: String { item.previewableText.shortened(to: 10_000) }
  var searchDate: Date { item.lastCopiedAt }
  var searchApplicationStrings: [String] {
    [application, item.application]
      .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
  }
  var searchTypeIdentifiers: Set<String> {
    var identifiers = Set<String>()

    if item.hasImageData {
      identifiers.insert("image")
    }
    if !item.fileURLs.isEmpty {
      identifiers.insert("file")
    }
    if item.text?.isEmpty == false || item.htmlData != nil || item.rtfData != nil {
      identifiers.insert("text")
    }
    if item.htmlData != nil {
      identifiers.insert("html")
    }
    if item.rtfData != nil {
      identifiers.insert("rtf")
    }

    return identifiers
  }
  var searchableStrings: [String] {
    var values = [title, text]
    values.append(contentsOf: searchApplicationStrings)

    if let recognizedText {
      values.append(recognizedText)
    }

    return values
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
  }
  var displayTitle: String {
    let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
    if !trimmedTitle.isEmpty {
      return trimmedTitle
    }

    if let recognizedText {
      let trimmedRecognizedText = recognizedText.trimmingCharacters(in: .whitespacesAndNewlines)
      if !trimmedRecognizedText.isEmpty {
        return trimmedRecognizedText.shortened(to: 140)
      }
    }

    if let fileURL = item.fileURLs.first {
      return fileURL.lastPathComponent
    }

    let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if !trimmedText.isEmpty {
      return trimmedText.shortened(to: 140)
    }

    if let application {
      return application
    }

    return NSLocalizedString("history_insights_empty_clip", comment: "")
  }

  var isPinned: Bool { item.pin != nil }
  var isUnpinned: Bool { item.pin == nil }
  var isFavorite: Bool { item.favorite }

  func hash(into hasher: inout Hasher) {
    // We need to hash title and attributedTitle, so SwiftUI knows it needs to update the view if they chage
    hasher.combine(id)
    hasher.combine(title)
    hasher.combine(attributedTitle)
  }

  private(set) var item: HistoryItem

  init(_ item: HistoryItem, shortcuts: [KeyShortcut] = []) {
    self.item = item
    self.shortcuts = shortcuts
    self.title = item.title
    self.applicationImage = ApplicationImageCache.shared.getImage(item: item)

    synchronizeItemPin()
    synchronizeItemTitle()
  }

  @MainActor
  func ensureThumbnailImage() {
    guard hasImage else {
      return
    }
    guard thumbnailImage == nil else {
      return
    }
    guard thumbnailImageGenerationTask == nil else {
      return
    }
    thumbnailImageGenerationTask = Task { [weak self] in
      self?.generateThumbnailImage()
    }
  }

  @MainActor
  func ensurePreviewImage() {
    guard hasImage else {
      return
    }
    guard previewImage == nil else {
      return
    }
    guard previewImageGenerationTask == nil else {
      return
    }
    previewImageGenerationTask = Task { [weak self] in
      self?.generatePreviewImage()
    }
  }

  @MainActor
  func ensureRecognizedText() {
    guard hasImage else {
      return
    }
    guard recognizedText == nil else {
      return
    }
    guard recognizedTextGenerationTask == nil else {
      return
    }
    let id = id
    // Nothing here keeps the decorator alive while it waits its turn, so a deleted item is freed.
    recognizedTextGenerationTask = Task { @MainActor [weak self] in
      guard !Task.isCancelled else {
        return
      }
      let text = await TextRecognizer.shared.text(for: id) { [weak self] in
        self?.imageDataForTextRecognition
      }
      guard !Task.isCancelled else {
        return
      }
      self?.recognizedTextGenerationTask = nil
      self?.apply(recognizedText: text)
    }
  }

  @MainActor
  func asyncGetPreviewImage() async -> NSImage? {
    if let image = previewImage {
      return image
    }
    ensurePreviewImage()
    _ = await previewImageGenerationTask?.result
    return previewImage
  }

  @MainActor
  func asyncGetRecognizedText() async -> String? {
    if let recognizedText {
      return recognizedText
    }
    ensureRecognizedText()
    TextRecognizer.shared.prioritize(id)
    _ = await recognizedTextGenerationTask?.result
    return recognizedText
  }

  @MainActor
  func cleanupImages() {
    thumbnailImageGenerationTask?.cancel()
    previewImageGenerationTask?.cancel()
    cancelTextRecognition()
    thumbnailImage?.recache()
    previewImage?.recache()
    thumbnailImage = nil
    previewImage = nil
    recognizedText = nil
  }

  @MainActor
  func cancelTextRecognition() {
    recognizedTextGenerationTask?.cancel()
    recognizedTextGenerationTask = nil
    TextRecognizer.shared.cancel(id)
  }

  @MainActor
  private func generateThumbnailImage() {
    guard let image = item.image else {
      return
    }
    thumbnailImage = image.resized(to: HistoryItemDecorator.thumbnailImageSize)
  }

  @MainActor
  private func generatePreviewImage() {
    guard let image = item.image else {
      return
    }
    previewImage = image.resized(to: HistoryItemDecorator.previewImageSize)
  }

  // Asked for when the item's turn comes, which may be after it was deleted.
  @MainActor
  private var imageDataForTextRecognition: Data? {
    guard !item.isDeleted, item.modelContext != nil else {
      return nil
    }
    return item.imageData
  }

  @MainActor
  private func apply(recognizedText newRecognizedText: String?) {
    let changed = newRecognizedText != recognizedText
    recognizedText = newRecognizedText

    if changed {
      NotificationCenter.default.post(name: .historyItemRecognizedTextDidChange, object: self)
    }
  }

  @MainActor
  func sizeImages() {
    generatePreviewImage()
    generateThumbnailImage()
  }

  func highlight(_ query: String, _ ranges: [Range<String.Index>]) {
    guard !query.isEmpty, !ranges.isEmpty, !title.isEmpty else {
      attributedTitle = nil
      return
    }

    var attributedString = AttributedString(title.shortened(to: 500))
    for range in ranges {
      if let lowerBound = AttributedString.Index(range.lowerBound, within: attributedString),
         let upperBound = AttributedString.Index(range.upperBound, within: attributedString) {
        switch Defaults[.highlightMatch] {
        case .bold:
          attributedString[lowerBound..<upperBound].font = .bold(.body)()
        case .italic:
          attributedString[lowerBound..<upperBound].font = .italic(.body)()
        case .underline:
          attributedString[lowerBound..<upperBound].underlineStyle = .single
        default:
          attributedString[lowerBound..<upperBound].backgroundColor = .findHighlightColor
          attributedString[lowerBound..<upperBound].foregroundColor = .black
        }
      }
    }

    attributedTitle = attributedString
  }

  @MainActor
  func togglePin() {
    if item.pin != nil {
      item.pin = nil
    } else {
      let pin = HistoryItem.randomAvailablePin
      item.pin = pin
    }
  }

  @MainActor
  func toggleFavorite() {
    item.favorite.toggle()
  }

  private func synchronizeItemPin() {
    _ = withObservationTracking {
      item.pin
    } onChange: { [weak self] in
      DispatchQueue.main.async {
        guard let self else {
          return
        }
        if let pin = self.item.pin {
          self.shortcuts = KeyShortcut.create(character: pin)
        }
        self.synchronizeItemPin()
      }
    }
  }

  private func synchronizeItemTitle() {
    _ = withObservationTracking {
      item.title
    } onChange: { [weak self] in
      DispatchQueue.main.async {
        guard let self else {
          return
        }
        self.title = self.item.title
        self.synchronizeItemTitle()
      }
    }
  }
}
