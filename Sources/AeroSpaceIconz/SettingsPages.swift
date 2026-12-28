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
                Color(hex: store.value.background)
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

    private func flag(_ title: String, _ key: WritableKeyPath<Preferences, Bool>, _ detail: String = "") -> some View {
        row(title, detail) {
            Toggle(title, isOn: $store.value[dynamicMember: key]).labelsHidden().toggleStyle(.switch)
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
            section("Icons") {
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
        ColorPicker(title, selection: Binding(get: { Color(hex: hex.wrappedValue) }, set: { color in
            guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return }
            let bytes = [rgb.redComponent, rgb.greenComponent, rgb.blueComponent].map {
                min(255, max(0, Int(($0 * 255).rounded())))
            }
            hex.wrappedValue = String(format: "#%02X%02X%02X", bytes[0], bytes[1], bytes[2])
            if custom { store.value.theme = "Custom" }
        }), supportsOpacity: false).labelsHidden()
    }

    private func colorRow(_ title: String, _ key: WritableKeyPath<Preferences, String>) -> some View {
        row(title) {
            Text(store.value[keyPath: key]).font(.system(.callout, design: .monospaced)).foregroundStyle(.secondary)
            colorWell(title, $store.value[dynamicMember: key])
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
                                    Text("1").foregroundStyle(Color(hex: preset.colors[3]))
                                    Text("2").foregroundStyle(Color(hex: preset.colors[2]))
                                        .padding(.horizontal, 7).padding(.vertical, 3)
                                        .background(Color(hex: preset.colors[1]), in: RoundedRectangle(cornerRadius: 6))
                                    Text("3").foregroundStyle(Color(hex: preset.colors[3]))
                                }
                                .font(.system(size: 12, weight: .bold))
                                .frame(maxWidth: .infinity, minHeight: 52)
                                .background(Color(hex: preset.colors[0]), in: RoundedRectangle(cornerRadius: 9))
                                .overlay(RoundedRectangle(cornerRadius: 9).stroke(
                                    store.value.theme == preset.id ? Color.iris : .white.opacity(0.12),
                                    lineWidth: store.value.theme == preset.id ? 2 : 1))
                                Text(preset.id).font(.callout).lineLimit(1)
                            }
                        }.buttonStyle(.plain)
                    }
                }.padding(12)
            }
            section("Colors") {
                colorRow("Bar background", \.background)
                line
                colorRow("Active workspace", \.activeBackground)
                line
                colorRow("Active label", \.activeText)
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
            HStack(spacing: 2) {
                colorWell("Workspace \(name) accent", tint, custom: false)
                Button { store.value.accents[name] = nil } label: { Image(systemName: "arrow.counterclockwise") }
                    .buttonStyle(.plain).disabled(store.value.accents[name] == nil).help("Use theme color")
            }.frame(width: 72)
            Picker("Icon limit for \(name)", selection: Binding(
                get: { store.value.iconLimits[name] ?? 0 },
                set: { store.value.iconLimits[name] = $0 == 0 ? nil : $0 }
            )) {
                Text("Auto").tag(0)
                ForEach(1...16, id: \.self) { Text(String($0)).tag($0) }
            }.labelsHidden().frame(width: 71).controlSize(.small)
            Toggle("Show \(name)", isOn: include(name, \.hidden)).labelsHidden().toggleStyle(.checkbox).frame(width: 54)
            Toggle("Icons on \(name)", isOn: include(name, \.noIcons)).labelsHidden().toggleStyle(.checkbox).frame(width: 54)
        }
        .padding(.horizontal, 12).frame(height: 39).contentShape(Rectangle())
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
                    Text("Accent").frame(width: 72)
                    Text("Limit").frame(width: 71)
                    Text("Show").frame(width: 54)
                    Text("Icons").frame(width: 54)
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
                }
                line
                number("Double-tap interval", \.doubleTapMS, 200...900, "ms", step: 25)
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
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) {
                    _ in screens = NSScreen.screens
                }
                line
                number("Left offset", \.offset, 0...300)
                line
                number("Preferred content width", \.maxWidth, 100...2000, "pt", step: 10)
            }
            Text("The bar fits to the left of the camera housing and only appears on screens with a visible menu bar. A disconnected display falls back to the primary display.")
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

struct Palette: Identifiable {
    let id: String
    let colors: [String]
    static let all = [
        Palette(id: "Nord", colors: ["#2E3440", "#88C0D0", "#2E3440", "#D8DEE9"]),
        Palette(id: "System", colors: ["#262628", "#0A84FF", "#FFFFFF", "#F2F2F7"]),
        Palette(id: "Catppuccin", colors: ["#1E1E2E", "#CBA6F7", "#11111B", "#CDD6F4"]),
        Palette(id: "Tokyo Night", colors: ["#1A1B26", "#7AA2F7", "#15161E", "#C0CAF5"]),
        Palette(id: "Monochrome", colors: ["#161616", "#F5F5F5", "#161616", "#BEBEBE"])
    ]

    func applying(to previous: Preferences) -> Preferences {
        var prefs = previous
        prefs.theme = id
        prefs.background = colors[0]
        prefs.activeBackground = colors[1]
        prefs.activeText = colors[2]
        prefs.inactiveText = colors[3]
        return prefs
    }
}
