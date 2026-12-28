import Testing
import IconzCore

@Suite struct FullScreenTransitionTests {
    @Test func nativeExitOverridesStaleVideoFrames() {
        var state = FullScreenTransition(presenting: true)
        #expect(state.resolve(measured: [1], screens: [1], presenting: true) == [1])
        #expect(state.resolve(measured: [1], screens: [1], presenting: false).isEmpty)
        #expect(state.resolve(measured: [1], screens: [1], presenting: false).isEmpty)
        #expect(state.resolve(measured: [], screens: [1], presenting: false).isEmpty)
        #expect(state.resolve(measured: [1], screens: [1], presenting: false) == [1])
    }

    @Test func geometryDrivesNonNativeVideoAndMultipleScreens() {
        var state = FullScreenTransition(presenting: false)
        #expect(state.resolve(measured: [2], screens: [1, 2], presenting: true) == [2])
        #expect(state.resolve(measured: [2], screens: [1, 2], presenting: false) == [2])
        #expect(state.resolve(measured: [], screens: [1, 2], presenting: false).isEmpty)
        #expect(state.resolve(measured: [1], screens: [1], presenting: false) == [1])
        #expect(state.resolve(measured: [], screens: [1], presenting: false).isEmpty)
    }

    @Test func switchingBackImmediatelyRearmsTheDisplay() {
        var state = FullScreenTransition(presenting: true)
        #expect(state.resolve(measured: [1], screens: [1], presenting: false).isEmpty)
        #expect(state.resolve(measured: [], screens: [1], presenting: true) == [1])
    }

    @Test func overrideOnlyLastsUntilLeavingFullScreen() {
        var mode = FullScreenMenu()
        #expect(mode.showsIconz(hideByDefault: false))
        #expect(!mode.showsIconz(hideByDefault: true))
        mode.toggle()
        #expect(mode.showsIconz(hideByDefault: true))
        mode.reset()
        #expect(!mode.showsIconz(hideByDefault: true))
    }
}
