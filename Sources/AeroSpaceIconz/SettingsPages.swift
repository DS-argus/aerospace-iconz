import SwiftUI
import IconzCore
import ServiceManagement

struct SettingsPages: View {
    @ObservedObject var store: SettingsStore
    let page: SettingsPage
    @State private var login = LaunchAtLoginItem(status: SMAppService.mainApp.status)
    @State private var message: String?
    @State private var confirmingReset = false
    @State private var screens = NSScreen.screens
    @State private var excluded = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            if [.appearance, .themes, .workspaces, .displays].contains(page) { preview }
            switch page {
            case .general: general
            case .appearance: appearance
            case .themes: themes
            case .workspaces: workspaces
            case .shortcuts: shortcuts
            case .displays: displays
            case .advanced: advanced
            case .about: about
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .alert("AeroSpaceIconz", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK") { message = nil }
        } message: { Text(message ?? "") }
    }

    private var preview: some View {
        section("Live Preview") {
            ZStack(alignment: .leading) {
                MenuSurface()
                if let image = store.preview {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
                        .frame(maxWidth: image.size.width, maxHeight: image.size.height)
                        .padding(.horizontal, 10)
                }
            }
            .frame(height: 54)
            .accessibilityLabel("Current workspace bar")
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            if !title.isEmpty { Text(title).fontWeight(.semibold).padding(.leading, 10) }
            VStack(spacing: 0, content: content)
                .frame(maxWidth: .infinity)
                .background(Color(hex: "#2A2E3A"), in: RoundedRectangle(cornerRadius: 12))
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    private var line: some View { Divider().padding(.horizontal, 11) }

    private func row<Content: View>(_ title: String, _ detail: String = "", @ViewBuilder control: () -> Content) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                if !detail.isEmpty {
                    Text(detail).font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 5)
            control()
        }.padding(.horizontal, 12).padding(.vertical, 9).frame(minHeight: 40)
    }

