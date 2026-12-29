import AppKit
import IconzCore

/// Serialize transitions. Never cancel a file transaction half way through a reload.
@MainActor
final class GapReservation {
    private var desired: Int?
    private(set) var applied: Int?
    private var pending: Int?
    private(set) var worker: Task<Void, Never>?
    private let reconcile: @MainActor (Int) async throws -> Void

    init(reconcile: @escaping @MainActor (Int) async throws -> Void = GapReservation.perform) {
        self.reconcile = reconcile
    }
    private var closing = false
    var onRequest: ((Int) -> Void)?
    var onStatus: ((String?) -> Void)?

    func sync(_ prefs: Preferences, force: Bool = false) {
        guard !closing else { return }
        let amount = DisplayPlacement.reservation(
            display: prefs.display, enabled: prefs.enabled && prefs.reserveSpace,
            separateSpaces: NSScreen.screensHaveSeparateSpaces,
            reserved: NSScreen.screens.map { $0.frame.maxY - $0.visibleFrame.maxY }
        )
        request(amount, force: force)
    }

    func request(_ amount: Int, force: Bool = false) {
        guard !closing else { return }
        if !force && desired == amount && (worker != nil || applied == amount) { return }
        enqueue(amount)
    }

    private func enqueue(_ amount: Int) {
        desired = amount
        onRequest?(amount)
        pending = amount
        guard worker == nil else { return }
        worker = Task {
            defer { worker = nil }
            while let next = pending {
                pending = nil
                do {
                    try await reconcile(next)
                    applied = next
                    if pending == nil { onStatus?(nil) }
                } catch {
                    applied = nil
                    if pending == nil { onStatus?("AeroSpace gap: " + error.localizedDescription) }
                }
            }
        }
    }

    /// Supersede queued reservations, but let an in-flight transaction finish.
    func releaseBeforeQuit() async {
        closing = true
        guard desired != nil else { return }
        if worker != nil {
            if desired != 0 { enqueue(0) }
            await worker?.value
        }
        if applied != 0 {
            enqueue(0)
            await worker?.value
        }
    }

    private static func perform(_ amount: Int) async throws {
        let config = Config.standard
        let client = CLIClient(candidates: config.aerospaceExecutableCandidates, timeout: .seconds(1))
        let file = try await client.activeConfig()
        let home = FileManager.default.homeDirectoryForCurrentUser.resolvingSymlinksInPath()
        guard file.path.hasPrefix(home.path + "/"), file.pathExtension == "toml",
              try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true,
              (try FileManager.default.attributesOfItem(atPath: file.path)[.ownerAccountID] as? NSNumber)?.uint32Value == getuid() else {
            throw GapError("Only a user-owned TOML file in your home directory can be managed.")
        }
        let backup = home.appendingPathComponent("Library/Application Support/AeroSpaceIconz/Backups/AeroSpace-before-gap.toml")
        try await Self.update(file, reserve: amount, backup: backup) { dry in
            try await client.reloadConfig(dryRun: dry)
        }
    }

    private struct GapError: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    static func update(_ file: URL, reserve: Int, backup: URL?,
                       reload: (Bool) async throws -> Void) async throws {
        let before = try String(contentsOf: file, encoding: .utf8)
        let after = try TopGap.adjusted(before, reserve: reserve)
        guard before != after else { return }
        let original = Data(before.utf8)
        let replacement = Data(after.utf8)
        if let backup, reserve > 0 {
            try FileManager.default.createDirectory(at: backup.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
            if !FileManager.default.fileExists(atPath: backup.path) {
                try original.write(to: backup, options: .withoutOverwriting)
            }
        }
        let changed = GapError("Configuration edited concurrently. Kept the newer file.")
        guard try Data(contentsOf: file) == original else { throw changed }
        try replacement.write(to: file, options: .atomic)
        do {
            try await reload(true)
            guard try Data(contentsOf: file) == replacement else { throw changed }
            try await reload(false)
        } catch {
            // Preserve edits made by a user while validation was running.
            guard try Data(contentsOf: file) == replacement else { throw changed }
            try original.write(to: file, options: .atomic)
            try? await reload(false)
            throw GapError("Could not reload AeroSpace. Restored the previous top gap.")
        }
    }
}
