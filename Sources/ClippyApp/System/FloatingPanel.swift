import AppKit

/// Small transparent borderless panel hosting the floating companion badge.
/// Never steals keyboard focus; tracks screen-coordinate mouse drags without SwiftUI jitter.
@MainActor
final class CompanionPanel: NSPanel {
    var onClick: (@MainActor () -> Void)?
    var onDragMoved: (@MainActor (CGPoint) -> Void)?
    var onDragEnded: (@MainActor (CGPoint) -> Void)?
    var contextMenuProvider: (@MainActor () -> NSMenu)?

    private var isTrackingDrag = false
    private var dragStartMouseLocation: CGPoint = .zero
    private var dragStartWindowOrigin: CGPoint = .zero
    private var exceededDragThreshold = false
    private let dragThreshold: CGFloat = 4

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isMovable = false
        isMovableByWindowBackground = false
        hidesOnDeactivate = false
        animationBehavior = .none
        ignoresMouseEvents = false
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            isTrackingDrag = true
            exceededDragThreshold = false
            dragStartMouseLocation = NSEvent.mouseLocation
            dragStartWindowOrigin = frame.origin
            return

        case .leftMouseDragged where isTrackingDrag:
            let currentMouse = NSEvent.mouseLocation
            let dx = currentMouse.x - dragStartMouseLocation.x
            let dy = currentMouse.y - dragStartMouseLocation.y
            if !exceededDragThreshold && hypot(dx, dy) >= dragThreshold {
                exceededDragThreshold = true
            }
            if exceededDragThreshold {
                let targetOrigin = CGPoint(
                    x: dragStartWindowOrigin.x + dx,
                    y: dragStartWindowOrigin.y + dy
                )
                setFrameOrigin(targetOrigin)
                onDragMoved?(targetOrigin)
            }
            return

        case .leftMouseUp where isTrackingDrag:
            isTrackingDrag = false
            if exceededDragThreshold {
                onDragEnded?(frame.origin)
            } else {
                onClick?()
            }
            exceededDragThreshold = false
            return

        case .rightMouseDown:
            if let menu = contextMenuProvider?(), let contentView {
                NSMenu.popUpContextMenu(menu, with: event, for: contentView)
                return
            }
            super.sendEvent(event)

        default:
            super.sendEvent(event)
        }
    }
}

/// Key-capable floating overlay card for Quick Add, Checklist, and inline Settings.
@MainActor
final class OverlayPanel: NSPanel {
    var onEscapePressed: (@MainActor () -> Void)?
    var onKeyEquivalent: (@MainActor (NSEvent) -> Bool)?

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        isMovable = false
        isMovableByWindowBackground = false
        hidesOnDeactivate = false
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onEscapePressed?()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if let handler = onKeyEquivalent, handler(event) {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

/// Non-activating floating speech bubble panel anchored right next to Clippy for timers, reminders, and meeting whispers.
@MainActor
final class SpeechBubblePanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        isMovable = false
        isMovableByWindowBackground = false
        hidesOnDeactivate = false
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