    private func resetButton(_ title: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "arrow.counterclockwise")
                .font(.system(size: 12, weight: .medium))
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .disabled(disabled)
        .help("Reset " + title)
        .accessibilityLabel("Reset " + title)
    }

    private func resetPreference<Value: Equatable>(
        _ title: String, _ key: WritableKeyPath<Preferences, Value>
    ) -> some View {
        let original = Preferences()[keyPath: key]
        return resetButton(title, disabled: store.value[keyPath: key] == original) {
            store.value[keyPath: key] = original
        }
    }

    private func flag(_ title: String, _ key: WritableKeyPath<Preferences, Bool>, _ detail: String = "") -> some View {
        row(title, detail) {
            Toggle(title, isOn: $store.value[dynamicMember: key]).labelsHidden().toggleStyle(.switch)
            resetPreference(title, key)
        }
    }

    private func number(_ title: String, _ key: WritableKeyPath<Preferences, Int>,
                        _ range: ClosedRange<Int>, _ unit: String = "pt", step: Int = 1) -> some View {
        let value = $store.value[dynamicMember: key]
        return row(title) {
            Slider(value: Binding(get: { Double(value.wrappedValue) }, set: { number in
                let snapped = range.lowerBound + Int(((number - Double(range.lowerBound)) / Double(step)).rounded()) * step
                if snapped != value.wrappedValue { value.wrappedValue = snapped }
            }),
                   in: Double(range.lowerBound)...Double(range.upperBound))
                .frame(width: 158).accessibilityLabel(title)
            Text("\(value.wrappedValue) \(unit)").monospacedDigit().foregroundStyle(.secondary)
                .frame(width: 64, alignment: .trailing)
            Stepper(title, value: value, in: range, step: step).labelsHidden().controlSize(.small)
            resetPreference(title, key)
        }
    }

    private var general: some View {
        Group {
            section("Startup") {
                row("Open AeroSpaceIconz at login") {
                    if login.action == .openSystemSettings {
                        Button("Allow in System Settings…") { SMAppService.openSystemSettingsLoginItems() }
                    } else {
                        Toggle("Launch at Login", isOn: Binding(get: { login.state == .on }, set: { enable in
                            do {
                                if enable { try SMAppService.mainApp.register() }
                                else { try SMAppService.mainApp.unregister() }
                            } catch { message = error.localizedDescription }
                            login = LaunchAtLoginItem(status: SMAppService.mainApp.status)
                        })).labelsHidden().toggleStyle(.switch)
                            .padding(.trailing, 32) // Align switches without resetting the system login item.
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    login = LaunchAtLoginItem(status: SMAppService.mainApp.status)
                }
                line
                flag("Start with app menus visible", \.startupHidden, "Double-tap \(store.value.toggleKey) after launch to show workspaces.")
            }
            section("Menu Bar") {
                flag("Show workspace bar", \.enabled, "Reopen AeroSpaceIconz from Applications to access settings when hidden.")
                line
                flag("Show binding mode", \.showMode, "Display a badge in modes such as service.")
            }
            section("Connection") {
                row("AeroSpace", store.connected ? "\(store.workspaceNames.count) workspaces available" : "Start AeroSpace to load workspaces.") {
                    Label(store.connected ? "Connected" : "Waiting", systemImage: "circle.fill")
                        .foregroundStyle(store.connected ? .green : .orange).font(.callout)
                }
            }
        }
    }

    private var appearance: some View {
        Group {
            section("Layout") {
                row("Workspace style") {
                    Picker("Workspace style", selection: $store.value.style) {
                        ForEach(Preferences.styles, id: \.self) { Text($0).tag($0) }
                    }.labelsHidden().frame(width: 154)
                    resetPreference("Workspace style", \.style)
                }
            }
            section("Icons") {
                row("Active app indicator") {
                    Picker("Active app indicator", selection: $store.value.indicator) {
                        ForEach(["Underline", "Dot", "Background", "Border", "Dim others", "None"], id: \.self) {
                            Text($0).tag($0)
                        }
                    }.labelsHidden().frame(width: 154)
                    resetPreference("Active app indicator", \.indicator)
                }
                line
                number("Icon size", \.iconSize, 10...32)
                line
                number("Icon spacing", \.iconGap, 0...24)
                line
                row("Inactive opacity") {
                    Slider(value: Binding(get: { store.value.inactiveOpacity }, set: {
                        store.value.inactiveOpacity = ($0 * 100).rounded() / 100
                    }), in: 0...1).frame(width: 158)
                        .accessibilityLabel("Inactive opacity")
                    Text(store.value.inactiveOpacity.formatted(.percent.precision(.fractionLength(0))))
                        .monospacedDigit().foregroundStyle(.secondary).frame(width: 87, alignment: .trailing)
                    resetPreference("Inactive opacity", \.inactiveOpacity)
                }
            }
            section("Workspace Shape") {
                number("Height", \.pillHeight, 16...40)
                line
                number("Corner radius", \.radius, 0...20)
                line
                number("Horizontal padding", \.padding, 0...24)
                line
                number("Space between workspaces", \.spacing, 0...24)
                line
                number("Other display outline", \.borderWidth, 0...6)
            }
            section("Typography") {
                row("Label font") {
                    Picker("Label font", selection: $store.value.font) {
                        Text("System").tag("System")
                        Divider()
                        ForEach(NSFontManager.shared.availableFontFamilies.sorted(), id: \.self) { Text($0).tag($0) }
                    }.labelsHidden().frame(width: 220)
                    resetPreference("Label font", \.font)
                }
                line
                number("Font size", \.fontSize, 8...24)
                line
                flag("Bold labels", \.bold)
                line
                number("Label to icon spacing", \.labelGap, 0...24)
            }
        }
    }

    private func colorWell(_ title: String, _ hex: Binding<String>, custom: Bool = true) -> some View {
        ColorPicker(title, selection: Binding(get: { hex.wrappedValue == "auto" ? Color(nsColor: .labelColor) : Color(hex: hex.wrappedValue) }, set: { color in
            guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return }
            let bytes = [rgb.redComponent, rgb.greenComponent, rgb.blueComponent].map {
                min(255, max(0, Int(($0 * 255).rounded())))
            }
            hex.wrappedValue = String(format: "#%02X%02X%02X", bytes[0], bytes[1], bytes[2])
            if custom { store.value.theme = Palette.matching(store.value) }
        }), supportsOpacity: false).labelsHidden()
    }

    private func colorRow(_ title: String, _ key: WritableKeyPath<Preferences, String>) -> some View {
        let active = key != \Preferences.inactiveText
        let original = Preferences()[keyPath: key]
        let value = store.value[keyPath: key]
        return row(title) {
            Text(value == "auto" ? "Automatic" : value)
                .font(.system(.callout, design: .monospaced)).foregroundStyle(.secondary)
            colorWell(title, $store.value[dynamicMember: key], custom: active)
            resetButton(title, disabled: value == original) {
                var next = store.value
                next[keyPath: key] = original
                if active { next.theme = Palette.matching(next) }
                store.value = next
            }
        }
    }

    private var themes: some View {
        Group {
            section("Color Presets") {
                HStack(spacing: 10) {
                    ForEach(Palette.all) { preset in
                        Button {
                            store.value = preset.applying(to: store.value)
                        } label: {
                            VStack(spacing: 8) {
                                HStack(spacing: 6) {
                                    Text("1").foregroundStyle(Color(nsColor: NSColor(iconzHex: store.value.inactiveText) ?? .labelColor))
                                    Text("2").foregroundStyle(Color(hex: preset.label))
                                        .padding(.horizontal, 7).padding(.vertical, 3)
                                        .background(Color(hex: preset.fill), in: RoundedRectangle(cornerRadius: 6))
                                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color(hex: preset.stroke), lineWidth: 1))
                                    Text("3").foregroundStyle(Color(nsColor: NSColor(iconzHex: store.value.inactiveText) ?? .labelColor))
                                }
                                .font(.system(size: 12, weight: .bold))
                                .frame(maxWidth: .infinity, minHeight: 52)
                                .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 9))
                                .overlay(RoundedRectangle(cornerRadius: 9).stroke(
                                    Palette.matching(store.value) == preset.id ? Color.iris : .white.opacity(0.12),
                                    lineWidth: Palette.matching(store.value) == preset.id ? 2 : 1))
                                Text(preset.id).font(.callout).lineLimit(1)
                            }
                        }.buttonStyle(.plain)
                    }
                }.padding(12)
            }
            section("Active Workspace") {
                row("Preset", "Only the focused workspace uses these colors.") {
                    Text(Palette.matching(store.value)).foregroundStyle(.secondary)
                    resetButton("Preset", disabled: Palette.matching(store.value) == "Nord") {
                        store.value = Palette.all[0].applying(to: store.value)
                    }
                }
                line
                colorRow("Fill", \.activeBackground)
                line
                colorRow("Label", \.activeText)
                line
                colorRow("Border", \.activeBorder)
                line
                number("Border width", \.activeBorderWidth, 0...6)
            }
            section("Menu Bar") {
                row("Background", "Uses the macOS menu material on the desktop.") {
                    Text("System").foregroundStyle(.secondary)
                }
                line
                colorRow("Inactive label", \.inactiveText)
            }
        }
    }

    private var names: [String] {
        WorkspaceReducer.orderedNames(store.workspaceNames, order: store.value.order)
    }

    private func include(_ name: String, _ key: WritableKeyPath<Preferences, [String]>) -> Binding<Bool> {
        Binding(get: { !store.value[keyPath: key].contains(name) }, set: { show in
            var list = store.value[keyPath: key].filter { $0 != name }
            if !show { list.append(name) }
            store.value[keyPath: key] = list
        })
    }

    private func workspaceRow(_ name: String) -> some View {
        let label = Binding<String>(get: { store.value.labels[name] ?? "" }, set: { new in
            store.value.labels[name] = new.isEmpty ? nil : new
        })
        let tint = Binding<String>(get: { store.value.accents[name] ?? store.value.activeBackground },
                                   set: { store.value.accents[name] = $0 })
        return HStack(spacing: 12) {
            Image(systemName: "line.3.horizontal").foregroundStyle(.secondary).draggable(name)
                .help("Drag to reorder")
            Text(name).lineLimit(1).frame(width: 42, alignment: .leading).help(name)
            TextField("Display name", text: label, prompt: Text(name))
                .textFieldStyle(.roundedBorder).accessibilityLabel("Workspace \(name) name")
            colorWell("Workspace \(name) accent", tint, custom: false)
                .frame(width: 54).help("Workspace color. Right-click the row to reset.")
            Picker("Icon limit for \(name)", selection: Binding(
                get: { store.value.iconLimits[name] ?? 0 },
                set: { store.value.iconLimits[name] = $0 == 0 ? nil : $0 }
            )) {
                Text("Auto").tag(0)
                ForEach(1...16, id: \.self) { Text(String($0)).tag($0) }
            }.labelsHidden().frame(width: 71).controlSize(.small)
            Toggle("Show \(name)", isOn: include(name, \.hidden)).labelsHidden().toggleStyle(.checkbox).frame(width: 54)
            Toggle("Icons on \(name)", isOn: include(name, \.noIcons)).labelsHidden().toggleStyle(.checkbox).frame(width: 54)
            resetButton("Workspace \(name)", disabled: !WorkspaceReset.all.isModified(name, in: store.value)) {
                WorkspaceReset.all.apply(name, to: &store.value)
            }
        }
        .padding(.horizontal, 12).frame(height: 39).contentShape(Rectangle())
        .contextMenu {
            ForEach(WorkspaceReset.allCases, id: \.self) { reset in
                if reset == .all { Divider() }
                Button("Reset " + reset.rawValue) { reset.apply(name, to: &store.value) }
                    .disabled(!reset.isModified(name, in: store.value))
            }
        }
        .dropDestination(for: String.self) { items, _ in
            guard let item = items.first, let index = names.firstIndex(of: item),
                  let target = names.firstIndex(of: name), index != target else { return false }
            var list = names
            list.insert(list.remove(at: index), at: target)
            store.value.order = list
            return true
        }
    }

    private var workspaces: some View {
        Group {
            section("Visibility") {
                flag("Show empty workspaces", \.showEmpty, "The focused workspace stays visible unless hidden below.")
                line
                flag("Show workspace labels", \.showLabels)
                line
                flag("One icon per app", \.deduplicate)
                line
                number("Maximum icons per workspace", \.maxIcons, 1...16, "")
            }
            section("Workspace Order and Labels") {
                HStack(spacing: 12) {
                    Text("Workspace").lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    Button("Restore order") { store.value.order = [] }.disabled(store.value.order.isEmpty)
                    Text("Accent").frame(width: 54)
                    Text("Limit").frame(width: 71)
                    Text("Show").frame(width: 54)
                    Text("Icons").frame(width: 54)
                    Color.clear.frame(width: 20, height: 1)
                }.font(.callout).foregroundStyle(.secondary).padding(.horizontal, 12).frame(height: 36)
                ForEach(names, id: \.self) { name in
                    line
                    workspaceRow(name)
                }
                if names.isEmpty { Text("Waiting for AeroSpace…").padding() }
            }
            section("Hidden App Icons") {
                HStack {
                    TextField("App name or bundle identifier", text: $excluded).onSubmit(addExcluded)
                    Button("Add", action: addExcluded).disabled(excluded.trimmingCharacters(in: .whitespaces).isEmpty)
                    resetPreference("Hidden app icons", \.excludedApps)
                }.padding(12)
                ForEach(store.value.excludedApps, id: \.self) { name in
                    line
                    row(name) { Button("Remove") { store.value.excludedApps.removeAll { $0 == name } } }
                }
            }
        }
    }

    private func addExcluded() {
        let name = excluded.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        if !store.value.excludedApps.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
            store.value.excludedApps.append(name)
        }
        excluded = ""
    }

    private var shortcuts: some View {
        Group {
            section("App Menu") {
                row("Double-tap key", "Tap twice to switch between the workspace bar and app menus.") {
                    Picker("Double-tap key", selection: $store.value.toggleKey) {
                        ForEach(["Option", "Control", "Shift", "Command"], id: \.self) { Text($0).tag($0) }
                    }.labelsHidden().frame(width: 124)
                    resetPreference("Double-tap key", \.toggleKey)
                }
                line
                number("Double-tap interval", \.doubleTapMS, 200...900, "ms", step: 25)
            }
            section("Window Preview") {
                flag("Show window titles on hover", \.hoverTitles, "Point to a workspace to list its windows. Click a row to focus it.")
                line
                number("Hover delay", \.hoverDelayMS, 150...1500, "ms", step: 50)
                    .disabled(!store.value.hoverTitles)
            }
            section("Mouse") {
                flag("Focus a window when clicking its icon", \.clickIcons, "Turn off to switch to the workspace instead.")
                line
                row("Switch workspace") { Text("Click label").foregroundStyle(.secondary) }
                line
                row("Window menu and settings") { Text("Right-click").foregroundStyle(.secondary) }
            }
        }
    }

    private var displays: some View {
        Group {
            section("Displays") {
                row("Show workspace bar on") {
                    Picker("Show workspace bar on", selection: $store.value.display) {
                        Text("Primary display").tag("primary")
                        Text("All displays").tag("all")
                        Divider()
                        ForEach(screens, id: \.self) { screen in
                            if let id = screen.iconzDisplayID { Text(screen.localizedName).tag(id) }
                        }
                        if !["primary", "all"].contains(store.value.display) &&
                            !screens.contains(where: { $0.iconzDisplayID == store.value.display }) {
                            Text("Disconnected display").tag(store.value.display)
                        }
                    }.labelsHidden().frame(width: 234)
                    resetPreference("Display", \.display)
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) {
                    _ in screens = NSScreen.screens
                }
                line
                flag("Reserve space in AeroSpace", \.reserveSpace,
                     "With All displays and shared Spaces, adjust the top gap on secondary displays automatically.")
                if let problem = store.gapProblem {
                    Text(problem).font(.callout).foregroundStyle(.orange).padding(12)
                }
                line
                row("Full Screen Behavior", "Double-tap \(store.value.toggleKey) to switch temporarily.") {
                    Picker("Full Screen Behavior", selection: $store.value.hideInFullScreen) {
                        Text("Show Iconz").tag(false)
                        Text("Show App Menu").tag(true)
                    }.labelsHidden().frame(width: 166)
                    resetPreference("Full Screen Behavior", \.hideInFullScreen)
                }
                line
                number("Left offset", \.offset, 0...300)
                line
                number("Preferred content width", \.maxWidth, 100...2000, "pt", step: 10)
            }
            Text("The standalone strip follows the main menu bar height. Automatic spacing manages a numeric gaps.outer.top setting. The left offset applies only beside the Apple menu. A disconnected display falls back to the primary display.")
                .font(.callout).foregroundStyle(.secondary).padding(.horizontal, 10)
        }
    }

    private var advanced: some View {
        Group {
            section("Configuration") {
                row("config.toml", (store.url.path as NSString).abbreviatingWithTildeInPath) {
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([store.url]) }
                }
                line
                row("Transfer settings", "Changes are saved automatically.") {
                    Button("Import…") { transfer(importing: true) }
                    Button("Export…") { transfer(importing: false) }
                }
            }
            section("AeroSpace") {
                row("CLI", "First available Homebrew installation") {
                    Text(store.value.config.aerospaceExecutableCandidates.first {
                        FileManager.default.isExecutableFile(atPath: $0)
                    } ?? "Unavailable").font(.system(.caption, design: .monospaced))
                }
                line
                number("Refresh interval", \.pollSeconds, 1...60, "s")
                line
                number("CLI timeout", \.timeoutMS, 250...10000, "ms", step: 250)
            }.disabled(store.problem != nil)
            section("Diagnostics") {
                DiagnosticsReport(model: store.diagnostics)
            }
            section("Reset") {
                row("Restore defaults", "Resets all Iconz preferences except login items.") {
                    Button("Reset…") { confirmingReset = true }.disabled(store.problem != nil)
                }
                .confirmationDialog("Reset all Iconz preferences?", isPresented: $confirmingReset) {
                    Button("Restore Defaults", role: .destructive) { store.value = Preferences() }
                }
            }
        }
    }

    private func transfer(importing: Bool) {
        let panel: NSSavePanel = importing ? NSOpenPanel() : NSSavePanel()
        if !importing { panel.nameFieldStringValue = "config.toml" }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            if importing {
                let contents = try String(contentsOf: url, encoding: .utf8)
                let imported = try PreferencesFile.decode(contents)
                guard store.problem == nil else { message = "Fix the current configuration before importing."; return }
                store.value = imported
                store.flush()
            } else {
                let contents = try PreferencesFile.encode(store.value)
                try contents.write(to: url, atomically: true, encoding: .utf8)
            }
        } catch { message = error.localizedDescription }
    }

    private var about: some View {
        section("") {
            VStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 96, height: 96)
                Text("AeroSpaceIconz").font(.title2.bold())
                Text("Version " + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Development"))
                    .foregroundStyle(.secondary)
                Link("DS-argus / aerospace-iconz", destination: URL(string: "https://github.com/DS-argus/aerospace-iconz")!)
                Link("Original project · MIT License", destination: URL(string: "https://github.com/ankondeadlarx/aerospace-iconz")!)
                Button("Quit AeroSpaceIconz") { NSApp.terminate(nil) }.padding(.top, 12)
            }.padding(28)
        }
    }
}

