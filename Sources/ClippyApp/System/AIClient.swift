import ClippyCore
import Foundation
import Observation

@MainActor
@Observable
public final class AIClient {
    private let preferences: AppPreferences
    private let keychain: KeychainStore
    private let session: URLSession

    public private(set) var hasStoredAPIKey: Bool = false
    public private(set) var isTesting: Bool = false
    public private(set) var connectionStatus: String?
    public private(set) var connectionSucceeded: Bool = false

    public init(
        preferences: AppPreferences,
        keychain: KeychainStore = KeychainStore(),
        session: URLSession = .shared
    ) {
        self.preferences = preferences
        self.keychain = keychain
        self.session = session
        refreshKeyStatus()
    }

    public var activeProvider: AIProvider {
        get { AIProvider(rawValue: preferences.aiProviderRawValue) ?? .gemini }
        set {
            preferences.aiProviderRawValue = newValue.rawValue
            connectionStatus = nil
            connectionSucceeded = false
            refreshKeyStatus()
        }
    }

    public var effectiveModel: String {
        let trimmed = preferences.aiModelName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? activeProvider.defaultModel : trimmed
    }

    public var isReady: Bool {
        !activeProvider.requiresAPIKey || hasStoredAPIKey
    }

    public func refreshKeyStatus() {
        hasStoredAPIKey = keychain.hasAPIKey(for: activeProvider)
    }

