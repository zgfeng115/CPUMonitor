import Cocoa
import SwiftUI

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusBarController: StatusBarController?
    var floatingWindowController: FloatingWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        // 使用共享实例
        let cpuMonitor = CPUMonitor.shared

        floatingWindowController = FloatingWindowController()
        statusBarController = StatusBarController(
            cpuMonitor: cpuMonitor,
            floatingWindowController: floatingWindowController!
        )

        cpuMonitor.startMonitoring()
    }
}