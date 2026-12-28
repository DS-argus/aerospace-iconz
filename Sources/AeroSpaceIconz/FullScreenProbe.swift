import AppKit

enum FullScreenProbe {
    // A notched fullscreen Space can have a black backing window at layer -1
    // while the browser's content starts *below* the camera housing.
    static func covers(_ display: CGRect, window: CGRect, layer: Int) -> Bool {
        guard layer == 0 || layer == -1 else { return false }
        return abs(display.minX - window.minX) <= 1 && abs(display.minY - window.minY) <= 1 &&
            abs(display.width - window.width) <= 1 && abs(display.height - window.height) <= 1
    }

    /// Read geometry only, never pixels or window titles. Both frames are in CG coordinates.
    @MainActor static func displays() -> Set<CGDirectDisplayID> {
        let screens = NSScreen.screens.compactMap {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
        }
        let rows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                              kCGNullWindowID) as? [[String: Any]] ?? []
        var result: Set<CGDirectDisplayID> = []
        for row in rows {
            guard let layer = row[kCGWindowLayer as String] as? Int, layer == 0 || layer == -1,
                  let bounds = row[kCGWindowBounds as String] as? [String: Any],
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                  (row[kCGWindowAlpha as String] as? Double ?? 1) > 0 else { continue }
            for screen in screens where covers(CGDisplayBounds(screen), window: rect, layer: layer) {
                result.insert(screen)
            }
        }
        return result
    }
}
