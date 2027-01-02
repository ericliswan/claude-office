import AppKit
import Observation

@MainActor @Observable
final class Office {
    private(set) var desks = Desks()
    private(set) var frame = 0
    // redrawing the menu bar is the priciest thing we do, so it moves at half speed
    private(set) var menuBarFrame = 0
    private(set) var notificationsOff = false
    private(set) var usage: Usage?

    @ObservationIgnored private let notifier = Notifier()
    @ObservationIgnored private let watcher = Watcher()
    // shorter turns than this arent worth a ping, youre probably still there
    private static let longTurn: TimeInterval = 30

    init(desks: Desks = Desks(), frame: Int = 0, usage: Usage? = nil) {
        self.desks = desks
        self.frame = frame
        self.usage = usage
    }

    func open() {
        notifier.onOpen = { [weak self] pid in
            guard let self, let desk = desks.all.first(where: { $0.id == pid }) else { return }
            visit(desk)
        }
        notifier.start()
        Task {
            while !Task.isCancelled {
                await checkIn()
                try? await Task.sleep(for: .seconds(1))
            }
        }
        Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(400))
                guard !desks.all.isEmpty else { continue }
                frame += 1
                if frame.isMultiple(of: 2) { menuBarFrame += 1 }
            }
        }
    }

    func visit(_ desk: Desk) {
        desks.markSeen(desk.id)
        notifier.clear(desk.id)
        Task { await Terminal.show(desk.session) }
    }

    func checkNotifications() async {
        notificationsOff = await notifier.isOff()
    }

    func copyResumeCommand(_ desk: Desk) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(desk.session.resumeCommand, forType: .string)
    }

    private func checkIn() async {
        let latest = Usage.load()
        if latest != usage { usage = latest }

        let sessions = LiveSession.loadAll()
        let doing = await watcher.look(at: sessions.filter { $0.status == "busy" }.map(\.sessionId))
        let events = desks.update(with: sessions)
        desks.update(doing: doing)

        var looking: Int32?
        if desks.count(.done) > 0, let tty = await Terminal.focusedTTY() {
            looking = desks.all.first { ProcessInfoLookup(pid: $0.id)?.tty == tty }?.id
        }
        if let looking { desks.markSeen(looking) }

        for event in events {
            switch event {
            case .needsYou(let desk):
                let reason = desk.session.waitingFor.map { "Waiting on: \($0)" } ?? "Waiting for you"
                notifier.send(title: "\(desk.session.title) needs you", body: reason, for: desk.session)
            case .finished(let desk, let turn) where turn >= Self.longTurn && desk.id != looking:
                let body = "Done after \(Self.length(turn)) in \(desk.session.project)"
                notifier.send(title: desk.session.title, body: body, for: desk.session)
            case .finished(let desk, _):
                notifier.clear(desk.id)
            }
        }
    }

    nonisolated static func length(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        switch total {
        case ..<60: return "\(total)s"
        case ..<3600: return "\(total / 60)m"
        case ..<86400: return "\(total / 3600)h \(total % 3600 / 60)m"
        default: return "\(total / 86400)d"
        }
    }
}
