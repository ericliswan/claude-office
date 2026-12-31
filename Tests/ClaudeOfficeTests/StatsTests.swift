import Foundation
import Testing
@testable import ClaudeOffice

private let calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Australia/Sydney")!
    calendar.firstWeekday = 2
    return calendar
}()

// a thursday
private let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 12))!

private func ago(_ days: Int, hour: Int = 9) -> Date {
    calendar.date(bySettingHour: hour, minute: 0, second: 0, of: calendar.date(byAdding: .day, value: -days, to: now)!)!
}

private func session(_ id: String, _ folder: String, _ prompts: [Date], _ tokens: [String: Tokens] = [:]) -> SavedSession {
    SavedSession(id: id, folder: folder, prompts: prompts.map { Prompt(at: $0, text: "hi") }, tokens: tokens)
}

@Test func statsOnlyCountTheRange() {
    var pond = session("1", "/tmp/pond", [ago(0), ago(6), ago(7)], [
        "2026-12-25": Tokens(read: 1, written: 10), "2026-12-24": Tokens(read: 1, written: 100),
    ])
    pond.prompts.append(Prompt(at: ago(0, hour: 11), text: "/clear"))
    let all = [pond, session("2", "/tmp/duck", [ago(40, hour: 23)], ["2026-12-31": Tokens(read: 5, written: 20)])]

    let week = Stats(all, range: .week, now: now, calendar: calendar)
    #expect((week.prompts, week.sessions, week.activeDays) == (2, 1, 2))
    #expect(week.tokens == Tokens(read: 6, written: 30))
    #expect(week.projects.map(\.name) == ["duck", "pond"])
    #expect(week.busiestHour == 9)

    let ever = Stats(all, range: .all, now: now, calendar: calendar)
    #expect((ever.prompts, ever.sessions, ever.tokens.written) == (4, 2, 130))
    #expect(ever.hours[23] == 1)
}

@Test func noSessionsMeansNoBusiestHour() {
    #expect(Stats([], range: .all).busiestHour == nil)
}

@Test func calendarEndsTodayAndGradesDays() {
    let prompts = [ago(0)] + Array(repeating: ago(1), count: 3) + Array(repeating: ago(2), count: 90)
    let weeks = ActivityCalendar([session("1", "/tmp/pond", prompts)], weeks: 3, now: now, calendar: calendar).weeks
    #expect(weeks.map(\.count) == [7, 7, 4])
    #expect(weeks[2].map(\.prompts) == [0, 90, 3, 1])
    #expect(weeks[2][0].level == 0)
    #expect(weeks[2][1].level > weeks[2][2].level && weeks[2][2].level > weeks[2][3].level)
    #expect(weeks[2][3].level == 1)
}
