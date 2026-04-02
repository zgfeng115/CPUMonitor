import SwiftUI

struct FloatingView: View {
    @ObservedObject private var monitor = CPUMonitor.shared
    @State private var isHovering = false

    var body: some View {
        GeometryReader { geometry in
            let size = min(geometry.size.width, geometry.size.height)
            let digitCount = String(monitor.topProcessCPU).count
            let fontSize = size * (digitCount > 2 ? 0.28 : 0.35)

            ZStack {
                // 内发光层
                Circle()
                    .fill(
                        RadialGradient(
                            gradient: Gradient(colors: [
                                Color.white.opacity(0.2),
                                Color.clear
                            ]),
                            center: .center,
                            startRadius: 0,
                            endRadius: size * 0.5
                        )
                    )

                // 数字 + %
                HStack(alignment: .center, spacing: 1) {
                    Text("\(monitor.topProcessCPU)")
                        .font(.system(size: fontSize, weight: .semibold, design: .rounded))
                        .foregroundColor(.white)
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                    Text("%")
                        .font(.system(size: fontSize * 0.7, weight: .semibold, design: .rounded))
                        .foregroundColor(.white.opacity(0.9))
                        .baselineOffset(fontSize * 0.15)
                }
                .shadow(color: .black.opacity(0.7), radius: 2, x: 0, y: 1)
            }
            .frame(width: size, height: size)
        }
        .onHover { hovering in
            isHovering = hovering
        }
        .onTapGesture(count: 2) {
            NSWorkspace.shared.openApplication(
                at: URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"),
                configuration: NSWorkspace.OpenConfiguration()
            )
        }
        .scaleEffect(isHovering ? 1.05 : 1.0)
        .animation(.spring(response: 0.3), value: isHovering)
    }
}
