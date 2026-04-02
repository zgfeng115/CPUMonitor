import Foundation
import Combine

class CPUMonitor: ObservableObject {
    static let shared = CPUMonitor()

    @Published var topProcessCPU: Int = 0
    @Published var topProcessName: String = ""

    private var timer: Timer?

    func startMonitoring() {
        timer?.invalidate()
        updateCPU()
        // Timer must be created on main thread
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.timer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
                self?.updateCPU()
            }
        }
    }

    func stopMonitoring() {
        timer?.invalidate()
        timer = nil
    }

    private func updateCPU() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            let result = self.runPS()
            guard let line = result.components(separatedBy: "\n").dropFirst().first else { return }

            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            guard parts.count >= 2,
                  let cpu = Double(parts[0]) else { return }

            let name = parts[1...].joined(separator: " ")
                .components(separatedBy: "/").last ?? String(parts[1])

            DispatchQueue.main.async {
                self.topProcessCPU = Int(cpu)
                self.topProcessName = name
            }
        }
    }

    private func runPS() -> String {
        let task = Process()
        task.launchPath = "/bin/ps"
        task.arguments = ["-A", "-o", "%cpu,comm", "-r"]

        let pipe = Pipe()
        task.standardOutput = pipe

        do {
            try task.run()
            // Read data first, then wait for exit (fix deadlock)
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            task.waitUntilExit()
            guard let output = String(data: data, encoding: .utf8) else { return "" }
            return output
        } catch {
            return ""
        }
    }
}
