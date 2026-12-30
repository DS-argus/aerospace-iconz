import Foundation
import Testing
@testable import AeroSpaceIconz

@MainActor @Test func diagnosticsReportKeepsLastSuccessAndOmitsPrivateText() {
    let model = Diagnostics()
    model.record(.milliseconds(23))
    model.record(nil)
    model.gap = .failed
    model.versions = AeroVersions("aerospace CLI client version: /Users/private\nAeroSpace.app server version: 0.23.0-Beta Secret")
    let report = model.report(insets: [37, 0], separateSpaces: false)
    #expect(report.contains("Unavailable"))
    #expect(report.contains("23 ms"))
    #expect(report.contains("37 pt"))
    #expect(report.contains("0 pt"))
    #expect(report.contains("0.23.0-Beta"))
    #expect(report.contains("Failed"))
    #expect(!report.contains("private"))
    #expect(!report.contains("Secret"))
}

@MainActor @Test func diagnosticsSeparateSystemInsetsFromReservedSpace() {
    let model = Diagnostics()
    model.gap = .confirmed(30)
    let applied = model.report(insets: [30, 4], separateSpaces: false)
    #expect(applied.contains("Display 2 top inset: 4 pt"))
    #expect(applied.contains("Applied (+30 pt)"))
    model.gap = .confirmed(0)
    let released = model.report(insets: [30], separateSpaces: true)
    #expect(released.contains("No reservation (0 pt)"))
    #expect(!released.contains("Display 2"))
}

@MainActor @Test func diagnosticsIdentifyHiddenSecondaryPanel() {
    let model = Diagnostics()
    model.panels = { [1: PanelSnapshot(visible: false, fullScreen: true, standalone: true, aligned: false)] }
    let text = model.report(insets: [30, 0], separateSpaces: false)
    #expect(text.contains("Display 2 panel: standalone, hidden, full screen, displaced"))
    #expect(!text.contains("Primary panel:"))
}