    public func saveAPIKey(_ key: String) {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            clearAPIKey()
            return
        }
        _ = keychain.saveAPIKey(trimmed, for: activeProvider)
        refreshKeyStatus()
        connectionStatus = nil
        connectionSucceeded = false
    }

    public func clearAPIKey() {
        keychain.deleteAPIKey(for: activeProvider)
        refreshKeyStatus()
        connectionStatus = nil
        connectionSucceeded = false
    }

    public func testConnection() async {
        let provider = activeProvider
        let model = effectiveModel

        guard isReady else {
            connectionSucceeded = false
            connectionStatus = "Add your \(provider.displayName) API key first."
            return
        }

        isTesting = true
        connectionStatus = nil
        connectionSucceeded = false
        defer { isTesting = false }

        do {
            let apiKey = provider.requiresAPIKey ? keychain.loadAPIKey(for: provider) : nil
            var request = try AIProtocolCodec.buildURLRequest(
                provider: provider,
                model: model,
                apiKey: apiKey,
                baseURL: preferences.aiCustomBaseURL,
                systemPrompt: "You are a connectivity check. Reply with OK.",
                userPrompt: "Reply with OK"
            )
            request.timeoutInterval = 15

            let (data, response) = try await session.data(for: request)
            _ = try validateAndExtract(provider: provider, data: data, response: response)

            connectionSucceeded = true
            connectionStatus = "Connected to \(provider.displayName) (\(model))"
        } catch {
            connectionSucceeded = false
            connectionStatus = friendlyErrorMessage(for: error, provider: provider)
        }
    }

    public func answer(question: String, clipboardText: String?) async -> ClippyQueryAnswer {
        let provider = activeProvider
        let model = effectiveModel

        guard isReady else {
            return ClippyQueryAnswer(
                queryText: question,
                icon: .spark,
                title: "Finish AI setup",
                detail: "Add your \(provider.displayName) API key in Settings → AI.",
                isAIResponse: true,
                needsAISetup: true
            )
        }

        let kind = AIRequestKind.parse(question)
        guard let prompt = AIProtocolCodec.buildPrompt(kind: kind, clipboardText: clipboardText) else {
            return ClippyQueryAnswer(
                queryText: question,
                icon: .spark,
                title: "Clipboard is empty",
                detail: "Clipboard is empty — copy some text first, then run ? polish or ? summarize.",
                isAIResponse: true
            )
        }

        do {
            let apiKey = provider.requiresAPIKey ? keychain.loadAPIKey(for: provider) : nil
            var request = try AIProtocolCodec.buildURLRequest(
                provider: provider,
                model: model,
                apiKey: apiKey,
                baseURL: preferences.aiCustomBaseURL,
                systemPrompt: prompt.system,
                userPrompt: prompt.user
            )
            request.timeoutInterval = 25

            let (data, response) = try await session.data(for: request)
            let responseText = try validateAndExtract(provider: provider, data: data, response: response)

            return buildAnswer(
                kind: kind,
                question: question,
                responseText: responseText,
                provider: provider,
                model: model
            )
        } catch {
            return ClippyQueryAnswer(
                queryText: question,
                icon: .spark,
                title: "\(provider.displayName) request failed",
                detail: friendlyErrorMessage(for: error, provider: provider),
                isAIResponse: true
            )
        }
    }

    // MARK: - Helpers

    private func validateAndExtract(
        provider: AIProvider,
        data: Data,
        response: URLResponse
    ) throws -> String {
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            // Try decoding a structured API error message before falling back to HTTP status.
            do {
                _ = try AIProtocolCodec.extractResponseText(provider: provider, data: data)
            } catch let protoError as AIProtocolError {
                if case .apiError = protoError {
                    throw protoError
                }
            }
            throw AIProtocolError.apiError("\(provider.displayName) returned HTTP \(http.statusCode).")
        }

        return try AIProtocolCodec.extractResponseText(provider: provider, data: data)
    }

    private func buildAnswer(
        kind: AIRequestKind,
        question: String,
        responseText: String,
        provider: AIProvider,
        model: String
    ) -> ClippyQueryAnswer {
        let attribution = "\(provider.displayName) · \(model)"

        switch kind {
        case .breakDown(let goal):
            let tasks = AIProtocolCodec.extractTasks(from: responseText)
            if !tasks.isEmpty {
                return ClippyQueryAnswer(
                    queryText: question,
                    icon: .spark,
                    title: "Plan: \(goal)",
                    footnote: attribution,
                    suggestedTasks: tasks,
                    isAIResponse: true
                )
            }
            return ClippyQueryAnswer(
                queryText: question,
                icon: .spark,
                title: "Plan: \(goal)",
                detail: responseText,
                footnote: attribution,
                copyableText: responseText,
                isAIResponse: true
            )

        case .extractTasks:
            let tasks = AIProtocolCodec.extractTasks(from: responseText)
            if !tasks.isEmpty {
                return ClippyQueryAnswer(
                    queryText: question,
                    icon: .checkmark,
                    title: "Extracted \(tasks.count) \(tasks.count == 1 ? "task" : "tasks")",
                    footnote: attribution,
                    suggestedTasks: tasks,
                    isAIResponse: true
                )
            }
            return ClippyQueryAnswer(
                queryText: question,
                icon: .spark,
                title: "No tasks found",
                detail: responseText,
                footnote: attribution,
                copyableText: responseText,
                isAIResponse: true
            )

        case .polish:
            return ClippyQueryAnswer(
                queryText: question,
                icon: .spark,
                title: "Polished text",
                detail: responseText,
                footnote: attribution,
                copyableText: responseText,
                isAIResponse: true
            )

        case .summarize:
            return ClippyQueryAnswer(
                queryText: question,
                icon: .spark,
                title: "Summary",
                detail: responseText,
                footnote: attribution,
                copyableText: responseText,
                isAIResponse: true
            )

        case .ask:
            return ClippyQueryAnswer(
                queryText: question,
                icon: .spark,
                title: provider.displayName,
                detail: responseText,
                footnote: model,
                copyableText: responseText,
                isAIResponse: true
            )
        }
    }

    private func friendlyErrorMessage(for error: Error, provider: AIProvider) -> String {
        if let protoError = error as? AIProtocolError, let desc = protoError.errorDescription {
            return desc
        }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .timedOut:
                return "Request timed out. Check your connection and try again."
            case .cannotConnectToHost, .cannotFindHost, .networkConnectionLost:
                if provider == .ollama {
                    return "Couldn't reach Ollama at \(preferences.aiCustomBaseURL). Make sure Ollama is running."
                }
                return "Couldn't reach \(provider.displayName). Check your internet connection."
            case .notConnectedToInternet:
                return "You're offline. Connect to the internet or switch to local Ollama."
            default:
                return urlError.localizedDescription
            }
        }
        return error.localizedDescription
    }
}
