import AppKit
import Defaults

enum AutoPastePermissionResolution {
  case granted
  case disabledAutoPaste
  case cancelled
}

struct Accessibility {
  private static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
  private static var alertVisible = false
  private static var lastPermissionPromptAt: Date?

  static var allowed: Bool { AXIsProcessTrustedWithOptions(nil) }

  @discardableResult
  static func check(prompt: Bool = true) -> Bool {
    guard !allowed else {
      return true
    }

    return false
  }

  @MainActor
  static func resolveAutoPastePermission() -> AutoPastePermissionResolution {
    guard !allowed else {
      return .granted
    }
    guard shouldPresentPermissionAlert() else {
      return .cancelled
    }
    let settingsName: String
    let paneName: String
    if #available(macOS 13.0, *) {
      settingsName = NSLocalizedString("system_settings_name", comment: "")
      paneName = NSLocalizedString("system_settings_pane", comment: "")
    } else {
      settingsName = NSLocalizedString("system_preferences_name", comment: "")
      paneName = NSLocalizedString("system_preferences_pane", comment: "")
    }

    alertVisible = true
    lastPermissionPromptAt = Date()

    let alert = NSAlert()
    alert.messageText = NSLocalizedString("auto_paste_accessibility_alert_message", comment: "")
    alert.informativeText = NSLocalizedString("auto_paste_accessibility_alert_comment", comment: "")
      .replacingOccurrences(of: "{settings}", with: settingsName)
      .replacingOccurrences(of: "{pane}", with: paneName)
    alert.alertStyle = .warning
    alert.addButton(withTitle: NSLocalizedString("auto_paste_accessibility_alert_open", comment: ""))
    alert.addButton(withTitle: NSLocalizedString("auto_paste_accessibility_alert_disable", comment: ""))
    alert.addButton(withTitle: NSLocalizedString("auto_paste_accessibility_alert_cancel", comment: ""))

    let response = alert.runModal()
    alertVisible = false

    switch response {
    case .alertFirstButtonReturn:
      if let settingsURL {
        NSWorkspace.shared.open(settingsURL)
      }
      return .cancelled
    case .alertSecondButtonReturn:
      Defaults[.pasteByDefault] = false
      return .disabledAutoPaste
    default:
      return .cancelled
    }
  }
  @MainActor
  private static func shouldPresentPermissionAlert() -> Bool {
    guard !alertVisible else {
      return false
    }

    if let lastPermissionPromptAt,
       Date().timeIntervalSince(lastPermissionPromptAt) < 1.5 {
      return false
    }

    return true
  }
}
