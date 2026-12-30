import Combine
import Foundation
import IconzCore

/// Never keep the raw version lines: they may include paths or arbitrary error text.
struct AeroVersions: Sendable {
    let client: String?
    let server: String?

    init(_ output: String) {
        func read(_ prefix: String) -> String? {
            guard let line = output.split(whereSeparator: \.isNewline).first(where: { $0.hasPrefix(prefix) }),
                  let token = line.dropFirst(prefix.count).split(whereSeparator: \.isWhitespace).first,
                  token.wholeMatch(of: /[0-9]+\.[0-9]+\.[0-9]+(?:-(?:Beta|Alpha|RC)[0-9]*)?/) != nil
            else { return nil }
            return String(token)
        }
        client = read("aerospace CLI client version: ")
        server = read("AeroSpace.app server version: ")
    }
}

struct PanelSnapshot {
    let visible: Bool
    let fullScreen: Bool
    let standalone: Bool
    let aligned: Bool

    var description: String {
        [standalone ? "standalone" : "overlay", visible ? "visible" : "hidden",
         fullScreen ? "full screen" : "desktop", aligned ? "aligned" : "displaced"]
            .joined(separator: ", ")
    }
}

@MainActor
final class Diagnostics: ObservableObject {
    enum Gap {
        case unknown, pending(Int), confirmed(Int), failed

        var description: String {
            switch self {
            case .unknown: "Not checked"
            case .pending(let amount): "Pending (\(amount) pt)"
            case .confirmed(0): "No reservation (0 pt)"
            case .confirmed(let amount): "Applied (+\(amount) pt)"
            case .failed: "Failed — see Displays"
            }
        }
    }

    var panels: () -> [Int: PanelSnapshot] = { [:] }
    var client: CLIClient?
    @Published var versions: AeroVersions?
    @Published var subscription = SubscriptionState.connecting
    @Published var gap = Gap.unknown
    @Published private var connected: Bool?
    private var lastSuccess: (date: Date, latency: Duration)?

    func loadVersions() async {
        let result = try? await client?.versions()
        guard !Task.isCancelled else { return }
        versions = result
    }

    func record(_ latency: Duration?) {
        if let latency { lastSuccess = (Date(), latency) }
        connected = latency != nil
    }

    /// The view and clipboard share this allowlist. No window, workspace or display names.
    func report(insets: [Double], separateSpaces: Bool) -> String {
        let connection = connected.map { $0 ? "Connected" : "Unavailable" } ?? "Waiting"
        var lines = [
            "AeroSpace CLI: \(versions?.client ?? "Unavailable")",
            "AeroSpace server: \(versions?.server ?? "Unavailable")",
            "Connection: \(connection)",
            "Subscription: \(subscription.rawValue.capitalized)"
        ]
        if let lastSuccess {
            let ms = Int((lastSuccess.latency / .milliseconds(1)).rounded())
            lines.append("Last successful snapshot: \(lastSuccess.date.formatted(date: .numeric, time: .standard)) (\(ms) ms)")
        } else {
            lines.append("Last successful snapshot: Never")
        }
        lines.append("Spaces: \(separateSpaces ? "Separate" : "Shared")")
        let snapshots = panels()
        for (index, inset) in insets.enumerated() {
            let role = index == 0 ? "Primary" : "Display \(index + 1)"
            lines.append("\(role) top inset: \(inset.formatted()) pt")
            if let panel = snapshots[index] { lines.append("\(role) panel: \(panel.description)") }
        }
        lines.append("Automatic spacing: \(gap.description)")
        return lines.joined(separator: "\n")
    }
}
