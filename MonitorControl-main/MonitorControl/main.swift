//  Copyright © MonitorControl. @JoniVR, @theOneyouseek, @waydabber and others

import Cocoa
import Foundation

let DDC_MAX_DETECT_LIMIT: Int = 100

var app: AppDelegate!
let prefs = UserDefaults.standard

autoreleasepool {
  let mc = NSApplication.shared
  let mcDelegate = AppDelegate()
  mc.delegate = mcDelegate
  mc.run()
}
