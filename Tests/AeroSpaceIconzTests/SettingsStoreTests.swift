import Foundation
import Testing
import IconzCore
@testable import AeroSpaceIconz

@MainActor @Suite struct SettingsStoreTests {
    @Test func editReopenAndExternalChanges() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("config.toml")
        let store = SettingsStore(url: file, watch: false)
        #expect(store.problem == nil)
        store.value.iconSize = 16
        store.flush()
        #expect(SettingsStore(url: file, watch: false).value.iconSize == 16)
        try "iconSize = 9999".write(to: file, atomically: true, encoding: .utf8)
        store.reload()
        #expect(store.problem != nil)
        #expect(store.value.iconSize == 16)
        try "# retained\niconSize = 20".write(to: file, atomically: true, encoding: .utf8)
        store.reload()
        #expect(store.value.iconSize == 20)
        #expect(store.problem == nil)
        store.value.bold = true
        store.flush()
        #expect(try String(contentsOf: file, encoding: .utf8).contains("# retained"))
    }

    @Test func concurrentEditPreservesExternalFile() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("config.toml")
        let store = SettingsStore(url: file, watch: false)
        store.value.iconSize = 16
        try "iconSize = 21".write(to: file, atomically: true, encoding: .utf8)
        store.flush()
        #expect(store.value.iconSize == 21)
        #expect(try String(contentsOf: file, encoding: .utf8) == "iconSize = 21")
    }
}

@MainActor @Test func hotReloadFollowsAtomicReplacements() async throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let file = dir.appendingPathComponent("config.toml")
    let store = SettingsStore(url: file)
    for size in [19, 23] {
        try "iconSize = \(size)\n".write(to: file, atomically: true, encoding: .utf8)
        for _ in 0..<40 where store.value.iconSize != size {
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(store.value.iconSize == size)
    }
}
