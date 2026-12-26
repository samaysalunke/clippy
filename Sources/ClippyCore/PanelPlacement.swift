import CoreGraphics
import Foundation

public enum OverlayAnchorEdge: Equatable, Sendable {
    /// Overlay grows/shrinks upward while keeping its bottom edge anchored.
    case bottom
    /// Overlay grows/shrinks downward while keeping its top edge anchored.
    case top
}

public struct OverlayPlacement: Equatable, Sendable {
    public let frame: CGRect
    public let anchorEdge: OverlayAnchorEdge

    public init(frame: CGRect, anchorEdge: OverlayAnchorEdge) {
        self.frame = frame
        self.anchorEdge = anchorEdge
    }
}

public enum PanelPlacement {
    public static let defaultEdgeInset: CGFloat = 20
    public static let clampMargin: CGFloat = 12
    public static let companionMargin: CGFloat = 8
    public static let companionGap: CGFloat = 12

    public static func defaultCompanionOrigin(
        in visibleFrame: CGRect,
        companionSize: CGSize
    ) -> CGPoint {
        let raw = CGPoint(
            x: visibleFrame.maxX - companionSize.width - defaultEdgeInset,
            y: visibleFrame.minY + defaultEdgeInset
        )
        return clampCompanionOrigin(raw, companionSize: companionSize, in: visibleFrame)
    }

    public static func clampCompanionOrigin(
        _ origin: CGPoint,
        companionSize: CGSize,
        in visibleFrame: CGRect
    ) -> CGPoint {
        let minX = visibleFrame.minX + companionMargin
        let maxX = max(minX, visibleFrame.maxX - companionSize.width - companionMargin)
        let minY = visibleFrame.minY + companionMargin
        let maxY = max(minY, visibleFrame.maxY - companionSize.height - companionMargin)

        return CGPoint(
            x: min(max(origin.x, minX), maxX),
            y: min(max(origin.y, minY), maxY)
        )
    }

    /// Computes initial overlay frame and resize anchor edge.
    /// - When `companionFrame` is `nil` (Hidden Companion mode), opens in the bottom-right corner with `.bottom` anchor.
    /// - When `companionFrame` is present, opens cleanly above (`.bottom` anchor) or below (`.top` anchor) with a 12pt gap.
    public static func overlayPlacement(
        size: CGSize,
        anchoredTo companionFrame: CGRect?,
        in visibleFrame: CGRect
    ) -> OverlayPlacement {
        let clampedSize = CGSize(
            width: min(size.width, max(200, visibleFrame.width - clampMargin * 2)),
            height: min(size.height, max(120, visibleFrame.height - clampMargin * 2))
        )

        guard let companion = companionFrame else {
            let origin = clampOrigin(
                CGPoint(
                    x: visibleFrame.maxX - clampedSize.width - defaultEdgeInset,
                    y: visibleFrame.minY + defaultEdgeInset
                ),
                size: clampedSize,
                in: visibleFrame
            )
            return OverlayPlacement(
                frame: CGRect(origin: origin, size: clampedSize),
                anchorEdge: .bottom
            )
        }

        let spaceAbove = visibleFrame.maxY - companion.maxY - companionGap - clampMargin
        let spaceBelow = companion.minY - visibleFrame.minY - companionGap - clampMargin

        let placeAbove: Bool
        if spaceAbove >= clampedSize.height {
            placeAbove = true
        } else if spaceBelow >= clampedSize.height {
            placeAbove = false
        } else {
            placeAbove = spaceAbove >= spaceBelow
        }

        let rawY: CGFloat
        let anchorEdge: OverlayAnchorEdge
        if placeAbove {
            rawY = companion.maxY + companionGap
            anchorEdge = .bottom
        } else {
            rawY = companion.minY - companionGap - clampedSize.height
            anchorEdge = .top
        }

        let rawX: CGFloat
        if companion.midX >= visibleFrame.midX {
            rawX = companion.maxX - clampedSize.width
        } else {
            rawX = companion.minX
        }

        let origin = clampOrigin(CGPoint(x: rawX, y: rawY), size: clampedSize, in: visibleFrame)
        return OverlayPlacement(
            frame: CGRect(origin: origin, size: clampedSize),
            anchorEdge: anchorEdge
        )
    }

    /// Places the current-task label beside the character, on the side facing the middle of the screen.
    public static func nowLabelFrame(
        size: CGSize,
        companionFrame: CGRect,
        companionDiameter: CGFloat,
        in visibleFrame: CGRect
    ) -> CGRect {
        let gap: CGFloat = 8
        let reach = companionDiameter / 2 + gap
        let x = companionFrame.midX >= visibleFrame.midX
            ? companionFrame.midX - reach - size.width
            : companionFrame.midX + reach
        return CGRect(x: x, y: companionFrame.midY - size.height / 2, width: size.width, height: size.height)
    }

    /// Resizes an open overlay while preserving its anchor edge (grows upward for `.bottom`, downward for `.top`).
    public static func resizedOverlayFrame(
        currentFrame: CGRect,
        newSize: CGSize,
        anchorEdge: OverlayAnchorEdge,
        in visibleFrame: CGRect
    ) -> CGRect {
        let clampedSize = CGSize(
            width: min(newSize.width, max(200, visibleFrame.width - clampMargin * 2)),
            height: min(newSize.height, max(120, visibleFrame.height - clampMargin * 2))
        )

        let rawY: CGFloat
        switch anchorEdge {
        case .bottom:
            rawY = currentFrame.minY
        case .top:
            rawY = currentFrame.maxY - clampedSize.height
        }

        let origin = clampOrigin(
            CGPoint(x: currentFrame.minX, y: rawY),
            size: clampedSize,
            in: visibleFrame
        )
        return CGRect(origin: origin, size: clampedSize)
    }

    private static func clampOrigin(
        _ origin: CGPoint,
        size: CGSize,
        in visibleFrame: CGRect
    ) -> CGPoint {
        let minX = visibleFrame.minX + clampMargin
        let maxX = max(minX, visibleFrame.maxX - size.width - clampMargin)
        let minY = visibleFrame.minY + clampMargin
        let maxY = max(minY, visibleFrame.maxY - size.height - clampMargin)

        return CGPoint(
            x: min(max(origin.x, minX), maxX),
            y: min(max(origin.y, minY), maxY)
        )
    }
}
