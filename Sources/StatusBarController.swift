import Cocoa
import SwiftUI
import Combine

@MainActor
class StatusBarController: NSObject {
    private var statusItem: NSStatusItem
    private var cpuMonitor: CPUMonitor
    private var floatingWindowController: FloatingWindowController
    private var settingsWindow: NSWindow?
    private var isFloatingWindowVisible = true

    init(cpuMonitor: CPUMonitor, floatingWindowController: FloatingWindowController) {
        self.cpuMonitor = cpuMonitor
        self.floatingWindowController = floatingWindowController
        // 使用图标模式
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        super.init()
        setupStatusBar()
    }

    private func setupStatusBar() {
        guard let button = statusItem.button else { return }
        
        // 使用自定义图标（模板模式，自动适应深浅色主题）
        if let iconPath = Bundle.main.path(forResource: "MenuIcon", ofType: "png"),
           let image = NSImage(contentsOfFile: iconPath) {
            image.isTemplate = true  // 模板模式，系统自动反色
            image.size = NSSize(width: 18, height: 18)
            button.image = image
            button.contentTintColor = nil  // 让系统自动控制颜色
        }
        button.title = ""  // 不显示文字

        let menu = NSMenu()

        let toggleItem = NSMenuItem(
            title: "显示悬浮窗",
            action: #selector(toggleFloatingWindow(_:)),
            keyEquivalent: ""
        )
        toggleItem.target = self
        toggleItem.state = .on
        menu.addItem(toggleItem)

        let autoLaunchItem = NSMenuItem(
            title: "开机自启",
            action: #selector(toggleAutoLaunch(_:)),
            keyEquivalent: ""
        )
        autoLaunchItem.target = self
        autoLaunchItem.state = AutoLaunchHelper.isEnabled() ? .on : .off
        menu.addItem(autoLaunchItem)

        menu.addItem(NSMenuItem.separator())

        // 标记当前选择的尺寸（新大小：36/45/56，再缩小20%）
        let currentSize = UserDefaults.standard.double(forKey: "floatingWindowSize")
        let sizeMenu = NSMenu(title: "尺寸")
        // 新尺寸：再缩小20%
        let sizes = [("小", 36.0), ("中", 45.0), ("大", 56.0)]
        for (name, size) in sizes {
            let item = NSMenuItem(title: name, action: #selector(setWindowSize(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = size
            // 标记当前选中的（默认45）
            if (currentSize == 0 && size == 45) || abs(currentSize - size) < 3 {
                item.state = .on
            }
            sizeMenu.addItem(item)
        }
        let sizeItem = NSMenuItem(title: "尺寸", action: nil, keyEquivalent: "")
        sizeItem.submenu = sizeMenu
        menu.addItem(sizeItem)

        menu.addItem(NSMenuItem.separator())

        let settingsItem = NSMenuItem(
            title: "设置...",
            action: #selector(openSettings),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(NSMenuItem.separator())

        let quitItem = NSMenuItem(
            title: "退出",
            action: #selector(quit),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu

        // 绑定CPU数据更新 - 只更新图标颜色
        Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.updateStatusBarIcon()
        }

        // 监听来自悬浮窗右键菜单的设置通知
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(showSettingsFromNotification),
            name: Notification.Name("ShowSettingsWindow"),
            object: nil
        )
    }

    @objc private func showSettingsFromNotification(_ notification: Notification) {
        // 检查是否从悬浮窗触发（附带窗口位置）
        if let floatingFrame = notification.object as? NSRect {
            openSettingsNear(floatingWindowFrame: floatingFrame)
        } else {
            openSettings(NSMenuItem())
        }
    }

    private func updateStatusBarIcon() {
        // 始终使用白色图标，不随CPU状态变化颜色
        // 深色模式下 Template 图标自动显示为白色
        // 如需根据CPU状态变色，可在此修改
    }

    @objc private func toggleFloatingWindow(_ sender: NSMenuItem) {
        isFloatingWindowVisible.toggle()
        sender.state = isFloatingWindowVisible ? .on : .off

        if isFloatingWindowVisible {
            floatingWindowController.show()
        } else {
            floatingWindowController.hide()
        }
    }

    @objc private func toggleAutoLaunch(_ sender: NSMenuItem) {
        let newState = !AutoLaunchHelper.isEnabled()
        AutoLaunchHelper.setEnabled(newState)
        sender.state = newState ? .on : .off
    }

    @objc private func setWindowSize(_ sender: NSMenuItem) {
        guard let size = sender.representedObject as? CGFloat else { return }
        floatingWindowController.setWindowSize(size)

        // 更新菜单勾选状态
        if let menu = sender.menu {
            for item in menu.items {
                item.state = .off
            }
        }
        sender.state = .on
    }

    @objc private func openSettings(_ sender: NSMenuItem) {
        sender.menu?.cancelTracking()
        createSettingsWindowIfNeeded()

        // 从菜单栏打开，显示在菜单栏按钮旁边
        if let button = statusItem.button {
            let buttonRect = button.convert(button.bounds, to: nil)
            let buttonOriginInScreen = button.window?.convertToScreen(buttonRect) ?? buttonRect

            let screen = button.window?.screen ?? NSScreen.main!
            let windowWidth: CGFloat = 320
            let windowHeight: CGFloat = 280

            var x = buttonOriginInScreen.midX - windowWidth / 2
            let y = buttonOriginInScreen.minY - windowHeight - 5

            x = max(screen.frame.minX + 10, min(x, screen.frame.maxX - windowWidth - 10))

            settingsWindow?.setFrameOrigin(NSPoint(x: x, y: y))
        }

        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func openSettingsNear(floatingWindowFrame: NSRect) {
        createSettingsWindowIfNeeded()

        // 从悬浮窗打开，显示在悬浮窗旁边
        let windowWidth: CGFloat = 320
        let windowHeight: CGFloat = 280

        // 找到悬浮窗所在的屏幕
        let screen = getScreenFor(floatingWindowFrame: floatingWindowFrame)
        let screenFrame = screen.visibleFrame

        // 默认显示在悬浮窗左侧
        var x = floatingWindowFrame.minX - windowWidth - 10
        var y = floatingWindowFrame.midY - windowHeight / 2

        // 如果左侧空间不足，显示在右侧
        if x < screenFrame.minX + 10 {
            x = floatingWindowFrame.maxX + 10
        }

        // 确保不超出屏幕边界
        x = max(screenFrame.minX + 10, min(x, screenFrame.maxX - windowWidth - 10))
        y = max(screenFrame.minY + 10, min(y, screenFrame.maxY - windowHeight - 10))

        settingsWindow?.setFrameOrigin(NSPoint(x: x, y: y))
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func createSettingsWindowIfNeeded() {
        if settingsWindow == nil {
            let contentView = SettingsView()
            settingsWindow = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 320, height: 280),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            settingsWindow?.title = "CPU Monitor 设置"
            settingsWindow?.contentView = NSHostingView(rootView: contentView)
            settingsWindow?.isReleasedWhenClosed = false
            settingsWindow?.delegate = self
        }
    }

    private func getScreenFor(floatingWindowFrame: NSRect) -> NSScreen {
        let center = NSPoint(x: floatingWindowFrame.midX, y: floatingWindowFrame.midY)
        for screen in NSScreen.screens {
            if screen.frame.contains(center) {
                return screen
            }
        }
        return NSScreen.main ?? NSScreen.screens.first!
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

extension StatusBarController: NSWindowDelegate {
    func windowDidResignKey(_ notification: Notification) {
        if let window = notification.object as? NSWindow, window == settingsWindow {
            window.close()
        }
    }
}
