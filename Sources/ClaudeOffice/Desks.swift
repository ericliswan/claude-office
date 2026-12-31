import Foundation

enum Mood: Int, CaseIterable {
    // ordered by how much it wants your attention
    case asleep, working, done, needsYou
}

struct Desk: Identifiable, Equatable {
    var session: LiveSession
    var mood: Mood
    var doing = Doing()

    var id: Int32 { session.id }

    var since: Date {
        mood == .working ? session.promptDate ?? session.statusDate : session.statusDate
    }
}

enum OfficeEvent: Equatable {
    case needsYou(Desk)
    case finished(Desk, turn: TimeInterval)
}

/// Works out what each avatar should be doing, and what changed since last time
struct Desks {
    private(set) var all: [Desk] = []

    var mostUrgent: Desk? { all.max { $0.mood.rawValue < $1.mood.rawValue } }

    func count(_ mood: Mood) -> Int { all.count { $0.mood == mood } }

    mutating func update(with sessions: [LiveSession]) -> [OfficeEvent] {
        let before = Dictionary(all.map { ($0.id, $0.mood) }, uniquingKeysWith: { $1 })
        all = sessions.map { Desk(session: $0, mood: Self.mood(for: $0, before: before[$0.id])) }

        return all.compactMap { desk in
            // already like this when the app opened, so its old news
            guard let old = before[desk.id], old != desk.mood else { return nil }
            switch desk.mood {
            case .needsYou:
                return .needsYou(desk)
            case .done:
                let end = desk.session.statusDate
                return .finished(desk, turn: end.timeIntervalSince(desk.session.promptDate ?? end))
            case .working, .asleep:
                return nil
            }
        }
    }

    mutating func markSeen(_ id: Int32) {
        guard let index = all.firstIndex(where: { $0.id == id }), all[index].mood == .done else { return }
        all[index].mood = .asleep
    }

    mutating func update(doing: [String: Doing]) {
        for index in all.indices {
            all[index].doing = doing[all[index].session.sessionId] ?? Doing()
        }
    }

    private static func mood(for session: LiveSession, before: Mood?) -> Mood {
        switch session.status {
        case "busy": .working
        case "waiting": .needsYou
        case "idle": before == nil || before == .asleep ? .asleep : .done
        // a status we dont know yet, so dont guess
        default: before ?? .asleep
        }
    }
}
