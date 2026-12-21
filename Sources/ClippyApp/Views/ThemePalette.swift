import AppKit
import ClippyCore
import SwiftUI

extension ClippyTheme {
    var accent: Color {
        switch self {
        case .cobalt: return Color(red: 0.18, green: 0.48, blue: 0.96)
        case .coral: return Color(red: 0.91, green: 0.34, blue: 0.31)
        case .amber: return Color(red: 0.82, green: 0.50, blue: 0.04)
        case .mint: return Color(red: 0.10, green: 0.64, blue: 0.47)
        case .violet: return Color(red: 0.47, green: 0.35, blue: 0.94)
        case .rose: return Color(red: 0.85, green: 0.27, blue: 0.52)
        case .graphite: return Color(red: 0.33, green: 0.39, blue: 0.47)
        }
    }

    var gradientTop: Color {
        switch self {
        case .cobalt: return Color(red: 0.29, green: 0.58, blue: 0.99)
        case .coral: return Color(red: 0.96, green: 0.46, blue: 0.40)
        case .amber: return Color(red: 0.94, green: 0.64, blue: 0.14)
        case .mint: return Color(red: 0.18, green: 0.76, blue: 0.57)
        case .violet: return Color(red: 0.59, green: 0.47, blue: 0.99)
        case .rose: return Color(red: 0.93, green: 0.39, blue: 0.63)
        case .graphite: return Color(red: 0.45, green: 0.52, blue: 0.61)
        }
    }

    var gradientBottom: Color {
        switch self {
        case .cobalt: return Color(red: 0.13, green: 0.38, blue: 0.84)
        case .coral: return Color(red: 0.80, green: 0.24, blue: 0.23)
        case .amber: return Color(red: 0.73, green: 0.42, blue: 0.02)
        case .mint: return Color(red: 0.07, green: 0.52, blue: 0.38)
        case .violet: return Color(red: 0.37, green: 0.25, blue: 0.82)
        case .rose: return Color(red: 0.74, green: 0.19, blue: 0.43)
        case .graphite: return Color(red: 0.24, green: 0.29, blue: 0.36)
        }
    }

    var nsAccent: NSColor {
        switch self {
        case .cobalt: return NSColor(calibratedRed: 0.18, green: 0.48, blue: 0.96, alpha: 1)
        case .coral: return NSColor(calibratedRed: 0.91, green: 0.34, blue: 0.31, alpha: 1)
        case .amber: return NSColor(calibratedRed: 0.82, green: 0.50, blue: 0.04, alpha: 1)
        case .mint: return NSColor(calibratedRed: 0.10, green: 0.64, blue: 0.47, alpha: 1)
        case .violet: return NSColor(calibratedRed: 0.47, green: 0.35, blue: 0.94, alpha: 1)
        case .rose: return NSColor(calibratedRed: 0.85, green: 0.27, blue: 0.52, alpha: 1)
        case .graphite: return NSColor(calibratedRed: 0.33, green: 0.39, blue: 0.47, alpha: 1)
        }
    }

    /// High-contrast foreground accent for small text, icons, timestamps, and pills on Clippy's frosted surfaces.
    func readableAccent(for colorScheme: ColorScheme) -> Color {
        if colorScheme == .dark {
            switch self {
            case .cobalt: return Color(red: 0.44, green: 0.70, blue: 1.00)
            case .coral: return Color(red: 1.00, green: 0.54, blue: 0.50)
            case .amber: return Color(red: 1.00, green: 0.74, blue: 0.28)
            case .mint: return Color(red: 0.28, green: 0.87, blue: 0.67)
            case .violet: return Color(red: 0.70, green: 0.60, blue: 1.00)
            case .rose: return Color(red: 1.00, green: 0.48, blue: 0.69)
            case .graphite: return Color(red: 0.78, green: 0.84, blue: 0.90)
            }
        } else {
            switch self {
            case .cobalt: return Color(red: 0.11, green: 0.35, blue: 0.78)
            case .coral: return Color(red: 0.74, green: 0.20, blue: 0.19)
            case .amber: return Color(red: 0.62, green: 0.35, blue: 0.00)
            case .mint: return Color(red: 0.05, green: 0.45, blue: 0.32)
            case .violet: return Color(red: 0.34, green: 0.22, blue: 0.78)
            case .rose: return Color(red: 0.68, green: 0.15, blue: 0.38)
            case .graphite: return Color(red: 0.22, green: 0.27, blue: 0.33)
            }
        }
    }

    /// Small Retina-crisp circular swatch for AppKit context & menu bar menus.
    func menuSwatchImage(diameter: CGFloat = 11) -> NSImage {
        let color = nsAccent
        let image = NSImage(size: NSSize(width: diameter, height: diameter), flipped: false) { bounds in
            let rect = bounds.insetBy(dx: 0.75, dy: 0.75)
            color.setFill()
            NSBezierPath(ovalIn: rect).fill()
            NSColor.black.withAlphaComponent(0.20).setStroke()
            let border = NSBezierPath(ovalIn: rect)
            border.lineWidth = 0.75
            border.stroke()
            return true
        }
        image.isTemplate = false
        return image
    }
}
