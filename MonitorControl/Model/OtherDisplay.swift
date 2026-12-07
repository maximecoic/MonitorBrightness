//  Copyright © MonitorControl. @JoniVR, @theOneyouseek, @waydabber and others

import Cocoa
import IOKit

class OtherDisplay: Display {
  var ddc: IntelDDC?
  var arm64ddc: Bool = false
  var arm64avService: IOAVService?
  var isDiscouraged: Bool = false
  let writeDDCQueue = DispatchQueue(label: "Local write DDC queue")
  var writeDDCNextValue: UInt16?
  var writeDDCLastSavedValue: UInt16?

  var supportsDDC: Bool {
    (self.arm64ddc || self.ddc != nil) && !self.isVirtual && !self.isDummy
  }

  override init(_ identifier: CGDirectDisplayID, name: String, vendorNumber: UInt32?, modelNumber: UInt32?, serialNumber: UInt32?, isVirtual: Bool = false, isDummy: Bool = false) {
    super.init(identifier, name: name, vendorNumber: vendorNumber, modelNumber: modelNumber, serialNumber: serialNumber, isVirtual: isVirtual, isDummy: isDummy)
    if !isVirtual, !Arm64DDC.isArm64 {
      self.ddc = IntelDDC(for: identifier)
    }
  }

  func setupBrightness() {
    guard self.supportsDDC else {
      return
    }
    if let ddcValues = self.readDDCBrightness(tries: 2) {
      let maxDDC = min(Int(ddcValues.max), DDC_MAX_DETECT_LIMIT)
      self.savePref(maxDDC > 0 ? maxDDC : DDC_MAX_DETECT_LIMIT, key: .maxDDC, for: .brightness)
      let currentValue = self.convDDCToValue(from: ddcValues.current)
      self.savePref(currentValue, for: .brightness)
    } else {
      if !self.prefExists(key: .maxDDC, for: .brightness) || self.readPrefAsInt(key: .maxDDC, for: .brightness) <= 0 {
        self.savePref(DDC_MAX_DETECT_LIMIT, key: .maxDDC, for: .brightness)
      }
      if !self.prefExists(for: .brightness) {
        self.savePref(Float(1), for: .brightness)
      }
    }
  }

  override func stepBrightness(isUp: Bool, isSmallIncrement: Bool) {
    guard self.supportsDDC else {
      return
    }
    let currentValue = self.getBrightness()
    let osdValue = self.calcNewValue(currentValue: currentValue, isUp: isUp, isSmallIncrement: isSmallIncrement)
    if osdValue != currentValue || !self.prefExists(for: .brightness) {
      _ = self.setBrightness(osdValue)
    }
    OSDUtils.showOsd(displayID: self.identifier, command: .brightness, value: osdValue, roundChiclet: !isSmallIncrement)
  }

  override func setBrightness(_ to: Float) -> Bool {
    guard self.supportsDDC else {
      return false
    }
    let value = max(min(to, 1), 0)
    self.writeDDCBrightness(value: self.convValueToDDC(from: value))
    self.savePref(value, for: .brightness)
    return true
  }

  override func getBrightness() -> Float {
    self.prefExists(for: .brightness) ? self.readPrefAsFloat(for: .brightness) : 1
  }

  func writeDDCBrightness(value: UInt16) {
    guard app.sleepID == 0, app.reconfigureID == 0, self.supportsDDC else {
      return
    }
    self.writeDDCQueue.async(flags: .barrier) {
      self.writeDDCNextValue = value
    }
    DisplayManager.shared.globalDDCQueue.async(flags: .barrier) {
      self.asyncPerformWriteDDCBrightness()
    }
  }

  private func asyncPerformWriteDDCBrightness() {
    var value: UInt16?
    var lastValue: UInt16?
    self.writeDDCQueue.sync {
      value = self.writeDDCNextValue
      lastValue = self.writeDDCLastSavedValue
    }
    guard let nextValue = value, nextValue != lastValue else {
      return
    }
    self.writeDDCQueue.async(flags: .barrier) {
      self.writeDDCLastSavedValue = nextValue
    }
    let controlCode = Command.brightness.rawValue
    if Arm64DDC.isArm64 {
      if self.arm64ddc {
        _ = Arm64DDC.write(service: self.arm64avService, command: controlCode, value: nextValue)
      }
    } else {
      _ = self.ddc?.write(command: controlCode, value: nextValue, errorRecoveryWaitTime: 2000) ?? false
    }
  }

  func readDDCBrightness(tries: UInt) -> (current: UInt16, max: UInt16)? {
    guard app.sleepID == 0, app.reconfigureID == 0, self.supportsDDC else {
      return nil
    }
    var values: (UInt16, UInt16)?
    let controlCode = Command.brightness.rawValue
    if Arm64DDC.isArm64 {
      guard self.arm64ddc else {
        return nil
      }
      DisplayManager.shared.globalDDCQueue.sync {
        values = Arm64DDC.read(service: self.arm64avService, command: controlCode, numOfRetryAttemps: UInt8(min(tries, 255)))
      }
    } else {
      DisplayManager.shared.globalDDCQueue.sync {
        values = self.ddc?.read(command: controlCode, tries: tries, minReplyDelay: nil)
      }
    }
    return values
  }

  func calcNewValue(currentValue: Float, isUp: Bool, isSmallIncrement: Bool) -> Float {
    let nextValue: Float
    if isSmallIncrement {
      nextValue = currentValue + (isUp ? 0.01 : -0.01)
    } else {
      let osdChicletFromValue = OSDUtils.chiclet(fromValue: currentValue, maxValue: 1)
      let distance = OSDUtils.getDistance(fromNearestChiclet: osdChicletFromValue)
      var nextFilledChiclet = isUp ? ceil(osdChicletFromValue) : floor(osdChicletFromValue)
      let distanceThreshold: Float = 0.25
      if distance == 0 {
        nextFilledChiclet += (isUp ? 1 : -1)
      } else if !isUp, distance < distanceThreshold {
        nextFilledChiclet -= 1
      } else if isUp, distance > (1 - distanceThreshold) {
        nextFilledChiclet += 1
      }
      nextValue = OSDUtils.value(fromChiclet: nextFilledChiclet, maxValue: 1)
    }
    return max(0, min(1, nextValue))
  }

  func convValueToDDC(from: Float) -> UInt16 {
    let maxDDCValue = Float(max(1, self.readPrefAsInt(key: .maxDDC, for: .brightness)))
    let clamped = max(min(from, 1), 0)
    return UInt16(min(max((maxDDCValue * clamped).rounded(), 0), maxDDCValue))
  }

  func convDDCToValue(from: UInt16) -> Float {
    let maxDDCValue = Float(max(1, self.readPrefAsInt(key: .maxDDC, for: .brightness)))
    let value = min(Float(from), maxDDCValue) / maxDDCValue
    return max(min(value, 1), 0)
  }
}