private struct DiagnosticsReport: View {
    @ObservedObject var model: Diagnostics
    @State private var screens = NSScreen.screens
    @State private var copyFeedback: String?
    @State private var copySucceeded = false

    private var report: String {
        model.report(
            insets: screens.map { Double($0.frame.maxY - $0.visibleFrame.maxY) },
            separateSpaces: NSScreen.screensHaveSeparateSpaces
        )
    }

    var body: some View {
        let text = report
        return VStack(alignment: .leading, spacing: 0) {
            Text(text)
                .font(.system(size: 11, design: .monospaced))
                .lineSpacing(3)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(12)
            HStack(spacing: 10) {
                Button("Copy Diagnostics") { copyReport(text) }
                if let copyFeedback {
                    Text(copyFeedback)
                        .font(.callout)
                        .foregroundStyle(copySucceeded ? .green : .orange)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
        }
        .task { await model.loadVersions() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            screens = NSScreen.screens
        }
    }

    private func copyReport(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        if pasteboard.setString(text, forType: .string) {
            copySucceeded = true
            copyFeedback = "Diagnostics copied."
        } else {
            copySucceeded = false
            copyFeedback = "Couldn't copy diagnostics."
        }
    }
}

private struct MenuSurface: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let surface = NSVisualEffectView()
        surface.material = .menu
        surface.state = .active
        surface.blendingMode = .withinWindow
        return surface
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.appearance = NSApp.effectiveAppearance
    }
}

