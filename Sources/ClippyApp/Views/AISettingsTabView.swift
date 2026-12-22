import ClippyCore
import SwiftUI

struct AISettingsTabView: View {
    let coordinator: WindowCoordinator

    @ViewState private var apiKeyDraft: String = ""
    @Environment(\.colorScheme) private var colorScheme

    private var theme: ClippyTheme { coordinator.preferences.theme }
    private var readableAccent: Color { theme.readableAccent(for: colorScheme) }
    private var aiClient: AIClient { coordinator.aiClient }
    private var activeProvider: AIProvider { aiClient.activeProvider }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 1. Master AI Mode toggle
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 1.5) {
                    Text("AI Mode (Beta)")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.primary)
                    Text("Unlock ? break down, ? polish, ? summarize & general Q&A")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Toggle("", isOn: Binding(
                    get: { coordinator.preferences.aiModeEnabled },
                    set: {
                        coordinator.preferences.aiModeEnabled = $0
                        coordinator.scheduleOverlaySizeSync()
                    }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            }

            Divider().opacity(0.4)

            if !coordinator.preferences.aiModeEnabled {
                previewCard
            } else {
                activeConfigurationSection
            }
        }
        .onAppear {
            aiClient.refreshKeyStatus()
        }
    }

    // MARK: - Off State Preview

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            previewLine(command: "? break down <goal>", detail: "turn goals into checklist tasks")
            previewLine(command: "? polish / ? summarize", detail: "rewrite or summarize clipboard")
            previewLine(command: "? <anything>", detail: "quick Q&A via your API key or Ollama")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
    }

    private func previewLine(command: String, detail: String) -> some View {
        HStack(spacing: 6) {
            Text(command)
                .font(.system(size: 11, weight: .semibold).monospaced())
                .foregroundStyle(readableAccent)
            Text("· \(detail)")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    // MARK: - Active Configuration

    private var activeConfigurationSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Provider segmented pills
            VStack(alignment: .leading, spacing: 5) {
                Text("Provider")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)

                HStack(spacing: 5) {
                    ForEach(AIProvider.allCases) { provider in
                        let isSelected = activeProvider == provider
                        Button {
                            aiClient.activeProvider = provider
                            apiKeyDraft = ""
                            coordinator.scheduleOverlaySizeSync()
                        } label: {
                            Text(provider.displayName)
                                .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? readableAccent : .secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(
                                            isSelected
                                                ? theme.accent.opacity(colorScheme == .dark ? 0.22 : 0.14)
                                                : Color.primary.opacity(0.055)
                                        )
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(
                                            isSelected ? readableAccent.opacity(0.6) : .clear,
                                            lineWidth: 1
                                        )
                                )
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // API Key or Ollama Base URL
            if activeProvider.requiresAPIKey {
                apiKeySection
            } else {
                ollamaURLSection
            }

            // Optional Model override
            HStack(spacing: 8) {
                Text("Model")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 48, alignment: .leading)

                TextField(
                    activeProvider.defaultModel,
                    text: Binding(
                        get: { coordinator.preferences.aiModelName },
                        set: { coordinator.preferences.aiModelName = $0 }
                    )
                )
                .textFieldStyle(.plain)
                .font(.system(size: 11.5).monospaced())
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                )
            }

            // Test connection row
            HStack(spacing: 8) {
                Button {
                    Task {
                        await aiClient.testConnection()
                        coordinator.scheduleOverlaySizeSync()
                    }
                } label: {
                    HStack(spacing: 5) {
                        if aiClient.isTesting {
                            ProgressView()
                                .controlSize(.small)
                                .scaleEffect(0.75)
                        }
                        Text(aiClient.isTesting ? "Testing…" : "Test connection")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4.5)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.primary.opacity(0.08))
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(aiClient.isTesting)

                if let status = aiClient.connectionStatus {
                    HStack(spacing: 4) {
                        Image(systemName: aiClient.connectionSucceeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(aiClient.connectionSucceeded ? .green : .orange)
                        Text(status)
                            .font(.system(size: 10.5))
                            .foregroundStyle(aiClient.connectionSucceeded ? Color.secondary : Color.orange)
                            .lineLimit(2)
                    }
                }

                Spacer(minLength: 0)
            }

            // Compact 1-line tip
            Text("Try: ? break down launch · ? polish · ? summarize")
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private var apiKeySection: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                SecureField(activeProvider.apiKeyPlaceholder, text: $apiKeyDraft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11.5).monospaced())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.primary.opacity(0.06))
                    )

                let canSave = !apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                Button("Save") {
                    aiClient.saveAPIKey(apiKeyDraft)
                    apiKeyDraft = ""
                    coordinator.scheduleOverlaySizeSync()
                }
                .buttonStyle(.plain)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(canSave ? .white : .secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(canSave ? theme.accent : Color.primary.opacity(0.08))
                )
                .contentShape(Rectangle())
                .disabled(!canSave)
            }

            HStack(spacing: 6) {
                if aiClient.hasStoredAPIKey {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.green)
                    Text("Saved in Keychain")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.green)

                    Spacer(minLength: 4)

                    Button("Remove") {
                        aiClient.clearAPIKey()
                        coordinator.scheduleOverlaySizeSync()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .contentShape(Rectangle())
                } else {
                    Text(activeProvider.keySourceHint)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var ollamaURLSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text("URL")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 48, alignment: .leading)

                TextField(
                    "http://localhost:11434",
                    text: Binding(
                        get: { coordinator.preferences.aiCustomBaseURL },
                        set: { coordinator.preferences.aiCustomBaseURL = $0 }
                    )
                )
                .textFieldStyle(.plain)
                .font(.system(size: 11.5).monospaced())
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                )
            }

            Text(activeProvider.keySourceHint)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
        }
    }
}
