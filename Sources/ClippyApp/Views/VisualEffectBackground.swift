import AppKit
import SwiftUI

/// Resolves directly to SwiftUI's native `@propertyWrapper struct State<Value>`, avoiding
/// the macOS 27.2 `SwiftUIMacros.StateMacro` plugin lookup when building with Command Line Tools.
typealias ViewState<Value> = SwiftUI.State<Value>

struct VisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
    var state: NSVisualEffectView.State = .active
    var cornerRadius: CGFloat = 16

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = state
        view.wantsLayer = true
        view.layer?.cornerRadius = cornerRadius
        view.layer?.masksToBounds = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = state
        nsView.layer?.cornerRadius = cornerRadius
    }
}

/// High-contrast frosted macOS surface that preserves subtle native blur without ever
/// washing out into muddy gray when floating over bright white documents in Dark Mode
/// (or dark windows in Light Mode).
struct ClippySurfaceBackground: View {
    var cornerRadius: CGFloat = 16
    var material: NSVisualEffectView.Material = .hudWindow
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            VisualEffectBackground(
                material: material,
                blendingMode: .behindWindow,
                state: .active,
                cornerRadius: cornerRadius
            )

            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(
                    colorScheme == .dark
                        ? Color(red: 0.105, green: 0.115, blue: 0.140).opacity(0.88)
                        : Color(red: 0.985, green: 0.988, blue: 0.994).opacity(0.92)
                )
        }
    }
}

/// Transparent AppKit hit-area enabling native window dragging from the overlay header bar.
struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> DragHandleNSView {
        DragHandleNSView()
    }

    func updateNSView(_ nsView: DragHandleNSView, context: Context) {}

    final class DragHandleNSView: NSView {
        override var mouseDownCanMoveWindow: Bool { false }

        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }
}
