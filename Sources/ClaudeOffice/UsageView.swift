import SwiftUI

struct UsageView: View {
    let usage: Usage
    @Environment(\.colorScheme) private var scheme

    // only claude code updates the numbers, so say when they might be behind
    private static let stale: TimeInterval = 600
    private static let nearlyOut = 90.0

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let windows = usage.current(at: context.date)
            let age = context.date.timeIntervalSince(usage.savedAt)
            if !windows.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
                        ForEach(windows, id: \.name) { name, window in
                            GridRow {
                                Text(name)
                                bar(window.used)
                                Text("\(Int(window.used.rounded()))%")
                                    .foregroundStyle(window.used >= Self.nearlyOut ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
                                    .gridColumnAlignment(.trailing)
                                Text(window.resets(from: context.date)).foregroundStyle(.secondary)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    if age >= Self.stale {
                        Text("Updated \(Office.length(age)) ago").foregroundStyle(.secondary)
                    }
                }
                .font(.caption)
                .monospacedDigit()
                .padding(.horizontal, 12)
                .padding(.top, 10)
            }
        }
    }

    private func bar(_ used: Double) -> some View {
        let colour = used >= Self.nearlyOut ? Color.red : Color(cgColor: .hex(scheme == .dark ? 0xDC7F60 : 0xCD6A49))
        return GeometryReader { space in
            Capsule().fill(.quaternary)
            Capsule().fill(colour).frame(width: space.size.width * min(max(used / 100, 0), 1))
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}
