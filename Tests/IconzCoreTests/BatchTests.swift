import Foundation
import IconzCore
import Testing

@Test func batchRequiresBothLists() throws {
    let data = Data("[]\n__ICONZ__\n[]\n".utf8)
    let result = try CLIParsing.batch(from: data)
    #expect(result.workspaces.isEmpty && result.windows.isEmpty)
    for bad in ["[]", "[]\n__ICONZ__\n{}", "[]\n__ICONZ__\n"] {
        #expect(throws: (any Error).self) { try CLIParsing.batch(from: Data(bad.utf8)) }
    }
}

@Test func acceptsMissingFocusOnAnEmptyWorkspace() throws {
    let focused = try CLIParsing.batch(from: Data("[]\n__ICONZ__42\n[]".utf8))
    #expect(focused.focusedWindow == 42)
    #expect(try CLIParsing.batch(from: Data("[]\n__ICONZ__\n[]".utf8)).focusedWindow == nil)
}
