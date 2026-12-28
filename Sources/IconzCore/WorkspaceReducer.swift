/// An app shown as one icon. `pid` is used to look up its icon.
public struct AppRef: Hashable, Sendable {
    public var key: AppKey
    public var bundleId: String?
    public var pid: Int32
    /// A window-specific click target when the app has a separate icon per window.
    public var isFocused = false
    public var windowId: WindowId?

    public init(key: AppKey, bundleId: String?, pid: Int32, windowId: WindowId? = nil) {
        self.key = key
        self.bundleId = bundleId
        self.pid = pid
        self.windowId = windowId
    }
}

/// A workspace that should be drawn, with its icons in display order.
public struct WorkspaceGroup: Equatable, Sendable {
    public var workspace: WorkspaceInfo
    public var apps: [AppRef]

    public init(workspace: WorkspaceInfo, apps: [AppRef]) {
        self.workspace = workspace
        self.apps = apps
    }
}

/// Turns snapshots into workspace groups. Remembers icon order between snapshots so icons
/// don't jump around: apps keep their position while present, newcomers are appended
/// (ordered by their oldest window id, as a proxy for creation order).
public struct WorkspaceReducer {
    private var order: [WorkspaceName: [AppKey]] = [:]

    public init() {}

    /// Explicitly ordered workspaces first, followed by the rest in AeroSpace order.
    public static func orderedNames(_ names: [String], order: [String]) -> [String] {
        var remaining = Set(names)
        return (order + names).filter { remaining.remove($0) != nil }
    }

    public mutating func groups(for snapshot: Snapshot, preferences: Preferences = Preferences()) -> [WorkspaceGroup] {
        let excluded = Set(preferences.excludedApps.map { $0.lowercased() })
        let windows = snapshot.windows.filter { window in
            excluded.isEmpty || (!excluded.contains(window.appKey.rawValue.lowercased())
                && !excluded.contains(window.appName.lowercased()))
        }
        let byWorkspace = Dictionary(grouping: windows.sorted { $0.id < $1.id }, by: \.workspace)
        var newOrder: [WorkspaceName: [AppKey]] = [:]

        var groups = snapshot.workspaces.compactMap { workspace -> WorkspaceGroup? in
            let members = byWorkspace[workspace.name] ?? []
            guard !members.isEmpty || workspace.isFocused || preferences.showEmpty else { return nil }

            let byApp = Dictionary(grouping: members, by: \.appKey)
            var keys = (order[workspace.name] ?? []).filter { byApp[$0] != nil }
            var seen = Set(keys)
            for window in members where seen.insert(window.appKey).inserted {
                keys.append(window.appKey)
            }
            newOrder[workspace.name] = keys
            guard !preferences.hidden.contains(workspace.name.rawValue) else { return nil }

            var icons: [AppRef] = []
            for key in keys {
                for window in byApp[key] ?? [] {
                    var icon = window.app
                    if workspace.isFocused, let id = snapshot.focusedWindow {
                        icon.isFocused = preferences.deduplicate
                            ? byApp[key]?.contains { $0.id == id } == true : window.id == id
                    }
                    if !preferences.deduplicate { icon.windowId = window.id }
                    icons.append(icon)
                    if preferences.deduplicate { break }
                }
            }
            return WorkspaceGroup(workspace: workspace, apps: icons)
        }

        order = newOrder
        if !preferences.order.isEmpty {
            let names = Self.orderedNames(groups.map(\.workspace.name.rawValue), order: preferences.order)
            let rank = Dictionary(uniqueKeysWithValues: zip(names, names.indices))
            groups.sort { rank[$0.workspace.name.rawValue, default: .max] < rank[$1.workspace.name.rawValue, default: .max] }
        }
        return groups
    }
}
