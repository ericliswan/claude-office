import Foundation

/// One of the files claude code keeps in `~/.claude/sessions` while a session is open
struct LiveSession: Decodable, Equatable, Identifiable {
    let pid: Int32
    let sessionId: String
    let cwd: String
    let startedAt: Double
    var name: String?
    var status: String?
    var waitingFor: String?
    var statusUpdatedAt: Double?
    var promptedAt: Double?

    // the pid stays the same after /clear, the session id doesnt
    var id: Int32 { pid }

    var project: String { URL(filePath: cwd).lastPathComponent }
    var title: String { name ?? project }
    var statusDate: Date { Self.date(statusUpdatedAt ?? startedAt) }
    var promptDate: Date? { promptedAt.map(Self.date) }

    var resumeCommand: String { Self.resumeCommand(folder: cwd, sessionId: sessionId) }

    static func resumeCommand(folder: String, sessionId: String) -> String {
        let folder = folder.replacingOccurrences(of: "'", with: "'\\''")
        return "cd '\(folder)' && claude --resume \(sessionId)"
    }

    private static func date(_ milliseconds: Double) -> Date {
        Date(timeIntervalSince1970: milliseconds / 1000)
    }

    static let folder = URL.homeDirectory.appending(path: ".claude/sessions")

    static func loadAll(from folder: URL = folder) -> [LiveSession] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { $0.pathExtension == "json" }
            .compactMap { try? JSONDecoder().decode(LiveSession.self, from: Data(contentsOf: $0)) }
            .filter(\.isRunning)
            .sorted { $0.startedAt < $1.startedAt }
    }

    /// Files get left behind after a crash, and macos reuses pids
    var isRunning: Bool {
        guard let process = ProcessInfoLookup(pid: pid) else { return false }
        return process.startedAt < Self.date(startedAt).addingTimeInterval(5)
    }
}

/// The bits of `ps` we need, straight from the kernel
struct ProcessInfoLookup {
    let parent: Int32
    let startedAt: Date
    private let terminal: dev_t

    // devname looks through all of /dev, so only do it when someone asks
    var tty: String? {
        devname(terminal, S_IFCHR)
            .map { String(cString: $0) }
            .flatMap { $0.hasPrefix("tty") ? "/dev/\($0)" : nil }
    }

    init?(pid: Int32) {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var query = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&query, UInt32(query.count), &info, &size, nil, 0) == 0, size > 0 else { return nil }

        parent = info.kp_eproc.e_ppid
        let start = info.kp_proc.p_un.__p_starttime
        startedAt = Date(timeIntervalSince1970: Double(start.tv_sec))
        terminal = info.kp_eproc.e_tdev
    }
}
