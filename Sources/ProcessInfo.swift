import Foundation

struct ProcessInfo: Identifiable {
    let id = UUID()
    let pid: Int
    let name: String
    let cpuUsage: Double
}