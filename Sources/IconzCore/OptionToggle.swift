/// Recognize two short, standalone presses of the chosen modifier. No key codes or text are needed.
public struct OptionToggle: Sendable {
    public private(set) var showWorkspaces = true
    private var held = false
    private var down: Double?
    private var firstRelease: Double?

    private let doubleTapInterval: Double

    public init(doubleTapMS: Int = 450, startupHidden: Bool = false) {
        showWorkspaces = !startupHidden
        doubleTapInterval = Double(doubleTapMS) / 1_000
    }

    private var previousTick: Double?
    private var pressBoundary: Double?

    /// Keep the short sampling interval, but query event ages only on release.
    /// Include the gap between taps and the sampling interval before the press.
    public mutating func tick(pressed: Bool, chord: Bool, at time: Double, inputAge: () -> Double) {
        defer { previousTick = time }
        if pressed && !held { pressBoundary = previousTick ?? time }
        if let firstRelease, time - firstRelease > doubleTapInterval { self.firstRelease = nil }
        var interrupted = chord
        if held && !pressed, let down {
            let start = firstRelease ?? pressBoundary ?? down
            interrupted = interrupted || inputAge() <= time - start
        }
        sample(option: pressed, interrupted: interrupted, at: time)
    }

    public mutating func sample(option: Bool, interrupted: Bool = false, at time: Double) {
        defer { held = option }
        if interrupted {
            down = nil
            firstRelease = nil
            return
        }
        guard option != held else { return }
        if option {
            down = time
            return
        }
        defer { down = nil }
        guard let down, time - down <= 0.30 else {
            firstRelease = nil
            return
        }
        if let firstRelease, time - firstRelease <= doubleTapInterval {
            showWorkspaces.toggle()
            self.firstRelease = nil
        } else {
            firstRelease = time
        }
    }
}
