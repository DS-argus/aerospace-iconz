import AppKit
import IconzCore
import SwiftUI

@MainActor
final class HoverDelay {
    private(set) var task: Task<Void, Never>?

    func schedule(delay: Duration, work: @escaping @MainActor () async -> Void) {
        cancel()
        task = Task {
            do { try await Task.sleep(for: delay) } catch { return }
            guard !Task.isCancelled else { return }
            await work()
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
    }
}

@MainActor
final class HoverList: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        level = .popUpMenu
        collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        acceptsMouseMovedEvents = true
    }

    static func frame(x: CGFloat, top: CGFloat, rows: Int, screen: CGRect) -> CGRect {
        let width = min(screen.width, 326)
        let height = min(max(1, top - screen.minY), 44 + CGFloat(max(1, min(rows, 8))) * 46)
        return CGRect(x: min(max(x, screen.minX), screen.maxX - width),
                      y: top - height, width: width, height: height)
    }

    func present(_ menu: WindowMenu, icons: IconCache, frame: CGRect,
                 choose: @escaping (WindowId) -> Void, inside: @escaping (Bool) -> Void) {
        let rows = HoverRows(menu: menu, icons: icons, choose: choose, inside: inside)
        let host = NSHostingView(rootView: rows)
        host.sizingOptions = []
        contentView = host
        setFrame(frame, display: true)
        orderFrontRegardless()
    }

    func dismiss() {
        orderOut(nil)
        contentView = nil
    }
}

private struct HoverRows: View {
    let menu: WindowMenu
    let icons: IconCache
    let choose: (WindowId) -> Void
    let inside: (Bool) -> Void
    @State private var highlighted: WindowId?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(menu.title).font(.headline).padding(.horizontal, 12).frame(height: 36)
            if let notice = menu.notice {
                Text(notice).foregroundStyle(.secondary).padding(.horizontal, 12).frame(height: 46)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(menu.rows, id: \.windowId) { row in
                            Button { choose(row.windowId) } label: {
                                HStack(spacing: 10) {
                                    Image(nsImage: icons.icon(for: row.app) ?? icons.fallback)
                                        .resizable().frame(width: 26, height: 26)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(row.appName).fontWeight(.medium)
                                        if row.label != row.appName {
                                            Text(row.label).font(.caption).foregroundStyle(.secondary)
                                        }
                                    }.lineLimit(1).truncationMode(.middle)
                                    Spacer(minLength: 4)
                                    if row.isFocused {
                                        Image(systemName: "checkmark").foregroundStyle(Color.iris)
                                    }
                                }
                                .padding(.horizontal, 8).frame(height: 46)
                                .background(.primary.opacity(highlighted == row.windowId ? 0.13 : 0), in: RoundedRectangle(cornerRadius: 8))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .onHover { highlighted = $0 ? row.windowId : nil }
                        }
                    }
                }.padding(.horizontal, 5)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.16)))
        .contentShape(Rectangle()).onHover(perform: inside)
    }
}
