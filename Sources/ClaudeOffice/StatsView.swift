import Charts
import SwiftUI

struct StatsView: View {
    let sessions: [SavedSession]
    @State private var range = StatsRange.month
    @State private var day: ActivityCalendar.Day?
    @State private var hour: Int?
    @Environment(\.colorScheme) private var scheme

    private static let square: CGFloat = 14
    private static let mostProjects = 8

    // terracotta, 1 hue from faint to strong. dark mode has its own steps
    private var ramp: [Color] {
        let steps: [UInt32] = scheme == .dark
            ? [0x7A3925, 0xA8523A, 0xDC7F60, 0xF6BDA6] : [0xE39A7C, 0xCD6A49, 0xA34C30, 0x6F2F1B]
        return [Color.primary.opacity(0.07)] + steps.map { Color(cgColor: .hex($0)) }
    }

    private var bar: Color { Color(cgColor: .hex(scheme == .dark ? 0xDC7F60 : 0xCD6A49)) }

    var body: some View {
        let stats = Stats(sessions, range: range)
        VStack(alignment: .leading, spacing: 28) {
            activity
            Picker("Range", selection: $range) {
                ForEach(StatsRange.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            HStack(alignment: .top, spacing: 36) {
                tile("Prompts", stats.prompts.formatted())
                tile("Sessions", stats.sessions.formatted())
                tile("Active days", stats.activeDays.formatted())
                tile("Tokens written", Self.short(stats.tokens.written))
                tile("Tokens read", Self.short(stats.tokens.read))
            }
            hours(stats)
            projects(stats)
        }
        .padding(24)
        .frame(maxWidth: 760, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var activity: some View {
        let weeks = ActivityCalendar(sessions).weeks
        return VStack(alignment: .leading, spacing: 8) {
            heading("Prompts a day", day.map {
                "\($0.date.formatted(.dateTime.weekday(.wide).day().month())): \($0.prompts)"
            } ?? "Last \(weeks.count) weeks")
            HStack(alignment: .top, spacing: 2) {
                ForEach(Array(weeks.enumerated()), id: \.offset) { index, week in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(month(index, in: weeks))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .fixedSize()
                            .frame(width: Self.square, height: 14, alignment: .leading)
                        ForEach(week) { square($0) }
                    }
                }
            }
            HStack(spacing: 4) {
                Text("Fewer")
                ForEach(Array(ramp.enumerated()), id: \.offset) { _, colour in
                    RoundedRectangle(cornerRadius: 3).fill(colour).frame(width: 10, height: 10)
                }
                Text("More")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
        }
    }

    private func square(_ day: ActivityCalendar.Day) -> some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(ramp[day.level])
            .frame(width: Self.square, height: Self.square)
            .overlay {
                if self.day == day { RoundedRectangle(cornerRadius: 3).stroke(Color.primary, lineWidth: 1) }
            }
            .onHover { inside in
                if inside { self.day = day } else if self.day == day { self.day = nil }
            }
            .accessibilityElement()
            .accessibilityLabel("\(day.date.formatted(date: .long, time: .omitted)), \(day.prompts) prompts")
    }

    private func month(_ index: Int, in weeks: [[ActivityCalendar.Day]]) -> String {
        let calendar = Calendar.current
        let start = weeks[index][0].date
        // the first label would run into the next one if the month is nearly over
        if index == 0 { return calendar.component(.day, from: start) <= 14 ? start.formatted(.dateTime.month()) : "" }
        let before = weeks[index - 1][0].date
        return calendar.isDate(start, equalTo: before, toGranularity: .month) ? "" : start.formatted(.dateTime.month())
    }

    private func hours(_ stats: Stats) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            heading("Busiest hours", hour.map { "\(Self.clock($0)): \(stats.hours[$0]) prompts" }
                ?? stats.busiestHour.map { "Mostly around \(Self.clock($0))" } ?? "No prompts yet")
            Chart(Array(stats.hours.enumerated()), id: \.offset) { index, prompts in
                BarMark(x: .value("Hour", Double(index) + 0.5), y: .value("Prompts", prompts), width: .fixed(16))
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4))
                    .foregroundStyle(bar)
                    .opacity(hour == nil || hour == index ? 1 : 0.5)
                    .accessibilityLabel(Self.clock(index))
                    .accessibilityValue("\(prompts) prompts")
            }
            .chartXScale(domain: 0...24)
            .chartXAxis {
                AxisMarks(values: [0, 6, 12, 18]) { value in
                    AxisValueLabel(anchor: .topLeading) { Text(Self.clock(value.as(Int.self) ?? 0)) }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) {
                    AxisGridLine().foregroundStyle(Color.primary.opacity(0.1))
                    AxisValueLabel()
                }
            }
            .chartOverlay { chart in
                GeometryReader { space in
                    Color.clear.contentShape(Rectangle()).onContinuousHover { phase in
                        guard case .active(let point) = phase, let plot = chart.plotFrame,
                              let x: Double = chart.value(atX: point.x - space[plot].minX), (0..<24).contains(x)
                        else { return hour = nil }
                        hour = Int(x)
                    }
                }
            }
            .frame(height: 150)
        }
    }

    private func projects(_ stats: Stats) -> some View {
        let top = stats.projects.prefix(Self.mostProjects)
        let rest = stats.projects.dropFirst(Self.mostProjects)
        let most = max(1, stats.projects.first?.written ?? 1)
        return VStack(alignment: .leading, spacing: 8) {
            heading("Tokens written by project", tokensSince)
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
                ForEach(top) { project in
                    GridRow {
                        PixelArt(sprite: Sprite.editing[0], colour: BodyColour.forProject(project.folder), size: 24)
                        Text(project.name).lineLimit(1).frame(maxWidth: 180, alignment: .leading)
                        GeometryReader { space in
                            UnevenRoundedRectangle(bottomTrailingRadius: 4, topTrailingRadius: 4)
                                .fill(bar)
                                .frame(width: max(2, space.size.width * CGFloat(project.written) / CGFloat(most)), height: 14)
                                .frame(maxHeight: .infinity)
                        }
                        Text(Self.short(project.written)).monospacedDigit().gridColumnAlignment(.trailing)
                    }
                    .frame(height: 24)
                    .help((project.folder as NSString).abbreviatingWithTildeInPath)
                }
            }
            if !rest.isEmpty {
                Text("\(rest.count) more, \(Self.short(rest.reduce(0) { $0 + $1.written })) between them")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var tokensSince: String {
        guard let first = Stats.firstTokenDay(sessions),
              let date = try? Date(first, strategy: .iso8601.year().month().day()) else { return "None counted yet" }
        // the day is saved as text, so read it back in the same zone it was parsed in
        var style = Date.FormatStyle.dateTime.day().month().year()
        style.timeZone = .gmt
        return "Counted since \(date.formatted(style))"
    }

    private func heading(_ title: String, _ detail: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.headline)
            Text(detail).foregroundStyle(.secondary).monospacedDigit()
        }
    }

    private func tile(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.callout).foregroundStyle(.secondary)
            Text(value).font(.title.weight(.semibold))
        }
        .accessibilityElement(children: .combine)
    }

    nonisolated static func short(_ number: Int) -> String {
        number.formatted(.number.notation(.compactName).precision(.significantDigits(1...3)))
    }

    nonisolated static func clock(_ hour: Int) -> String {
        switch hour {
        case 0: "12am"
        case 12: "12pm"
        default: hour < 12 ? "\(hour)am" : "\(hour - 12)pm"
        }
    }
}
