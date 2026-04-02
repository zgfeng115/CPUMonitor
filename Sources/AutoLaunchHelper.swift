import Foundation
import ServiceManagement
import os.log

struct AutoLaunchHelper {
    private static let bundleIdentifier = "com.yourcompany.CPUMonitor"
    
    static func isEnabled() -> Bool {
        // 检查启动项是否已注册
        guard let jobs = SMCopyAllJobDictionaries(kSMDomainUserLaunchd).takeRetainedValue() as? [[String: Any]] else {
            return false
        }
        
        for job in jobs {
            if let label = job["Label"] as? String,
               label == bundleIdentifier,
               let onDemand = job["OnDemand"] as? Bool {
                return onDemand
            }
        }
        
        // 备选：检查 UserDefaults
        return UserDefaults.standard.bool(forKey: "autoLaunchEnabled")
    }
    
    static func setEnabled(_ enabled: Bool) {
        // 使用 SMLoginItemSetEnabled 设置启动项
        let identifier = bundleIdentifier as CFString
        
        if SMLoginItemSetEnabled(identifier, enabled) {
            UserDefaults.standard.set(enabled, forKey: "autoLaunchEnabled")
            os_log("Auto-launch %@", log: .default, type: .info, enabled ? "enabled" : "disabled")
        } else {
            // 如果 SMLoginItemSetEnabled 失败，使用备选方案
            // 保存到 UserDefaults，下次启动时检查
            UserDefaults.standard.set(enabled, forKey: "autoLaunchEnabled")
            
            // 创建/删除启动代理 plist
            if enabled {
                createLaunchAgent()
            } else {
                removeLaunchAgent()
            }
        }
    }
    
    private static func createLaunchAgent() {
        let plistPath = "\(NSHomeDirectory())/Library/LaunchAgents/\(bundleIdentifier).plist"
        
        let plist: [String: Any] = [
            "Label": bundleIdentifier,
            "ProgramArguments": ["/Applications/CPUMonitor.app/Contents/MacOS/CPUMonitor"],
            "RunAtLoad": true,
            "KeepAlive": false
        ]
        
        do {
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            try data.write(to: URL(fileURLWithPath: plistPath))
        } catch {
            os_log("Failed to create launch agent: %@", log: .default, type: .error, error.localizedDescription)
        }
    }
    
    private static func removeLaunchAgent() {
        let plistPath = "\(NSHomeDirectory())/Library/LaunchAgents/\(bundleIdentifier).plist"
        try? FileManager.default.removeItem(atPath: plistPath)
    }
}
