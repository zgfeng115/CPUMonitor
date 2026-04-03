import Foundation
import Combine

// Use top command for real-time CPU monitoring (consistent with Activity Monitor)
class CPUMonitor: ObservableObject {
    static let shared = CPUMonitor()

    @Published var topProcessCPU: Int = 0
    @Published var topProcessName: String = ""

    private var timer: Timer?
    
    // Debug logging control
    private var isDebugLoggingEnabled: Bool {
        return UserDefaults.standard.bool(forKey: "debugLoggingEnabled")
    }

    func startMonitoring() {
        timer?.invalidate()
        // Timer on main thread
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            // First update
            self.updateCPU()
            // Then schedule timer (3 second interval to allow top -l 2 to complete)
            self.timer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
                self?.updateCPU()
            }
        }
    }

    func stopMonitoring() {
        timer?.invalidate()
        timer = nil
    }

    private func log(_ message: String) {
        if isDebugLoggingEnabled {
            NSLog("[CPU] \(message)")
        }
    }

    private func updateCPU() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let result = self?.runTop() else { return }

            // Parse top output: find the second "PID" header and get data after it
            // top -l 2 outputs two samples - we use the second for accurate readings
            let lines = result.components(separatedBy: "\n")
            var pidHeaderCount = 0
            var dataLine: String?

            for line in lines {
                // Check for PID header (top uses "PID" as column header)
                if line.hasPrefix("PID") && (line.contains("COMMAND") || line.contains("CPU")) {
                    pidHeaderCount += 1
                    continue
                }
                if pidHeaderCount == 2 && !line.isEmpty && !line.hasPrefix("-") {
                    // Second sample's first data line - this is the top CPU process
                    dataLine = line
                    break
                }
            }

            guard let line = dataLine else { return }

            // Parse: "PID COMMAND %CPU" - parts are space-separated
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            guard parts.count >= 3 else { return }

            // CPU value is the last column
            guard let cpu = Double(parts[parts.count - 1]) else { return }

            // Process name is all parts except first (PID) and last (CPU%)
            let nameParts = parts[1..<(parts.count - 1)]
            let name = nameParts.joined(separator: " ")

            DispatchQueue.main.async {
                self?.topProcessCPU = min(Int(cpu), 999)
                self?.topProcessName = name
            }
        }
    }

    private func runTop() -> String {
        let task = Process()
        task.launchPath = "/usr/bin/top"
        // -l 2: sample twice (first for warmup, second for accurate reading)
        // -n 30: show top 30 processes
        // -o cpu: sort by CPU
        // -stats pid,command,cpu: only show these columns
        task.arguments = ["-l", "2", "-n", "30", "-o", "cpu", "-stats", "pid,command,cpu"]

        let pipe = Pipe()
        task.standardOutput = pipe

        do {
            try task.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            task.waitUntilExit()
            guard let output = String(data: data, encoding: .utf8) else { return "" }
            return output
        } catch {
            return ""
        }
    }
}
