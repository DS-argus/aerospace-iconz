import Foundation
import IconzCore
import Testing
@testable import AeroSpaceIconz

@MainActor @Suite struct GapReservationTests {
    private let original = "gaps.outer.top =        5 # original\n"

    @Test func diagnosticsOnlyConfirmLatestRequest() async {
        var next: (() -> Void)?
        let gaps = GapReservation { amount in
            if amount == 30 { next?() }
        }
        next = { [weak gaps] in gaps?.request(0) }
        var confirmed: [Int?] = []
        gaps.onStatus = { [weak gaps] _ in confirmed.append(gaps?.applied) }
        gaps.request(30)
        await gaps.worker?.value
        #expect(confirmed == [0])
    }
    @Test(arguments: [false, true]) func failedRestoreIsRetried(onQuit: Bool) async {
        var attempts: [Int] = []
        let gaps = GapReservation { amount in
            attempts.append(amount)
            if attempts.count == 2 { throw CocoaError(.fileWriteUnknown) }
        }
        gaps.request(30)
        await gaps.worker?.value
        gaps.request(0)
        await gaps.worker?.value
        if !onQuit {
            gaps.request(0)
            await gaps.worker?.value
        }
        await gaps.releaseBeforeQuit()
        #expect(attempts == [30, 0, 0])
    }

    @Test func quitSupersedesQueuedReservation() async {
        var attempts: [Int] = []
        let gaps = GapReservation { amount in
            attempts.append(amount)
            await Task.yield()
        }
        gaps.request(30)
        await gaps.releaseBeforeQuit()
        #expect(attempts == [0])
    }
    @Test func secondaryHeightUsesThePrimaryMenuAndOnlyReservesMissingSpace() {
        #expect(DisplayPlacement.reservation(display: "all", enabled: true, separateSpaces: false,
                                            reserved: [30, 0]) == 30)
        #expect(DisplayPlacement.reservation(display: "all", enabled: true, separateSpaces: false,
                                            reserved: [33, 0]) == 33)
        #expect(DisplayPlacement.reservation(display: "all", enabled: true, separateSpaces: true,
                                            reserved: [30, 30]) == 0)
        for heights in [[30.0], [30, 30]] {
            #expect(DisplayPlacement.reservation(display: "all", enabled: true, separateSpaces: false,
                                                reserved: heights) == 0)
        }
        #expect(DisplayPlacement.reservation(display: "primary", enabled: true, separateSpaces: false,
                                            reserved: [30, 0]) == 0)
        #expect(DisplayPlacement.reservation(display: "all", enabled: false, separateSpaces: false,
                                            reserved: [30, 0]) == 0)
    }

    @Test func reversibleUpdatesDoNotStack() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        try original.write(to: file, atomically: true, encoding: .utf8)
        var loads = 0
        for reserve in [30, 30, 0, 0] {
            try await GapReservation.update(file, reserve: reserve, backup: nil) { if !$0 { loads += 1 } }
        }
        #expect(try String(contentsOf: file, encoding: .utf8) == original)
        #expect(loads == 2)
    }

    @Test func failedValidationRollsBackUnlessAnEditorAlreadyChangedIt() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        for concurrent in [false, true] {
            try original.write(to: file, atomically: true, encoding: .utf8)
            do {
                try await GapReservation.update(file, reserve: 30, backup: nil) { dryRun in
                    if concurrent { try "new edit".write(to: file, atomically: true, encoding: .utf8) }
                    throw CocoaError(.fileReadCorruptFile)
                }
                Issue.record("Unexpected successful validation")
            } catch {}
            #expect(try String(contentsOf: file, encoding: .utf8) == (concurrent ? "new edit" : original))
        }
    }
}