struct Palette: Identifiable {
    let id: String
    let fill: String
    let label: String
    let stroke: String
    static let all = [
        Palette(id: "Nord", fill: "#88C0D0", label: "#2E3440", stroke: "#8FBCBB"),
        Palette(id: "System", fill: "#0A84FF", label: "#FFFFFF", stroke: "#64B5FF"),
        Palette(id: "Catppuccin", fill: "#CBA6F7", label: "#11111B", stroke: "#F5C2E7"),
        Palette(id: "Tokyo Night", fill: "#7AA2F7", label: "#15161E", stroke: "#7DCFFF"),
        Palette(id: "Monochrome", fill: "#F5F5F5", label: "#161616", stroke: "#BEBEBE")
    ]

    static func matching(_ prefs: Preferences) -> String {
        all.first {
            $0.fill == prefs.activeBackground.uppercased() &&
            $0.label == prefs.activeText.uppercased() &&
            $0.stroke == prefs.activeBorder.uppercased()
        }?.id ?? "Custom"
    }

    func applying(to previous: Preferences) -> Preferences {
        var prefs = previous
        prefs.theme = id
        prefs.activeBackground = fill
        prefs.activeText = label
        prefs.activeBorder = stroke
        return prefs
    }
}

/// Resets within one row keep the global workspace order and every other row intact.
enum WorkspaceReset: String, CaseIterable {
    case label = "Display Name"
    case accent = "Accent Color"
    case limit = "Icon Limit"
    case visibility = "Workspace Visibility"
    case icons = "Icon Visibility"
    case all = "All Workspace Overrides"

    func isModified(_ name: String, in prefs: Preferences) -> Bool {
        switch self {
        case .label: prefs.labels[name] != nil
        case .accent: prefs.accents[name] != nil
        case .limit: prefs.iconLimits[name] != nil
        case .visibility: prefs.hidden.contains(name)
        case .icons: prefs.noIcons.contains(name)
        case .all: Self.allCases.contains { $0 != .all && $0.isModified(name, in: prefs) }
        }
    }

    func apply(_ name: String, to prefs: inout Preferences) {
        switch self {
        case .label: prefs.labels[name] = nil
        case .accent: prefs.accents[name] = nil
        case .limit: prefs.iconLimits[name] = nil
        case .visibility: prefs.hidden.removeAll { $0 == name }
        case .icons: prefs.noIcons.removeAll { $0 == name }
        case .all:
            for field in Self.allCases where field != .all { field.apply(name, to: &prefs) }
        }
    }
}
