import Cocoa
import Combine

class FullscreenDetector: ObservableObject {
    static let shared = FullscreenDetector()

    @Published var isAnyAppInFullscreen: Bool = false

    private var workspaceObserver: NSObjectProtocol?
    private var timer: Timer?

    private init() {
        startMonitoring()
    }

    func startMonitoring() {
        // 监听应用激活事件
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.checkFullscreenState()
        }

        // 定时检查（保险机制）
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.checkFullscreenState()
        }

        checkFullscreenState() // 立即检查一次
    }

    func stopMonitoring() {
        if let observer = workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        timer?.invalidate()
    }

    private func checkFullscreenState() {
        guard let windowList = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return
        }

        var foundFullscreen = false

        for window in windowList {
            // 检查窗口是否全屏
            if let bounds = window[kCGWindowBounds as String] as? [String: CGFloat],
               let layer = window[kCGWindowLayer as String] as? Int,
               layer == 0 {

                let width = bounds["Width"] ?? 0
                let height = bounds["Height"] ?? 0

                // 如果窗口尺寸接近整个屏幕，认为是全屏
                if let screen = NSScreen.main {
                    let screenFrame = screen.frame
                    if abs(width - screenFrame.width) < 10 && abs(height - screenFrame.height) < 10 {
                        foundFullscreen = true
                        break
                    }
                }
            }
        }

        DispatchQueue.main.async {
            self.isAnyAppInFullscreen = foundFullscreen
        }
    }
}