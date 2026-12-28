import AppKit
import IconzCore

extension NSColor {
    /// Settings use six sRGB hexadecimal digits with an optional leading '#'.
    convenience init?(iconzHex: String) {
        let digits = iconzHex.dropFirst(iconzHex.hasPrefix("#") ? 1 : 0)
        guard digits.utf8.count == 6, digits.allSatisfy(\.isHexDigit),
              let value = UInt32(digits, radix: 16) else { return nil }
        self.init(srgbRed: CGFloat(value >> 16) / 255,
                  green: CGFloat((value >> 8) & 255) / 255,
                  blue: CGFloat(value & 255) / 255, alpha: 1)
    }
}

/// Draws a `PillLayout` into one image for the workspace strip. All positions come
/// from the layout; this only paints.
@MainActor
struct PillRenderer {
    let config: Config
    let icons: IconCache

    let font: NSFont

    init(config: Config, icons: IconCache) {
        self.config = config
        self.icons = icons
        let prefs = config.preferences
        let custom = prefs.font == "System" ? nil : NSFontManager.shared.font(
            withFamily: prefs.font, traits: prefs.bold ? .boldFontMask : [],
            weight: prefs.bold ? 9 : 5, size: config.labelFontSize
        )
        let requested = custom ?? .monospacedDigitSystemFont(
            ofSize: config.labelFontSize, weight: NSFont.Weight(config.labelFontWeight)
        )
        // Use the same fitted font for text measurement and drawing, even on a short strip.
        let line = ceil(requested.ascender) - floor(requested.descender) + max(0, requested.leading)
        let height = config.layout.metrics.pillHeight
        if line > height {
            font = NSFontManager.shared.convert(requested, toSize: floor(requested.pointSize * height / line))
        } else {
            font = requested
        }
    }

    func measure(_ text: String) -> Double {
        ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }

    func layout(for state: BarState) -> PillLayout {
        PillLayout(state: state, config: config.layout, measure: measure)
    }

    struct Rendered {
        var image: NSImage
        /// Some app's icon wasn't available yet, so the generic one was drawn instead.
        var isMissingIcons: Bool
    }

    func image(for layout: PillLayout) -> Rendered {
        let found = layout.pills.map { $0.icons.map { icons.icon(for: $0) } }
        let images = found.map { $0.map { $0 ?? icons.fallback } }
        return Rendered(image: draw(layout, icons: images), isMissingIcons: found.joined().contains(nil))
    }

