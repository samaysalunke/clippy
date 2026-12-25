import ClippyCore
import SwiftUI

/// First-run card. Each example fills the input so people learn the syntax by using it.
struct WelcomeCardView: View {
    let coordinator: WindowCoordinator

    @Environment(\.colorScheme) private var colorScheme
    private var theme: ClippyTheme { coordinator.preferences.theme }
    private var readableAccent: Color { theme.readableAccent(for: colorScheme) }

    private let examples: [(icon: String, label: String, text: String)] = [
        ("calendar", "Give a task a date", "Pay rent tomorrow #home"),
        ("repeat", "Make it repeat", "Send weekly report every friday"),
        ("bell", "Set a reminder", "remind me to stretch in 20m"),
        ("timer", "Start a focus timer", "25m Deep work")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Press \(coordinator.preferences.hotKey.displayString) in any app to open Clippy")
                .font(.system(size: 13, weight: .semibold))
            Text("Type it the way you'd say it. Try one:")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)

            VStack(spacing: 4) {
                ForEach(examples, id: \.text) { example in
                    Button {
                        coordinator.draftText = example.text
                        coordinator.requestInputFocus()
                        coordinator.scheduleOverlaySizeSync()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: example.icon)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(readableAccent)
                                .frame(width: 18)
                            Text(example.label)
                                .font(.system(size: 12, weight: .medium))
                            Spacer(minLength: 6)
                            Text(example.text)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6.5)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.primary.opacity(0.055))
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack {
                if coordinator.launchAtLogin.isSupportedInCurrentRun {
                    Toggle("Open at login", isOn: Binding(
                        get: { coordinator.launchAtLogin.isEnabled },
                        set: { coordinator.launchAtLogin.setEnabled($0) }
                    ))
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11.5))
                }
                Spacer()
                Button("Got it") { coordinator.finishOnboarding() }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(readableAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4.5)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(theme.accent.opacity(colorScheme == .dark ? 0.22 : 0.12))
                    )
                    .contentShape(Rectangle())
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}
