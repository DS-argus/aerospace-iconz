import SwiftUI
import IconzCore
import ServiceManagement

@MainActor
final class SettingsWindow: NSObject, NSWindowDelegate {
    private let store: SettingsStore
    private let setActivationPolicy: (NSApplication.ActivationPolicy) -> Bool
    private let activate: () -> Void
    private var window: NSPanel?

    init(
        store: SettingsStore,
        setActivationPolicy: @escaping (NSApplication.ActivationPolicy) -> Bool = { NSApp.setActivationPolicy($0) },
        activate: @escaping () -> Void = { NSApp.activate() }
    ) {
        self.store = store
        self.setActivationPolicy = setActivationPolicy
        self.activate = activate
    }

    func show() {
        _ = setActivationPolicy(.regular)
        activate()
        if window == nil {
            let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 900, height: 690),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            panel.title = "AeroSpaceIconz Settings"
            panel.titleVisibility = .hidden
            panel.titlebarAppearsTransparent = true
            panel.isReleasedWhenClosed = false
            panel.hidesOnDeactivate = false
            panel.isMovableByWindowBackground = true
            panel.appearance = NSAppearance(named: .darkAqua)
            panel.delegate = self
            let host = NSHostingController(rootView: SettingsView(store: store))
            host.sizingOptions = []
            panel.contentViewController = host
            panel.setContentSize(NSSize(width: 900, height: 690))
            panel.minSize = NSSize(width: 805, height: 530)
            panel.center()
            panel.setFrameAutosaveName("IconzPreferences")
            window = panel
        }
        if window?.isMiniaturized == true { window?.deminiaturize(nil) }
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        store.flush()
        window = nil
        _ = setActivationPolicy(.accessory)
    }
}

enum SettingsPage: String, CaseIterable, Identifiable {
    case general = "General", appearance = "Appearance", themes = "Themes"
    case workspaces = "Workspaces", shortcuts = "Shortcuts", displays = "Displays"
    case advanced = "Advanced", about = "About"

    var id: String { rawValue }
    var details: (String, String, String) {
        switch self {
        case .general: ("gearshape.fill", "#929CA8", "startup login launch enabled status mode")
        case .appearance: ("textformat.size", "#528FF0", "font size padding radius icon spacing label opacity border height gap shape typography text active app indicator underline dot layout style segmented minimal compact")
        case .themes: ("paintpalette.fill", "#EE7068", "color background active inactive preset nord monochrome catppuccin light dark tokyo night")
        case .workspaces: ("square.grid.2x2.fill", "#9B75ED", "order icon duplicate label show empty exclude hide name color")
        case .shortcuts: ("keyboard.fill", "#767D8B", "keyboard option alt double tap click focus toggle hover delay preview titles mouse")
        case .displays: ("display", "#099CA4", "monitor multiple width offset position reserve space gap screen fullscreen hide app menu behavior show iconz")
        case .advanced: ("wrench.and.screwdriver.fill", "#DB863E", "toml config file import export reset timeout refresh poll diagnostics report copy clipboard version screen inset menu bar separate spaces")
        case .about: ("info.circle.fill", "#5482E7", "github version license")
        }
    }
}

extension Color {
    init(hex: String) { self.init(nsColor: NSColor(iconzHex: hex) ?? .gray) }
    static let iris = Color(hex: "#A376FE")
}

struct SettingsView: View {
    @ObservedObject var store: SettingsStore
    @State private var page = SettingsPage.appearance
    @State private var back: [SettingsPage] = []
    @State private var forward: [SettingsPage] = []
    @State private var query = ""
    @FocusState private var searching: Bool

    private var matches: [SettingsPage] {
        SettingsPage.allCases.filter {
            query.isEmpty || ($0.rawValue + " " + $0.details.2).localizedCaseInsensitiveContains(query)
        }
    }

    private func select(_ next: SettingsPage) {
        guard next != page else { return }
        back.append(page)
        forward.removeAll()
        page = next
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: 214).background(Color(hex: "#282B37"))
            Divider()
            VStack(spacing: 0) {
                header
                if let problem = store.problem {
                    HStack {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        Text(problem).font(.callout).lineLimit(3).help(problem)
                        Spacer()
                        Button("Show File") { NSWorkspace.shared.activateFileViewerSelecting([store.url]) }
                        Button("Reload") { store.reload() }
                    }.padding(10).background(.orange.opacity(0.1)).padding(.horizontal, 20)
                }
                ScrollView {
                    SettingsPages(store: store, page: page)
                        .disabled(store.problem != nil && page != .advanced && page != .about)
                        .padding(.horizontal, 21).padding(.top, 9).padding(.bottom, 28)
                }.id(page)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(hex: "#222632"))
        }
        .foregroundStyle(Color.white.opacity(0.94))
        .tint(.iris).preferredColorScheme(.dark).ignoresSafeArea()
        .background(Button("") { searching = true }.keyboardShortcut("f").hidden())
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search Settings", text: $query)
                    .textFieldStyle(.plain).focused($searching)
                    .onSubmit { if let first = matches.first { select(first) } }
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10).frame(height: 28).background(.white.opacity(0.08), in: Capsule())
            .padding(.top, 63).padding(.bottom, 14)
            HStack(spacing: 9) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text("AeroSpaceIconz").fontWeight(.medium)
                    HStack(spacing: 4) {
                        Circle().fill(store.connected ? .green : .orange).frame(width: 6, height: 6)
                        Text(store.connected ? "Connected" : "Waiting for AeroSpace")
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
            }.padding(.horizontal, 7).padding(.bottom, 17)
            ForEach(matches) { tab in
                let (symbol, color, _) = tab.details
                Button {
                    searching = false
                    select(tab)
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: symbol).font(.system(size: 12, weight: .semibold))
                            .frame(width: 21, height: 21)
                            .background(Color(hex: color).gradient, in: RoundedRectangle(cornerRadius: 5))
                            .overlay(RoundedRectangle(cornerRadius: 5).stroke(.white.opacity(0.13)))
                        Text(tab.rawValue).fontWeight(page == tab ? .semibold : .regular)
                        Spacer()
                    }
                    .padding(.horizontal, 10).frame(height: 31)
                    .background(page == tab ? Color.white.opacity(0.075) : .clear, in: RoundedRectangle(cornerRadius: 9))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, query.isEmpty && [.appearance, .workspaces, .advanced].contains(tab) ? 13 : 1)
            }
            if matches.isEmpty { Text("No matching settings").foregroundStyle(.secondary).padding(8) }
            Spacer()
        }.padding(.horizontal, 10)
    }

    private var header: some View {
        HStack(spacing: 12) {
            HStack(spacing: 0) {
                Button {
                    if let last = back.popLast() { forward.append(page); page = last; query = "" }
                } label: { Image(systemName: "chevron.left").frame(width: 34, height: 32).contentShape(Rectangle()) }
                    .disabled(back.isEmpty).help("Back").keyboardShortcut("[")
                Divider().frame(height: 18)
                Button {
                    if let next = forward.popLast() { back.append(page); page = next; query = "" }
                } label: { Image(systemName: "chevron.right").frame(width: 34, height: 32).contentShape(Rectangle()) }
                    .disabled(forward.isEmpty).help("Forward").keyboardShortcut("]")
            }
            .buttonStyle(.plain).background(.white.opacity(0.08), in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.14)))
            Text(page.rawValue).font(.system(size: 16, weight: .bold))
            Spacer()
        }.frame(height: 54).padding(.horizontal, 12)
    }
}
