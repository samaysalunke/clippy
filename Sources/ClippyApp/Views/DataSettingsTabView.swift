import ClippyCore
import SwiftUI

struct DataSettingsTabView: View {
    let coordinator: WindowCoordinator

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            row("Export backup", "Tasks, reminders and history as one file", "Export…") {
                coordinator.exportBackup()
            }
            Divider().opacity(0.4)
            row("Import backup", "Adds what's missing. Never replaces your tasks.", "Import…") {
                coordinator.importBackup()
            }
            Divider().opacity(0.4)
            row("Copy checklist", "Markdown for Notes, Notion or GitHub", "Copy") {
                coordinator.copyChecklistAsMarkdown()
            }
            Divider().opacity(0.4)
            row("Data folder", "Your checklist is stored on this Mac", "Show") {
                coordinator.revealDataFolder()
            }

            if let message = coordinator.dataStatusMessage {
                Text(message)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text("Backups leave out your settings and AI keys.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
    }

    private func row(
        _ title: String, _ subtitle: String, _ button: String, action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1.5) {
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Button(button, action: action)
                .buttonStyle(.plain)
                .font(.system(size: 11.5, weight: .medium))
                .padding(.horizontal, 9)
                .padding(.vertical, 4.5)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(0.08)))
                .contentShape(Rectangle())
        }
    }
}
