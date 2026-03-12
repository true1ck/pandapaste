import AppKit.NSEvent
import Defaults
import Foundation

enum PopupPosition: String, CaseIterable, Identifiable, CustomStringConvertible, Defaults.Serializable {
  private static let minimumVisibleHeightRatio: CGFloat = 0.7

  case cursor
  case statusItem
  case window
  case center
  case lastPosition

  var id: Self { self }

  var description: String {
    switch self {
    case .cursor:
      return NSLocalizedString("PopupAtCursor", tableName: "AppearanceSettings", comment: "")
    case .statusItem:
      return NSLocalizedString("PopupAtMenuBarIcon", tableName: "AppearanceSettings", comment: "")
    case .window:
      return NSLocalizedString("PopupAtWindowCenter", tableName: "AppearanceSettings", comment: "")
    case .center:
      return NSLocalizedString("PopupAtScreenCenter", tableName: "AppearanceSettings", comment: "")
    case .lastPosition:
      return NSLocalizedString("PopupAtLastPosition", tableName: "AppearanceSettings", comment: "")
    }
  }

  // swiftlint:disable:next cyclomatic_complexity
  func origin(size: NSSize, statusBarButton: NSStatusBarButton?) -> NSPoint {
    switch self {
    case .center:
      if let frame = NSScreen.forPopup?.visibleFrame {
        return NSRect.centered(ofSize: size, in: frame).origin
      }
    case .window:
      if let frame = NSWorkspace.shared.frontmostApplication?.windowFrame {
        return NSRect.centered(ofSize: size, in: frame).origin
      }
    case .statusItem:
      if let statusBarButton, let screen = NSScreen.main {
        let rectInWindow = statusBarButton.convert(statusBarButton.bounds, to: nil)
        if let screenRect = statusBarButton.window?.convertToScreen(rectInWindow) {
          var topLeftPoint = NSPoint(x: screenRect.minX, y: screenRect.minY - size.height)
          // Ensure that window doesn't spill over to the right screen.
          if (topLeftPoint.x + size.width) > screen.frame.maxX {
            topLeftPoint.x = screen.frame.maxX - size.width
          }

          return topLeftPoint
        }
      }
    case .lastPosition:
      if let frame = NSScreen.forPopup?.visibleFrame {
        let relativePos = Defaults[.windowPosition]
        let anchorX = frame.minX + frame.width * relativePos.x
        let anchorY = frame.minY + frame.height * relativePos.y
        // Anchor is top middle of frame
        return NSPoint(x: anchorX - size.width / 2, y: anchorY - size.height)
      }
    default:
      break
    }

    return cursorOrigin(size: size)
  }

  private func cursorOrigin(size: NSSize) -> NSPoint {
    let point = NSEvent.mouseLocation
    guard let visibleFrame = NSScreen.containing(point: point)?.visibleFrame ?? NSScreen.forPopup?.visibleFrame else {
      return NSPoint(x: point.x, y: point.y - size.height)
    }

    let spaceBelow = point.y - visibleFrame.minY
    let spaceAbove = visibleFrame.maxY - point.y

    if spaceBelow >= size.height {
      return NSPoint(x: point.x, y: point.y - size.height)
    }

    if spaceAbove >= size.height {
      return NSPoint(x: point.x, y: point.y)
    }

    let minimumVisibleHeight = min(size.height, visibleFrame.height) * Self.minimumVisibleHeightRatio

    if spaceAbove >= spaceBelow {
      let topAnchoredY = min(point.y, visibleFrame.maxY - minimumVisibleHeight)
      return NSPoint(x: point.x, y: max(visibleFrame.minY, topAnchoredY))
    } else {
      let bottomAnchoredY = max(point.y - size.height, visibleFrame.minY - size.height + minimumVisibleHeight)
      return NSPoint(x: point.x, y: min(bottomAnchoredY, visibleFrame.maxY - minimumVisibleHeight))
    }
  }
}
