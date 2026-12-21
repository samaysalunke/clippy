import AppKit
import Carbon.HIToolbox
import ClippyCore
import SwiftUI

struct ShortcutRecorderView: View {
    let coordinator: WindowCoordinator

    @ViewState private var localMonitor: Any?
    @ViewState private var localValidationHint: String?

    private var accentColor: Color { coordinator.preferences.theme.accent }

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack(spacing: 6) {
                Button {
                    if coordinator.isRecordingShortcut {
                        stopRecording()
                    } else {
                        startRecording()
                    }
                } label: {
                    HStack(spacing: 5) {
                        if coordinator.isRecordingShortcut {
                            Circle()
                                .fill(accentColor)
                                .frame(width: 6, height: 6)
                            Text("Press keys…")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(accentColor)
                        } else {
                            Text(coordinator.preferences.hotKey.displayString)
                                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.primary)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4.5)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(
                                coordinator.isRecordingShortcut
                                    ? accentColor.opacity(0.14)
                                    : Color.primary.opacity(0.08)
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(
                                coordinator.isRecordingShortcut ? accentColor.opacity(0.6) : .clear,
                                lineWidth: 1
                            )
                    )
                }
                .buttonStyle(.plain)

                if coordinator.preferences.hotKey != .default && !coordinator.isRecordingShortcut {
                    Button("Reset") {
                        localValidationHint = nil
                        coordinator.resetHotKeyToDefault()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                }
            }

            if let hint = localValidationHint ?? coordinator.hotKeyErrorMessage {
                Text(hint)
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color.orange)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onChange(of: coordinator.isRecordingShortcut) { _, isRecording in
            if !isRecording {
                removeMonitor()
            }
        }
        .onDisappear {
            stopRecording()
        }
    }

    private func startRecording() {
        localValidationHint = nil
        coordinator.beginShortcutRecording()
        removeMonitor()

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == UInt16(kVK_Escape) {
                stopRecording()
                return nil
            }

            let modifiers = carbonModifiers(from: event.modifierFlags)
            let candidate = HotKeySpec(
                keyCode: UInt32(event.keyCode),
                carbonModifiers: modifiers
            )

            guard candidate.isValid else {
                localValidationHint = "Include ⌘, ⌥, or ⌃ plus a letter, number, or Space."
                return nil
            }

            localValidationHint = nil
            removeMonitor()
            _ = coordinator.applyNewHotKey(candidate)
            return nil
        }
    }

    private func stopRecording() {
        removeMonitor()
        coordinator.endShortcutRecording()
    }

    private func removeMonitor() {
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
    }

    private func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        let clean = flags.intersection(.deviceIndependentFlagsMask)
        var result: UInt32 = 0
        if clean.contains(.command) { result |= HotKeySpec.cmdMask }
        if clean.contains(.option) { result |= HotKeySpec.optionMask }
        if clean.contains(.control) { result |= HotKeySpec.controlMask }
        if clean.contains(.shift) { result |= HotKeySpec.shiftMask }
        return result
    }
}
