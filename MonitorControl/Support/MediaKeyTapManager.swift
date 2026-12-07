//  Copyright © MonitorControl. @JoniVR, @theOneyouseek, @waydabber and others

import Cocoa
import Foundation
import MediaKeyTap
import os.log

class MediaKeyTapManager: MediaKeyTapDelegate {
  var mediaKeyTap: MediaKeyTap?

  func handle(mediaKey: MediaKey, event: KeyEvent?, modifiers: NSEvent.ModifierFlags?) {
    let isPressed = event?.keyPressed ?? true
    guard isPressed, app.sleepID == 0, app.reconfigureID == 0 else {
      return
    }
    guard [.brightnessUp, .brightnessDown].contains(mediaKey) else {
      return
    }
    let isOption = modifiers?.contains(.option) ?? false
    let isShift = modifiers?.contains(.shift) ?? false
    let isSmallIncrement = isOption && isShift
    for display in DisplayManager.shared.getAffectedDisplays() {
      display.stepBrightness(isUp: mediaKey == .brightnessUp, isSmallIncrement: isSmallIncrement)
    }
  }

  func updateMediaKeyTap() {
    self.mediaKeyTap?.stop()
    self.mediaKeyTap = nil
    let hasExternalDisplay = DisplayManager.shared.getAllDisplays().contains { !$0.isBuiltIn() }
    guard hasExternalDisplay, app.sleepID == 0, app.reconfigureID == 0 else {
      return
    }
    self.mediaKeyTap = MediaKeyTap(delegate: self, on: KeyPressMode.keyDownAndUp, for: [.brightnessUp, .brightnessDown], observeBuiltIn: true)
    self.mediaKeyTap?.start()
  }

  static func acquirePrivileges(firstAsk: Bool = false) {
    if !self.readPrivileges(prompt: true), !firstAsk {
      let alert = NSAlert()
      alert.messageText = "Shortcuts not available"
      alert.informativeText = "You need to enable MonitorBrightness in System Settings > Privacy & Security > Accessibility for F1/F2 brightness keys to work."
      alert.runModal()
    }
  }

  static func readPrivileges(prompt: Bool) -> Bool {
    let options: NSDictionary = [kAXTrustedCheckOptionPrompt.takeRetainedValue() as NSString: prompt]
    let status = AXIsProcessTrustedWithOptions(options)
    os_log("Reading Accessibility privileges - Current access status %{public}@", type: .info, String(status))
    return status
  }
}