    private func draw(_ layout: PillLayout, icons images: [[NSImage]]) -> NSImage {
        let metrics = config.layout.metrics
        let size = NSSize(width: max(layout.totalWidth, 1), height: metrics.pillHeight)
        let font = font
        let config = config

        let prefs = config.preferences
        let inactiveText = NSColor(iconzHex: prefs.inactiveText) ?? .labelColor
        let activeText = NSColor(iconzHex: prefs.activeText) ?? .white
        let activeFill = NSColor(iconzHex: prefs.activeBackground) ?? .controlAccentColor
        let border = NSColor(iconzHex: prefs.activeBorder) ?? .separatorColor
        let image = NSImage(size: size, flipped: false) { _ in
            let style = config.layout.style
            let segmented = style == .segmented
            if segmented, let first = layout.pills.firstIndex(where: { $0.workspace != nil }) {
                // Keep a leading mode badge independent from the continuous track.
                let start = layout.frames[first].x
                let track = NSRect(x: start, y: 0, width: layout.totalWidth - start, height: size.height)
                NSColor.labelColor.withAlphaComponent(0.12).setFill()
                NSBezierPath(roundedRect: track, xRadius: metrics.cornerRadius, yRadius: metrics.cornerRadius).fill()
                NSColor.labelColor.withAlphaComponent(0.28).setFill()
                for slot in layout.frames.indices where slot > first {
                    guard layout.pills[slot].emphasis == .none, layout.pills[slot - 1].emphasis == .none else { continue }
                    NSRect(x: layout.frames[slot].x - 0.5, y: size.height * 0.2,
                           width: 1, height: size.height * 0.6).fill()
                }
            }
            for (index, pill) in layout.pills.enumerated() {
                let frame = layout.frames[index]
                let rect = NSRect(x: frame.x, y: 0, width: frame.width, height: metrics.pillHeight)
                // Inset by half the stroke so an outline stays inside the image.
                let unfilled = pill.emphasis == .fill && (style == .underline || style == .minimal)
                let width = pill.emphasis == .fill && !unfilled ? Double(prefs.activeBorderWidth)
                    : (pill.emphasis == .outline ? config.visibleStrokeWidth : 0)
                let inset = min(width / 2, rect.width / 2, rect.height / 2)
                let path = NSBezierPath(roundedRect: rect.insetBy(dx: inset, dy: inset),
                                        xRadius: metrics.cornerRadius, yRadius: metrics.cornerRadius)
                let accent = pill.workspace.flatMap { prefs.accents[$0.rawValue] }.flatMap(NSColor.init(iconzHex:))
                var textColor = accent ?? inactiveText
                switch pill.emphasis {
                case .fill where unfilled:
                    // The configured active text contrasts with the fill, not necessarily with
                    // the menu bar. Use the native label for both text and focused-app marks.
                    textColor = .labelColor
                    let marker: NSRect
                    if style == .underline {
                        marker = NSRect(x: rect.minX + 1, y: 0, width: max(1, rect.width - 2), height: 2)
                    } else {
                        marker = NSRect(x: rect.minX + 1, y: rect.height * 0.2, width: 2.5, height: rect.height * 0.6)
                    }
                    (accent ?? activeFill).setFill()
                    NSBezierPath(roundedRect: marker, xRadius: 1, yRadius: 1).fill()
                case .fill:
                    (accent ?? activeFill).setFill()
                    path.fill()
                    if width > 0 {
                        border.setStroke()
                        path.lineWidth = width
                        path.stroke()
                    }
                    textColor = activeText
                case .outline:
                    if config.visibleStrokeWidth > 0 {
                        textColor.withAlphaComponent(config.visibleStrokeAlpha).setStroke()
                        path.lineWidth = config.visibleStrokeWidth
                        path.stroke()
                    }
                case .badge:
                    NSColor.systemOrange.setFill()
                    path.fill()
                    textColor = .white
                case .none:
                    break
                }

                // Keep the app indicator distinct from the workspace rule below it.
                let lift = style == .underline && pill.workspace != nil
                    ? min(1.5, (metrics.pillHeight - metrics.iconSize) / 2) : 0
                drawText(pill.label, at: frame.labelX, height: metrics.pillHeight, font: font, color: textColor)
                let dimOthers = prefs.indicator == "Dim others" && pill.icons.contains(where: \.isFocused)
                for (slot, icon) in images[index].enumerated() {
                    let x = frame.iconXs[slot]
                    let y = (metrics.pillHeight - metrics.iconSize) / 2 + lift
                    let box = NSRect(x: x, y: y, width: metrics.iconSize, height: metrics.iconSize)
                    let selected = pill.icons[slot].isFocused
                    if selected {
                        let ring = NSBezierPath(roundedRect: box, xRadius: 4, yRadius: 4)
                        switch prefs.indicator {
                        case "Background": textColor.withAlphaComponent(0.3).setFill(); ring.fill()
                        case "Border": textColor.setStroke(); ring.lineWidth = 1; ring.stroke()
                        default: break
                        }
                    }
                    let opacity = pill.emphasis != .fill ? prefs.inactiveOpacity : (dimOthers && !selected ? 0.4 : 1)
                    icon.draw(in: box, from: .zero, operation: .sourceOver, fraction: opacity)
                    if selected && (prefs.indicator == "Dot" || prefs.indicator == "Underline") {
                        let w = prefs.indicator == "Dot" ? 3.0 : metrics.iconSize * 0.58
                        let h = prefs.indicator == "Dot" ? 3.0 : 1.75
                        let markY = style == .underline ? 3 : max(1, width)
                        let mark = NSRect(x: box.midX - w / 2, y: markY, width: w, height: h)
                        textColor.setFill()
                        NSBezierPath(roundedRect: mark, xRadius: h / 2, yRadius: h / 2).fill()
                    }
                }
                if let overflow = pill.overflowLabel, let x = frame.overflowX {
                    drawText(overflow, at: x, height: metrics.pillHeight, font: font,
                             color: textColor.withAlphaComponent(config.overflowLabelAlpha))
                }
            }
            return true
        }
        guard layout.isDimmed else { return image }
        return NSImage(size: size, flipped: false) { rect in
            image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: config.unavailableAlpha)
            return true
        }
    }
}

/// Draws `text` vertically centered in a row of `height`, starting at `x`.
private func drawText(_ text: String, at x: Double, height: Double, font: NSFont, color: NSColor) {
    let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
    let size = (text as NSString).size(withAttributes: attributes)
    (text as NSString).draw(at: NSPoint(x: x, y: (height - size.height) / 2), withAttributes: attributes)
}
