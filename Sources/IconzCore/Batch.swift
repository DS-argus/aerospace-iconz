import Foundation

extension CLIParsing {
    // Only constants are interpolated. A literal newline cannot occur within a JSON string.
    public static var batchArguments: [String] {
        func command(_ args: [String]) -> String {
            args.dropLast().joined(separator: " ") + " \"" + (args.last ?? "") + "\""
        }
        return ["eval", command(listWorkspacesArguments) + "; echo -- __ICONZ__; " + command(listWindowsArguments)]
    }

    public static func batch(from data: Data) throws -> Snapshot {
        guard let divider = data.range(of: Data("\n__ICONZ__\n".utf8)) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return try Snapshot(workspaces: workspaces(from: data[..<divider.lowerBound]),
                            windows: windows(from: data[divider.upperBound...]))
    }
}
