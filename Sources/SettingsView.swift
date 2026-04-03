import SwiftUI

struct SettingsView: View {
    @AppStorage("checkInterval") private var checkInterval: Double = 3.0
    // 阈值范围：80-120，默认80
    @AppStorage("warningThreshold") private var warningThreshold: Double = 80.0
    @AppStorage("windowOpacity") private var windowOpacity: Double = 1.0
    @AppStorage("autoHideOnFullscreen") private var autoHideOnFullscreen: Bool = true
    @AppStorage("debugLoggingEnabled") private var debugLoggingEnabled: Bool = false

    // App version info
    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    var body: some View {
        Form {
            Section("监控设置 / Monitoring") {
                VStack(alignment: .leading) {
                    Text("检查频率 / Check Interval: \(String(format: "%.1f", checkInterval))s")
                    Slider(value: $checkInterval, in: 1...10, step: 0.5)
                }

                VStack(alignment: .leading) {
                    Text("警告阈值 / Warning Threshold: \(Int(warningThreshold))%")
                    Text("范围 / Range: 80% - 120%")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Slider(value: $warningThreshold, in: 80...120, step: 5)
                }
                
                // 显示当前阈值对应的状态范围
                VStack(alignment: .leading, spacing: 4) {
                    Text("状态划分 / Status Levels:")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    HStack {
                        Circle().fill(Color.green).frame(width: 8, height: 8)
                        Text("正常 / Normal: \u003c \(Int(warningThreshold / 2))%")
                            .font(.caption)
                    }
                    HStack {
                        Circle().fill(Color.yellow).frame(width: 8, height: 8)
                        Text("注意 / Warning: \(Int(warningThreshold / 2))% - \(Int(warningThreshold))%")
                            .font(.caption)
                    }
                    HStack {
                        Circle().fill(Color.red).frame(width: 8, height: 8)
                        Text("警告 / Critical: \u003e \(Int(warningThreshold))%")
                            .font(.caption)
                    }
                }
                .padding(.top, 4)
            }

            Section("外观 / Appearance") {
                VStack(alignment: .leading) {
                    Text("窗口透明度 / Opacity: \(Int(windowOpacity * 100))%")
                    Slider(value: $windowOpacity, in: 0.5...1.0, step: 0.05)
                }
            }

            Section("行为 / Behavior") {
                Toggle("全屏时自动隐藏 / Auto-hide on Fullscreen", isOn: $autoHideOnFullscreen)
            }

            Section("调试 / Debug") {
                Toggle("启用调试日志 / Enable Debug Logging", isOn: $debugLoggingEnabled)
                
                if debugLoggingEnabled {
                    Text("日志可在 Console.app 中查看过滤 \"CPUMonitor\"")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Section("关于 / About") {
                HStack {
                    Text("版本 / Version")
                    Spacer()
                    Text(appVersion)
                        .foregroundColor(.secondary)
                }
                
                Text("CPU Monitor - 实时监控系统最高 CPU 占用进程")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding()
        .frame(width: 320)
    }
}
