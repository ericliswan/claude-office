import AppKit

enum Terminal {
    private static let ghostty = "com.mitchellh.ghostty"

    /// The tty you're looking at right now, or nil if ghostty isn't in front
    @MainActor
    static func focusedTTY() async -> String? {
        guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == ghostty else { return nil }
        return await osascript("""
            tell application id "\(ghostty)" to get tty of focused terminal of selected tab of front window
            """)
    }

    @MainActor
    static func show(_ session: LiveSession) async {
        let app = hostApp(of: session.pid)
        if app?.bundleIdentifier == ghostty, let tty = ProcessInfoLookup(pid: session.pid)?.tty {
            let result = await osascript("""
                tell application id "\(ghostty)"
                    set matches to every terminal whose tty is "\(tty)"
                    if matches is {} then return "missing"
                    focus (item 1 of matches)
                    return "ok"
                end tell
                """)
            if result == "ok" { return }
        }
        // cant pick the tab in other terminals, bringing the app forward is the best we can do
        app?.activate()
    }

    /// Walks up from claude to the app its running inside
    @MainActor
    private static func hostApp(of pid: Int32) -> NSRunningApplication? {
        var current = pid
        while current > 1, let parent = ProcessInfoLookup(pid: current)?.parent {
            if let app = NSRunningApplication(processIdentifier: parent), app.activationPolicy == .regular {
                return app
            }
            current = parent
        }
        return nil
    }

    // NSAppleScript would freeze the app while macos asks for permission
    private static func osascript(_ source: String) async -> String? {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(filePath: "/usr/bin/osascript")
        process.arguments = ["-e", source]
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice

        return await withCheckedContinuation { continuation in
            process.terminationHandler = { finished in
                let data = output.fileHandleForReading.readDataToEndOfFile()
                let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                continuation.resume(returning: finished.terminationStatus == 0 ? text : nil)
            }
            do { try process.run() } catch {
                process.terminationHandler = nil
                continuation.resume(returning: nil)
            }
        }
    }
}
