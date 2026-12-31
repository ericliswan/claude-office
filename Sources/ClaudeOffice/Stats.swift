import Foundation

enum StatsRange: String, CaseIterable, Identifiable {
    case week = "7 days", month = "30 days", all = "All time"
    var id: Self { self }

    func start(_ now: Date, _ calendar: Calendar) -> Date {
        switch self {
        case .week: calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now))!
        case .month: calendar.date(byAdding: .day, value: -29, to: calendar.startOfDay(for: now))!
        case .all: .distantPast
        }
    }
}

struct Stats: Equatable {
    struct Project: Identifiable, Equatable {
        var folder: String
        var written: Int
        var id: String { folder }
        var name: String { URL(filePath: folder).lastPathComponent }
    }

    var prompts = 0
    var sessions = 0
    var activeDays = 0
    var tokens = Tokens()
    /// prompts in each hour of the day
    var hours = Array(repeating: 0, count: 24)
    var projects: [Project] = []

    var busiestHour: Int? { prompts == 0 ? nil : hours.indices.max { hours[$0] < hours[$1] } }

    init(_ all: [SavedSession], range: StatsRange, now: Date = .now, calendar: Calendar = .current) {
        let start = range.start(now, calendar)
        let firstDay = Journal.day(start, calendar)
        var days = Set<String>()
        var written: [String: Int] = [:]
        for session in all {
            let asked = session.realPrompts.filter { $0.at >= start }
            prompts += asked.count
            sessions += asked.isEmpty ? 0 : 1
            for prompt in asked {
                hours[calendar.component(.hour, from: prompt.at)] += 1
                days.insert(Journal.day(prompt.at, calendar))
            }
            for (day, used) in session.tokens where range == .all || day >= firstDay {
                tokens = tokens + used
                written[session.folder, default: 0] += used.written
            }
        }
        activeDays = days.count
        projects = written.filter { $0.value > 0 }.map { Project(folder: $0.key, written: $0.value) }
            .sorted { ($1.written, $0.folder) < ($0.written, $1.folder) }
    }

    /// Transcripts only go back so far, so say when the token counts start
    static func firstTokenDay(_ all: [SavedSession]) -> String? { all.flatMap(\.tokens.keys).min() }
}

/// A square for each day, in columns of weeks, ending with this week
struct ActivityCalendar: Equatable {
    struct Day: Identifiable, Equatable {
        var date: Date
        var prompts: Int
        /// 0 is nothing, 1 to 4 get stronger
        var level: Int
        var id: Date { date }
    }

    private(set) var weeks: [[Day]] = []

    init(_ sessions: [SavedSession], weeks count: Int = 26, now: Date = .now, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        let prompts = sessions.flatMap(\.realPrompts).reduce(into: [Date: Int]()) {
            $0[calendar.startOfDay(for: $1.at), default: 0] += 1
        }
        let thisWeek = calendar.dateInterval(of: .weekOfYear, for: today)!.start
        let dates = (0..<count).reversed().map { back in
            let week = calendar.date(byAdding: .day, value: -7 * back, to: thisWeek)!
            return (0..<7).map { calendar.date(byAdding: .day, value: $0, to: week)! }.filter { $0 <= today }
        }
        // split by quarters of the busy days, otherwise one huge day makes the rest look empty
        let busy = dates.joined().compactMap { prompts[$0] }.sorted()
        let cuts = busy.isEmpty ? [] : [1, 2, 3].map { busy[(busy.count - 1) * $0 / 4] }
        weeks = dates.map { week in
            week.map { date in
                let number = prompts[date] ?? 0
                return Day(date: date, prompts: number, level: number == 0 ? 0 : 1 + cuts.count { number > $0 })
            }
        }
    }
}
