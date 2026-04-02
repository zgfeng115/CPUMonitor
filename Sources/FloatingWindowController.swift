import Cocoa
import SwiftUI
import Combine

class FloatingWindowController: NSObject, ObservableObject {
    var window: NSWindow?
    // 新默认大小：45（再缩小20%）
    let defaultSize: CGFloat = 45
    private var colorView: NSView?
    
    private var cancellables = Set<AnyCancellable>()
    private var isHiddenDueToFullscreen = false

    // 边缘吸附
    private var positionCheckTimer: Timer?
    private var lastWindowPosition: NSPoint?
    private let snapDistance: CGFloat = 50.0  // 吸附距离阈值
    
    override init() {
        super.init()
        setupWindow()
        setupFullscreenObserver()
        bindCPUData()
    }
    
    private func setupWindow() {
        // 读取保存的大小，如果没有则使用新默认56
        let savedSize = UserDefaults.standard.double(forKey: "floatingWindowSize")
        let size = savedSize > 0 ? CGFloat(savedSize) : defaultSize
        
        let contentView = NSHostingView(rootView: FloatingView())
        contentView.frame = NSRect(x: 0, y: 0, width: size, height: size)
        
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: size, height: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        
        // 创建容器视图
        let containerView = NSView()
        containerView.wantsLayer = true
        containerView.layer?.cornerRadius = size / 2
        containerView.layer?.masksToBounds = true
        containerView.layer?.borderWidth = 2.0
        containerView.layer?.shadowOpacity = 0.3
        containerView.layer?.shadowRadius = 10
        containerView.layer?.shadowOffset = CGSize(width: 0, height: 4)
        
        // 创建颜色背景视图
        let colorBackground = NSView()
        colorBackground.wantsLayer = true
        colorBackground.layer?.cornerRadius = size / 2
        colorBackground.layer?.masksToBounds = true
        colorBackground.frame = containerView.bounds
        colorBackground.autoresizingMask = [.width, .height]
        
        self.colorView = colorBackground
        containerView.addSubview(colorBackground)
        
        // 添加毛玻璃效果层
        let blurView = NSVisualEffectView()
        blurView.material = .hudWindow
        blurView.state = .active
        blurView.blendingMode = .withinWindow
        blurView.frame = containerView.bounds
        blurView.autoresizingMask = [.width, .height]
        containerView.addSubview(blurView)
        
        // 添加内容
        containerView.addSubview(contentView)
        contentView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            contentView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            contentView.topAnchor.constraint(equalTo: containerView.topAnchor),
            contentView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
        ])
        
        window?.contentView = containerView
        window?.backgroundColor = .clear
        window?.isOpaque = false
        window?.hasShadow = false
        window?.level = .floating
        window?.collectionBehavior = [.canJoinAllSpaces, .stationary]
        window?.isMovableByWindowBackground = true
        
        // 读取保存的位置，如果没有则使用默认位置
        if let savedX = UserDefaults.standard.value(forKey: "floatingWindowX") as? CGFloat,
           let savedY = UserDefaults.standard.value(forKey: "floatingWindowY") as? CGFloat {
            window?.setFrameOrigin(NSPoint(x: savedX, y: savedY))
        } else if let screen = NSScreen.main {
            let x = screen.frame.maxX - size - 20
            let y = screen.frame.maxY - size - 50
            window?.setFrameOrigin(NSPoint(x: x, y: y))
        }
        
        window?.orderFront(nil)

        // 设置右键菜单
        setupContextMenu()

        // 应用透明度设置
        applyOpacity()

        // 初始颜色
        updateAppearance(cpu: 0)

        // 监听透明度变化
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(opacityChanged),
            name: UserDefaults.didChangeNotification,
            object: nil
        )

        // 启动边缘吸附检测
        startEdgeSnapDetection()
    }

    // MARK: - 边缘吸附功能

    private func startEdgeSnapDetection() {
        // 每 0.1 秒检查一次窗口位置
        positionCheckTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            self?.checkAndSnapToEdge()
        }
    }

    private func checkAndSnapToEdge() {
        guard let window = window else { return }

        // 获取窗口所在的屏幕（多屏支持）
        let windowFrame = window.frame
        let screen = getScreenContaining(windowFrame: windowFrame)

        let currentPosition = windowFrame.origin

        // 检查窗口是否停止移动（位置未变化）
        if let lastPos = lastWindowPosition,
           lastPos.equalTo(currentPosition) {
            // 窗口已停止移动，检测是否需要吸附
            NSLog("[EdgeSnap] Window stopped at: x=\(currentPosition.x), y=\(currentPosition.y)")
            NSLog("[EdgeSnap] Screen: \(screen.frame)")
            snapWindowToEdgeIfNeeded(window: window, screen: screen)
        }

        lastWindowPosition = currentPosition
    }

    /// 获取包含窗口的屏幕（多屏支持）
    private func getScreenContaining(windowFrame: NSRect) -> NSScreen {
        // 遍历所有屏幕，找到包含窗口中心点的屏幕
        let center = NSPoint(x: windowFrame.midX, y: windowFrame.midY)

        for screen in NSScreen.screens {
            if screen.frame.contains(center) {
                NSLog("[EdgeSnap] Found screen containing window: \(screen.frame)")
                return screen
            }
        }

        // 如果没有找到，返回鼠标所在的屏幕或主屏
        if let mouseScreen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) {
            NSLog("[EdgeSnap] Using mouse screen: \(mouseScreen.frame)")
            return mouseScreen
        }

        NSLog("[EdgeSnap] Falling back to main screen")
        return NSScreen.main ?? NSScreen.screens.first!
    }

    private func snapWindowToEdgeIfNeeded(window: NSWindow, screen: NSScreen) {
        let frame = window.frame
        let screenFrame = screen.visibleFrame  // 使用可见区域（扣除 Dock 和菜单栏）

        // 计算到四条边的距离
        let distLeft = abs(frame.minX - screenFrame.minX)
        let distRight = abs(frame.maxX - screenFrame.maxX)
        let distBottom = abs(frame.minY - screenFrame.minY)
        let distTop = abs(frame.maxY - screenFrame.maxY)

        // 找出最近的边
        let minDist = min(distLeft, distRight, distBottom, distTop)

        NSLog("[EdgeSnap] Window frame: x=\(frame.minX), y=\(frame.minY), w=\(frame.width), h=\(frame.height)")
        NSLog("[EdgeSnap] Screen visibleFrame: x=\(screenFrame.minX), y=\(screenFrame.minY), w=\(screenFrame.width), h=\(screenFrame.height)")
        NSLog("[EdgeSnap] Distances - Left: \(distLeft), Right: \(distRight), Bottom: \(distBottom), Top: \(distTop)")
        NSLog("[EdgeSnap] Min distance: \(minDist), threshold: \(snapDistance)")

        // 如果最近边距离超过阈值，不吸附
        guard minDist <= snapDistance else {
            NSLog("[EdgeSnap] Distance exceeds threshold, not snapping")
            return
        }

        var newOrigin = frame.origin

        // 只吸附最近的边，只调整对应轴
        if minDist == distLeft {
            newOrigin.x = screenFrame.minX + 5  // 左边缘 + 5px 边距
            NSLog("[EdgeSnap] Snapping to LEFT edge, new x: \(newOrigin.x)")
        } else if minDist == distRight {
            newOrigin.x = screenFrame.maxX - frame.width - 5  // 右边缘 - 5px 边距
            NSLog("[EdgeSnap] Snapping to RIGHT edge, new x: \(newOrigin.x)")
        } else if minDist == distBottom {
            newOrigin.y = screenFrame.minY + 5  // 下边缘 + 5px 边距
            NSLog("[EdgeSnap] Snapping to BOTTOM edge, new y: \(newOrigin.y)")
        } else if minDist == distTop {
            newOrigin.y = screenFrame.maxY - frame.height - 5  // 上边缘 - 5px 边距
            NSLog("[EdgeSnap] Snapping to TOP edge, new y: \(newOrigin.y)")
        }

        // 执行吸附（直接设置位置，无动画）
        window.setFrameOrigin(newOrigin)
        saveWindowPosition(newOrigin)
        NSLog("[EdgeSnap] Snapped to x=\(newOrigin.x), y=\(newOrigin.y)")
    }

    @objc private func opacityChanged() {
        DispatchQueue.main.async {
            self.applyOpacity()
        }
    }

    private func applyOpacity() {
        let opacity = UserDefaults.standard.double(forKey: "windowOpacity")
        let alpha = opacity > 0 ? opacity : 1.0
        window?.alphaValue = CGFloat(alpha)
    }
    
    private func bindCPUData() {
        CPUMonitor.shared.$topProcessCPU
            .receive(on: DispatchQueue.main)
            .sink { [weak self] cpu in
                self?.updateAppearance(cpu: cpu)
            }
            .store(in: &cancellables)
    }
    
    private func updateAppearance(cpu: Int) {
        guard let colorLayer = colorView?.layer,
              let containerLayer = window?.contentView?.layer else { return }
        
        // 读取阈值（80-120，默认80）
        let threshold = UserDefaults.standard.double(forKey: "warningThreshold")
        let warningThreshold = (threshold >= 80 && threshold <= 120) ? Int(threshold) : 80
        let halfThreshold = warningThreshold / 2
        
        if cpu >= warningThreshold {
            // 警告：红色
            colorLayer.backgroundColor = NSColor.systemRed.cgColor
            containerLayer.borderColor = NSColor.systemRed.withAlphaComponent(0.9).cgColor
            containerLayer.shadowColor = NSColor.systemRed.cgColor
            containerLayer.shadowOpacity = 0.6
        } else if cpu >= halfThreshold {
            // 注意：黄色
            colorLayer.backgroundColor = NSColor.systemYellow.cgColor
            containerLayer.borderColor = NSColor.systemYellow.withAlphaComponent(0.8).cgColor
            containerLayer.shadowColor = NSColor.systemYellow.cgColor
            containerLayer.shadowOpacity = 0.5
        } else {
            // 正常：绿色
            colorLayer.backgroundColor = NSColor.systemGreen.cgColor
            containerLayer.borderColor = NSColor.white.withAlphaComponent(0.5).cgColor
            containerLayer.shadowColor = NSColor.black.cgColor
            containerLayer.shadowOpacity = 0.3
        }
    }
    
    private func setupFullscreenObserver() {
        FullscreenDetector.shared.$isAnyAppInFullscreen
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isFullscreen in
                self?.handleFullscreenChange(isFullscreen)
            }
            .store(in: &cancellables)
    }
    
    private func handleFullscreenChange(_ isFullscreen: Bool) {
        guard UserDefaults.standard.bool(forKey: "autoHideOnFullscreen") else { return }
        
        if isFullscreen {
            isHiddenDueToFullscreen = true
            hide()
        } else if isHiddenDueToFullscreen {
            isHiddenDueToFullscreen = false
            show()
        }
    }
    
    func show() {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            let opacity = UserDefaults.standard.double(forKey: "windowOpacity")
            window?.animator().alphaValue = opacity > 0 ? CGFloat(opacity) : 1.0
        }
        window?.orderFront(nil)
    }
    
    func hide() {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            window?.animator().alphaValue = 0
        }
    }

    deinit {
        positionCheckTimer?.invalidate()
    }

    // MARK: - 位置记忆

    private func saveWindowPosition(_ origin: NSPoint) {
        UserDefaults.standard.set(origin.x, forKey: "floatingWindowX")
        UserDefaults.standard.set(origin.y, forKey: "floatingWindowY")
    }

    // MARK: - 右键菜单

    private func setupContextMenu() {
        guard let contentView = window?.contentView else { return }

        // 创建右键菜单
        let menu = NSMenu()

        let settingsItem = NSMenuItem(
            title: "设置...",
            action: #selector(showSettings),
            keyEquivalent: ""
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(NSMenuItem.separator())

        let quitItem = NSMenuItem(
            title: "退出",
            action: #selector(quitApp),
            keyEquivalent: ""
        )
        quitItem.target = self
        menu.addItem(quitItem)

        // 设置菜单
        contentView.menu = menu
    }

    @objc private func showSettings() {
        // 发送通知让 StatusBarController 打开设置窗口，附带悬浮窗位置信息
        let windowFrame = window?.frame
        NotificationCenter.default.post(
            name: Notification.Name("ShowSettingsWindow"),
            object: windowFrame
        )
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
    
    func setWindowSize(_ size: CGFloat) {
        guard let window = window,
              let containerView = window.contentView else { return }
        
        UserDefaults.standard.set(size, forKey: "floatingWindowSize")
        
        let currentFrame = window.frame
        let centerX = currentFrame.midX
        let centerY = currentFrame.midY
        
        let newFrame = NSRect(
            x: centerX - size / 2,
            y: centerY - size / 2,
            width: size,
            height: size
        )
        
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            window.animator().setFrame(newFrame, display: true)
        }
        
        containerView.layer?.cornerRadius = size / 2
        colorView?.layer?.cornerRadius = size / 2
        
        for subview in containerView.subviews {
            if let blur = subview as? NSVisualEffectView {
                blur.frame = containerView.bounds
            }
        }
        
        if let contentView = containerView.subviews.last {
            contentView.frame = NSRect(x: 0, y: 0, width: size, height: size)
        }
    }
}
