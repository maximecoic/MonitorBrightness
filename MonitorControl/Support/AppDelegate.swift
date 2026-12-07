//  Copyright © MonitorControl. @JoniVR, @theOneyouseek, @waydabber and others

import Cocoa
import Foundation
import MediaKeyTap
import os.log
import ServiceManagement

class AppDelegate: NSObject, NSApplicationDelegate {
  let statusItem: NSStatusItem = {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    item.behavior = .terminationOnRemoval
    return item
  }()

  let mediaKeyTap = MediaKeyTapManager()
  var reconfigureID: Int = 0
  var sleepID: Int = 0

  func applicationDidFinishLaunching(_: Notification) {
    app = self
    self.setupMenu()
    self.subscribeEventListeners()
    let isFirstLaunch = !prefs.bool(forKey: PrefKey.appAlreadyLaunched.rawValue)
    if isFirstLaunch {
      prefs.set(true, forKey: PrefKey.appAlreadyLaunched.rawValue)
    }
    self.checkPermissions(firstAsk: isFirstLaunch)
    self.promptLaunchAtLoginIfNeeded()
    CGDisplayRegisterReconfigurationCallback({ _, _, _ in app.displayReconfigured() }, nil)
    self.configure()
  }

  @objc func quitClicked(_: AnyObject) {
    NSApplication.shared.terminate(self)
  }

  @objc func displayReconfigured() {
    self.reconfigureID += 1
    self.updateMediaKeyTap()
    if self.sleepID == 0 {
      let dispatchedReconfigureID = self.reconfigureID
      DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
        self.configure(dispatchedReconfigureID: dispatchedReconfigureID)
      }
    }
  }

  func configure(dispatchedReconfigureID: Int = 0) {
    guard self.sleepID == 0, dispatchedReconfigureID == self.reconfigureID else {
      return
    }
    self.reconfigureID = 0
    DisplayManager.shared.configureDisplays()
    DisplayManager.shared.updateArm64AVServices()
    DisplayManager.shared.setupOtherDisplays()
    self.updateMediaKeyTap()
  }

  func checkPermissions(firstAsk: Bool = false) {
    if !MediaKeyTapManager.readPrivileges(prompt: false) {
      MediaKeyTapManager.acquirePrivileges(firstAsk: firstAsk)
    }
  }

  private func promptLaunchAtLoginIfNeeded() {
    guard !prefs.bool(forKey: PrefKey.askedStartAtLogin.rawValue) else {
      return
    }
    prefs.set(true, forKey: PrefKey.askedStartAtLogin.rawValue)
    if #available(macOS 13.0, *) {
      guard SMAppService.mainApp.status != .enabled else {
        return
      }
      NSApp.activate(ignoringOtherApps: true)
      let alert = NSAlert()
      alert.messageText = "Launch MonitorBrightness Automatically?"
      alert.informativeText = "Enable Launch at Login so MonitorBrightness starts automatically after a reboot, crash recovery, or login."
      alert.addButton(withTitle: "Launch at Login")
      alert.addButton(withTitle: "Not Now")
      if alert.runModal() == .alertFirstButtonReturn {
        do {
          try SMAppService.mainApp.register()
          if SMAppService.mainApp.status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
          }
        } catch {
          os_log("Failed to register login item: %{public}@", type: .error, error.localizedDescription)
          SMAppService.openSystemSettingsLoginItems()
        }
      }
    }
  }

  func updateMediaKeyTap() {
    MediaKeyTap.useAlternateBrightnessKeys = true
    self.mediaKeyTap.updateMediaKeyTap()
  }

  private func setupMenu() {
    let menu = NSMenu()
    menu.addItem(withTitle: "Quit", action: #selector(self.quitClicked), keyEquivalent: "q")
    self.statusItem.button?.image = NSImage(named: "status")
    self.statusItem.menu = menu
  }

  private func subscribeEventListeners() {
    DistributedNotificationCenter.default.addObserver(self, selector: #selector(self.displayReconfigured), name: NSNotification.Name(rawValue: kColorSyncDisplayDeviceProfilesNotification.takeRetainedValue() as String), object: nil)
    NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(self.sleepNotification), name: NSWorkspace.screensDidSleepNotification, object: nil)
    NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(self.wakeNotification), name: NSWorkspace.screensDidWakeNotification, object: nil)
    NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(self.sleepNotification), name: NSWorkspace.willSleepNotification, object: nil)
    NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(self.wakeNotification), name: NSWorkspace.didWakeNotification, object: nil)
    _ = DistributedNotificationCenter.default().addObserver(forName: NSNotification.Name(rawValue: NSNotification.Name.accessibilityApi.rawValue), object: nil, queue: nil) { _ in
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
        self.updateMediaKeyTap()
      }
    }
  }

  @objc private func sleepNotification() {
    self.sleepID += 1
    os_log("Sleeping with sleep %{public}@", type: .info, String(self.sleepID))
    self.updateMediaKeyTap()
  }

  @objc private func wakeNotification() {
    if self.sleepID != 0 {
      let dispatchedSleepID = self.sleepID
      DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
        self.soberNow(dispatchedSleepID: dispatchedSleepID)
      }
    }
  }

  private func soberNow(dispatchedSleepID: Int) {
    if self.sleepID == dispatchedSleepID {
      self.sleepID = 0
      if self.reconfigureID != 0 {
        self.configure(dispatchedReconfigureID: self.reconfigureID)
      } else if Arm64DDC.isArm64 {
        DisplayManager.shared.updateArm64AVServices()
      }
      self.updateMediaKeyTap()
    }
  }
}
