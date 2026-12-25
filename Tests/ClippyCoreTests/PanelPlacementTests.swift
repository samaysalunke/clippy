import Foundation
import ClippyCore
import CoreGraphics
import Testing

@Suite("PanelPlacement")
struct PanelPlacementTests {
    let screen = CGRect(x: 0, y: 40, width: 1440, height: 835) // Typical MacBook visibleFrame above Dock & below menu bar
    let companionSize = CGSize(width: 84, height: 84)
    let overlaySize = CGSize(width: 340, height: 200)

    @Test("Default companion origin sits in bottom-right safe inset")
    func defaultCompanionBottomRight() {
        let origin = PanelPlacement.defaultCompanionOrigin(in: screen, companionSize: companionSize)
        #expect(origin.x == screen.maxX - companionSize.width - PanelPlacement.defaultEdgeInset)
        #expect(origin.y == screen.minY + PanelPlacement.defaultEdgeInset)
    }

    @Test("Hidden companion falls back to bottom-right corner with bottom anchor")
    func hiddenCompanionBottomRight() {
        let placement = PanelPlacement.overlayPlacement(
            size: overlaySize,
            anchoredTo: nil,
            in: screen
        )
        #expect(placement.anchorEdge == .bottom)
        #expect(placement.frame.maxX == screen.maxX - PanelPlacement.defaultEdgeInset)
        #expect(placement.frame.minY == screen.minY + PanelPlacement.defaultEdgeInset)
    }

    @Test("Anchors above bottom-right companion with bottom anchor edge")
    func companionBottomRightAnchorsAbove() {
        let companion = CGRect(x: 1336, y: 60, width: 84, height: 84)
        let placement = PanelPlacement.overlayPlacement(
            size: overlaySize,
            anchoredTo: companion,
            in: screen
        )
        #expect(placement.anchorEdge == .bottom)
        #expect(placement.frame.minY == companion.maxY + PanelPlacement.companionGap)
        #expect(placement.frame.maxX <= screen.maxX - PanelPlacement.clampMargin)
    }

    @Test("Anchors below top-left companion with top anchor edge")
    func companionTopLeftAnchorsBelow() {
        let companion = CGRect(x: 20, y: screen.maxY - 96, width: 84, height: 84)
        let placement = PanelPlacement.overlayPlacement(
            size: overlaySize,
            anchoredTo: companion,
            in: screen
        )
        #expect(placement.anchorEdge == .top)
        #expect(placement.frame.maxY == companion.minY - PanelPlacement.companionGap)
        #expect(placement.frame.minX >= screen.minX + PanelPlacement.clampMargin)
    }

    @Test("Handles negative-origin secondary monitor coordinates cleanly")
    func secondaryMonitorNegativeCoordinates() {
        let leftMonitor = CGRect(x: -1920, y: 0, width: 1920, height: 1055)
        let companion = CGRect(x: -1900, y: 20, width: 84, height: 84)
        let placement = PanelPlacement.overlayPlacement(
            size: overlaySize,
            anchoredTo: companion,
            in: leftMonitor
        )
        #expect(placement.frame.minX >= leftMonitor.minX + PanelPlacement.clampMargin)
        #expect(placement.frame.maxX <= leftMonitor.maxX - PanelPlacement.clampMargin)
        #expect(placement.frame.minY >= leftMonitor.minY + PanelPlacement.clampMargin)
        #expect(placement.frame.maxY <= leftMonitor.maxY - PanelPlacement.clampMargin)
    }

    @Test("Anchor-preserving resize grows upward for bottom anchor and downward for top anchor")
    func anchorPreservingResize() {
        let bottomFrame = CGRect(x: 1080, y: 156, width: 340, height: 180)
        let grownUp = PanelPlacement.resizedOverlayFrame(
            currentFrame: bottomFrame,
            newSize: CGSize(width: 340, height: 320),
            anchorEdge: .bottom,
            in: screen
        )
        #expect(grownUp.minY == bottomFrame.minY)
        #expect(grownUp.height == 320)

        let topFrame = CGRect(x: 20, y: 560, width: 340, height: 180)
        let grownDown = PanelPlacement.resizedOverlayFrame(
            currentFrame: topFrame,
            newSize: CGSize(width: 340, height: 320),
            anchorEdge: .top,
            in: screen
        )
        #expect(grownDown.maxY == topFrame.maxY)
        #expect(grownDown.height == 320)
    }

    @Test("Companion size defaults to small and persists")
    @MainActor
    func companionSizePreference() {
        let name = "clippy-size-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let prefs = AppPreferences(defaults: defaults)
        #expect(prefs.companionSize == .small)
        prefs.companionSize = .large
        #expect(AppPreferences(defaults: defaults).companionSize == .large)
    }
}
