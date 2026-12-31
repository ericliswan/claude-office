import Foundation
import Testing
@testable import ClaudeOffice

private func session(_ status: String?, pid: Int32 = 1, prompted: Double = 0, updated: Double = 0) -> LiveSession {
    LiveSession(
        pid: pid, sessionId: "abc", cwd: "/tmp/pond", startedAt: 0, name: "Fix the pond", status: status,
        statusUpdatedAt: updated * 1000, promptedAt: prompted * 1000)
}

@Test func nothingIsNewsWhenTheAppOpens() {
    var desks = Desks()
    #expect(desks.update(with: [session("idle"), session("waiting", pid: 2)]).isEmpty)
    #expect(desks.all.map(\.mood) == [.asleep, .needsYou])
}

@Test func finishingATurnReportsHowLongItTook() {
    var desks = Desks()
    _ = desks.update(with: [session("busy", prompted: 100, updated: 100)])
    let events = desks.update(with: [session("idle", prompted: 100, updated: 190)])
    #expect(events == [.finished(desks.all[0], turn: 90)])
    #expect(desks.all[0].mood == .done)
}

@Test func doneStaysUpUntilSeenAndOnlyReportsOnce() {
    var desks = Desks()
    _ = desks.update(with: [session("busy")])
    _ = desks.update(with: [session("idle")])
    #expect(desks.update(with: [session("idle")]).isEmpty)
    #expect(desks.all[0].mood == .done)
    desks.markSeen(1)
    #expect(desks.update(with: [session("idle")]).isEmpty)
    #expect(desks.all[0].mood == .asleep)
}

@Test func permissionPromptReportsEachTime() {
    var desks = Desks()
    _ = desks.update(with: [session("busy")])
    #expect(desks.update(with: [session("waiting")]) == [.needsYou(desks.all[0])])
    #expect(desks.update(with: [session("waiting")]).isEmpty)
    _ = desks.update(with: [session("busy")])
    #expect(desks.update(with: [session("waiting")]).count == 1)
}

@Test func seeingAWaitingSessionDoesntHideIt() {
    var desks = Desks()
    _ = desks.update(with: [session("waiting")])
    desks.markSeen(1)
    #expect(desks.all[0].mood == .needsYou)
}

@Test func unknownStatusKeepsTheLastMood() {
    var desks = Desks()
    _ = desks.update(with: [session("busy")])
    #expect(desks.update(with: [session("something new")]).isEmpty)
    #expect(desks.all[0].mood == .working)
}

@Test func mostUrgentPicksTheOneWaitingOnYou() {
    var desks = Desks()
    _ = desks.update(with: [session("busy", pid: 1), session("waiting", pid: 2), session("idle", pid: 3)])
    #expect(desks.mostUrgent?.id == 2)
}
