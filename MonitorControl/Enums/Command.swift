//  Copyright © MonitorControl. @JoniVR, @theOneyouseek, @waydabber and others

enum Command: UInt8 {
  case none = 0
  case luminance = 0x10

  static let brightness = luminance
}
