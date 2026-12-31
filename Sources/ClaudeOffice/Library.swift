import Foundation
import Observation

/// The saved sessions, for the window
@MainActor @Observable
final class Library {
    private(set) var sessions: [SavedSession]
    private(set) var loaded: Bool
    private(set) var problem: String?

    @ObservationIgnored private let archive = Archive()

    init(sessions: [SavedSession]? = nil) {
        self.sessions = sessions ?? []
        loaded = sessions != nil
    }

    func open() {
        Task {
            while !Task.isCancelled {
                await refresh()
                // often enough to catch everything before claude cleans up
                try? await Task.sleep(for: .seconds(3600))
            }
        }
    }

    func refresh() async {
        do {
            let latest = try await archive.refresh()
            if latest != sessions { sessions = latest }
            problem = nil
        } catch {
            problem = "Couldn't update the journal: \(error.localizedDescription)"
        }
        loaded = true
    }
}
