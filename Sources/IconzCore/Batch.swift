import Foundation

extension CLIParsing {
    // Only constants are interpolated. A literal newline cannot occur within a JSON string.
    public static var batchArguments: [String] {
        func command(_ args: [String]) -> String {
            args.dropLast().joined(separator: " ") + " \"" + (args.last ?? "") + "\""
        }
        return ["eval", command(listWorkspacesArguments) + "; echo -- __ICONZ__%{window-id}; " + command(listWindowsArguments)]
    }

    public static func batch(from data: Data) throws -> Snapshot {
        guard let divider = data.range(of: Data("\n__ICONZ__".utf8)),
              let end = data[divider.upperBound...].firstIndex(of: 10) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let id = Int(String(decoding: data[divider.upperBound..<end], as: UTF8.self))
        return try Snapshot(workspaces: workspaces(from: data[..<divider.lowerBound]),
                            windows: windows(from: data[end...]), focusedWindow: id.map { WindowId($0) })
    }
}
