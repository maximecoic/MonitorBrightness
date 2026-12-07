//  Copyright © MonitorControl. @JoniVR, @theOneyouseek, @waydabber and others

import Cocoa
import CoreGraphics
import os.log

class DisplayManager {
  static let shared = DisplayManager()

  var displays: [Display] = []
  let globalDDCQueue = DispatchQueue(label: "Global DDC queue")

  func configureDisplays() {
    self.displays = []
    var onlineDisplayIDs = [CGDirectDisplayID](repeating: 0, count: 16)
    var displayCount: UInt32 = 0
    guard CGGetOnlineDisplayList(16, &onlineDisplayIDs, &displayCount) == .success else {
      os_log("Unable to get display list.", type: .info)
      return
    }
    for onlineDisplayID in onlineDisplayIDs where onlineDisplayID != 0 {
      let name = DisplayManager.getDisplayNameByID(displayID: onlineDisplayID)
      let vendorNumber = CGDisplayVendorNumber(onlineDisplayID)
      let modelNumber = CGDisplayModelNumber(onlineDisplayID)
      let serialNumber = CGDisplaySerialNumber(onlineDisplayID)
      let isDummy = DisplayManager.isDummy(displayID: onlineDisplayID)
      let isVirtual = DisplayManager.isVirtual(displayID: onlineDisplayID)
      if DisplayManager.isAppleDisplay(displayID: onlineDisplayID) {
        let appleDisplay = AppleDisplay(onlineDisplayID, name: name, vendorNumber: vendorNumber, modelNumber: modelNumber, serialNumber: serialNumber, isVirtual: isVirtual, isDummy: isDummy)
        self.displays.append(appleDisplay)
      } else {
        let otherDisplay = OtherDisplay(onlineDisplayID, name: name, vendorNumber: vendorNumber, modelNumber: modelNumber, serialNumber: serialNumber, isVirtual: isVirtual, isDummy: isDummy)
        self.displays.append(otherDisplay)
      }
    }
  }

  func updateArm64AVServices() {
    guard Arm64DDC.isArm64 else {
      return
    }
    let displayIDs = self.getOtherDisplays().map(\.identifier)
    for serviceMatch in Arm64DDC.getServiceMatches(displayIDs: displayIDs) {
      for otherDisplay in self.getOtherDisplays() where otherDisplay.identifier == serviceMatch.displayID && serviceMatch.service != nil {
        otherDisplay.arm64avService = serviceMatch.service
        if serviceMatch.discouraged {
          otherDisplay.isDiscouraged = true
        } else if serviceMatch.dummy {
          otherDisplay.isDiscouraged = true
          otherDisplay.isDummy = true
        } else {
          otherDisplay.arm64ddc = true
        }
      }
    }
  }

  func setupOtherDisplays() {
    for otherDisplay in self.getOtherDisplays() {
      otherDisplay.setupBrightness()
    }
  }

  func getAllDisplays() -> [Display] {
    self.displays
  }

  func getOtherDisplays() -> [OtherDisplay] {
    self.displays.compactMap { $0 as? OtherDisplay }
  }

  func getCurrentDisplay() -> Display? {
    let mouseLocation = NSEvent.mouseLocation
    if let screenWithMouse = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) }) {
      return self.displays.first { $0.identifier == screenWithMouse.displayID }
    }
    return nil
  }

  func getAffectedDisplays() -> [Display] {
    guard let currentDisplay = self.getCurrentDisplay() else {
      return []
    }
    var affectedDisplays = [currentDisplay]
    if CGDisplayIsInHWMirrorSet(currentDisplay.identifier) != 0 || CGDisplayIsInMirrorSet(currentDisplay.identifier) != 0,
       CGDisplayMirrorsDisplay(currentDisplay.identifier) == 0
    {
      for display in self.displays where CGDisplayMirrorsDisplay(display.identifier) == currentDisplay.identifier {
        affectedDisplays.append(display)
      }
    }
    return affectedDisplays
  }

  static func isDummy(displayID: CGDirectDisplayID) -> Bool {
    let vendorNumber = CGDisplayVendorNumber(displayID)
    let rawName = DisplayManager.getDisplayRawNameByID(displayID: displayID)
    return rawName.lowercased().contains("dummy") || (self.isVirtual(displayID: displayID) && vendorNumber == UInt32(0xF0F0))
  }

  static func isVirtual(displayID: CGDirectDisplayID) -> Bool {
    if #available(macOS 11.0, *),
       let dictionary = CoreDisplay_DisplayCreateInfoDictionary(displayID)?.takeRetainedValue() as NSDictionary?
    {
      let isVirtualDevice = dictionary["kCGDisplayIsVirtualDevice"] as? Bool
      let displayIsAirplay = dictionary["kCGDisplayIsAirPlay"] as? Bool
      return isVirtualDevice ?? displayIsAirplay ?? false
    }
    return false
  }

  static func isAppleDisplay(displayID: CGDirectDisplayID) -> Bool {
    if #available(macOS 15.0, *) {
      if CGDisplayVendorNumber(displayID) != 1552, CGSIsHDRSupported(displayID), CGSIsHDREnabled(displayID) {
        return CGDisplayIsBuiltin(displayID) != 0
      }
    }
    var brightness: Float = -1
    let ret = DisplayServicesGetBrightness(displayID, &brightness)
    if ret == 0, brightness >= 0 {
      return true
    }
    return CGDisplayIsBuiltin(displayID) != 0
  }

  static func getByDisplayID(displayID: CGDirectDisplayID) -> NSScreen? {
    NSScreen.screens.first { $0.displayID == displayID }
  }

  static func getDisplayRawNameByID(displayID: CGDirectDisplayID) -> String {
    if #available(macOS 11.0, *),
       let dictionary = CoreDisplay_DisplayCreateInfoDictionary(displayID)?.takeRetainedValue() as NSDictionary?,
       let nameList = dictionary["DisplayProductName"] as? [String: String],
       let name = nameList["en_US"] ?? nameList.first?.value
    {
      return name
    }
    if let screen = getByDisplayID(displayID: displayID) {
      return screen.displayName ?? ""
    }
    return ""
  }

  static func getDisplayNameByID(displayID: CGDirectDisplayID) -> String {
    let defaultName = "Unknown"
    if #available(macOS 11.0, *),
       let dictionary = CoreDisplay_DisplayCreateInfoDictionary(displayID)?.takeRetainedValue() as NSDictionary?,
       let nameList = dictionary["DisplayProductName"] as? [String: String],
       var name = nameList[Locale.current.identifier] ?? nameList["en_US"] ?? nameList.first?.value
    {
      if CGDisplayIsInHWMirrorSet(displayID) != 0 || CGDisplayIsInMirrorSet(displayID) != 0 {
        let mirroredDisplayID = CGDisplayMirrorsDisplay(displayID)
        if mirroredDisplayID != 0,
           let mirroredDict = CoreDisplay_DisplayCreateInfoDictionary(mirroredDisplayID)?.takeRetainedValue() as NSDictionary?,
           let mirroredNameList = mirroredDict["DisplayProductName"] as? [String: String],
           let mirroredName = mirroredNameList[Locale.current.identifier] ?? mirroredNameList["en_US"] ?? mirroredNameList.first?.value
        {
          name.append(" | " + mirroredName)
        }
      }
      return name
    }
    if let screen = getByDisplayID(displayID: displayID) {
      return screen.localizedName
    }
    return defaultName
  }
}
