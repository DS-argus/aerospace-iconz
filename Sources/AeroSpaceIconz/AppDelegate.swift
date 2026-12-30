import AppKit
import IconzCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = SettingsStore()
    private let gaps = GapReservation()
    private var closing = false
    private lazy var settings = SettingsWindow(store: store)
    private var generation = 0
    private var pendingRestart: Task<Void, Never>?
    private var paused: Set<PauseReason> = []
    private var status: StatusController!
    private var coordinator: RefreshCoordinator!
    private var sigterm: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ notification: Notification) {
        installMenus()
        gaps.onRequest = { [weak self] amount in self?.store.diagnostics.gap = .pending(amount) }
        gaps.onStatus = { [weak self] problem in
            guard let self else { return }
            store.gapProblem = problem
            store.diagnostics.gap = gaps.applied.map(Diagnostics.Gap.confirmed) ?? .failed
        }
        NotificationCenter.default.addObserver(self, selector: #selector(updateGaps),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        status = StatusController(config: store.value.config)
        store.diagnostics.panels = { [weak self] in self?.status.panelSnapshots ?? [:] }
        status.onSettings = { [weak self] in self?.settings.show() }
        status.onPreview = { [weak self] image, connected in
            self?.store.preview = image
            if let self, self.store.connected != connected {
                self.store.connected = connected
                if connected { self.gaps.sync(self.store.value, force: true) }
            }
        }
        store.changed = { [weak self] old, next in
            guard let self else { return }
            status.apply(next)
            if store.connected { gaps.sync(next) }
            coordinator.apply(next)
            if old.pollSeconds != next.pollSeconds || old.timeoutMS != next.timeoutMS {
                pendingRestart?.cancel()
                pendingRestart = Task { [weak self] in
                    do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
                    self?.restartClient()
                }
            }
        }
        status.onSelect = { [weak self] selection in
            Task { await self?.coordinator.select(selection) }
        }
        status.onRefresh = { [weak self] in self?.coordinator.nudge() }
        status.readWindowMenu = { [weak self] workspace in
            await self?.coordinator.windowMenu(for: workspace) ?? .unreadable(workspace)
        }
        status.onChooseWindow = { [weak self] id, workspace in
            Task { await self?.coordinator.focus(windowId: id, on: workspace) }
        }

        observeSystem()
        handleSIGTERM()
        restartClient()
        if CommandLine.arguments.contains("--settings") { settings.show() }
    }

    @objc private func showSettings() { settings.show() }

    private func installMenus() {
        let main = NSMenu()
        let app = NSMenu()
        let appItem = NSMenuItem()
        main.addItem(appItem)
        appItem.submenu = app
        app.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",").target = self
        app.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        app.addItem(.separator())
        app.addItem(withTitle: "Quit AeroSpaceIconz", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let edit = NSMenu(title: "Edit")
        let editItem = NSMenuItem()
        main.addItem(editItem)
        editItem.submenu = edit
        for (title, selector, key) in [("Undo", "undo:", "z"), ("Redo", "redo:", "Z"),
            ("Cut", "cut:", "x"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"),
            ("Select All", "selectAll:", "a")] {
            edit.addItem(withTitle: title, action: NSSelectorFromString(selector), keyEquivalent: key)
        }
        NSApp.mainMenu = main
    }

    private func restartClient() {
        generation += 1
        coordinator?.stop()
        let config = store.value.config
        let client = CLIClient(candidates: config.aerospaceExecutableCandidates, timeout: config.cliTimeout)
        coordinator = RefreshCoordinator(client: client, timing: config.timing,
            maxTitleLength: config.windowMenuTitleLength) { [weak self, generation] state in
            guard let self, generation == self.generation else { return }
            status.render(state)
        }
        store.diagnostics.client = client
        coordinator.onSnapshot = { [weak self, generation] latency in
            guard let self, generation == self.generation else { return }
            store.diagnostics.record(latency)
        }
        coordinator.onSubscription = { [weak self, generation] state in
            guard let self, generation == self.generation else { return }
            store.diagnostics.subscription = state
        }
        coordinator.onWorkspaces = { [weak self, generation] names in
            guard let self, generation == self.generation else { return }
            store.workspaceNames = names
        }
        coordinator.apply(store.value)
        coordinator.start()
        for reason in paused { coordinator.setPaused(true, for: reason) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        status?.restoreWorkspaces()
        settings.show()
        return false
    }

    @objc private func updateGaps() {
        if store.connected { gaps.sync(store.value) }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !closing else { return .terminateLater }
        closing = true
        Task {
            await gaps.releaseBeforeQuit()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        pendingRestart?.cancel()
        store.flush()
        coordinator.stop()
        Subscriptions.terminateAll()
    }

    /// `pkill` / logout send SIGTERM, which skips applicationWillTerminate by default.
    private func handleSIGTERM() {
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler {
            // terminateLater enters a modal run loop. Leave the dispatch callback
            // before asking AppKit to quit so our main-actor cleanup can run.
            RunLoop.main.perform(inModes: [.common]) {
                MainActor.assumeIsolated { NSApp.terminate(nil) }
            }
        }
        source.resume()
        sigterm = source
    }

    private func pause(_ reason: PauseReason, _ enabled: Bool) {
        if enabled { paused.insert(reason) } else { paused.remove(reason) }
        coordinator.setPaused(enabled, for: reason)
    }

    private func observeSystem() {
        let workspace = NSWorkspace.shared.notificationCenter
        let distributed = DistributedNotificationCenter.default()
        // AeroSpace has no window-closed event; a quitting app is the most common case.
        observe(NSWorkspace.didTerminateApplicationNotification, on: workspace) { $0.nudge() }
        observe(NSWorkspace.screensDidSleepNotification, on: workspace) { [weak self] _ in self?.pause(.displaysAsleep, true) }
        observe(NSWorkspace.screensDidWakeNotification, on: workspace) { [weak self] _ in self?.pause(.displaysAsleep, false) }
        observe(.init("com.apple.screenIsLocked"), on: distributed) { [weak self] _ in self?.pause(.screenLocked, true) }
        observe(.init("com.apple.screenIsUnlocked"), on: distributed) { [weak self] _ in self?.pause(.screenLocked, false) }
    }

    private func observe(
        _ name: Notification.Name, on center: NotificationCenter,
        _ action: @escaping @MainActor (RefreshCoordinator) -> Void
    ) {
        center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                if let coordinator = self?.coordinator { action(coordinator) }
            }
        }
    }
}
