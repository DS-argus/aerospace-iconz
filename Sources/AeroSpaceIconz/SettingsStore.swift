import AppKit
import Combine
import IconzCore

@MainActor
final class SettingsStore: ObservableObject {
    static let defaultURL: URL = {
        let root = ProcessInfo.processInfo.environment["XDG_CONFIG_HOME"].flatMap {
            $0.hasPrefix("/") ? URL(fileURLWithPath: $0) : nil
        } ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config")
        return root.appendingPathComponent("aerospace-iconz/config.toml")
    }()

    let url: URL
    let diagnostics = Diagnostics()
    @Published var problem: String?
    @Published var workspaceNames: [String] = []
    @Published var preview: NSImage?
    @Published var connected = false
    @Published var gapProblem: String?
    @Published var value = Preferences() {
        didSet {
            guard oldValue != value else { return }
            changed?(oldValue, value)
            guard !loading else { return }
            pending?.cancel()
            pending = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(220)) } catch { return }
                self?.flush()
            }
        }
    }

    var changed: ((Preferences, Preferences) -> Void)?
    private var pending: Task<Void, Never>?
    private var refresh: Task<Void, Never>?
    private var source: DispatchSourceFileSystemObject?

    isolated deinit { source?.cancel() }
    private var text: String?
    private var loading = false

    init(url: URL = SettingsStore.defaultURL, watch: Bool = true) {
        self.url = url.resolvingSymlinksInPath()
        do {
            try FileManager.default.createDirectory(at: self.url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if !FileManager.default.fileExists(atPath: self.url.path) {
                let defaults = try PreferencesFile.encode(value)
                try Data(defaults.utf8).write(to: self.url, options: .withoutOverwriting)
            }
            reload()
            if watch { observeDirectory() }
        } catch { problem = error.localizedDescription }
    }

    func reload() {
        do {
            let contents = try String(contentsOf: url, encoding: .utf8)
            guard contents != text || problem != nil else { return }
            let next = try PreferencesFile.decode(contents)
            pending?.cancel()
            pending = nil
            text = contents
            problem = nil
            loading = true
            value = next
            loading = false
        } catch { problem = error.localizedDescription }
    }

    func flush() {
        guard pending != nil else { return }
        pending?.cancel()
        pending = nil
        do {
            let contents = try String(contentsOf: url, encoding: .utf8)
            guard contents == text else { reload(); return }
            let output = try PreferencesFile.encode(value, preserving: contents)
            if contents != output {
                try output.write(to: url, atomically: true, encoding: .utf8)
                text = output
            }
            problem = nil
        } catch { problem = error.localizedDescription }
    }

    // Watch the containing directory so editors that save by rename keep working.
    private func observeDirectory() {
        let fd = open(url.deletingLastPathComponent().path, O_EVTONLY)
        guard fd >= 0 else { problem = "Could not watch the configuration folder."; return }
        let events = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename], queue: .main)
        events.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                self?.refresh?.cancel()
                self?.refresh = Task { [weak self] in
                    do { try await Task.sleep(for: .milliseconds(130)) } catch { return }
                    self?.reload()
                }
            }
        }
        events.setCancelHandler { close(fd) }
        source = events
        events.resume()
    }
}
