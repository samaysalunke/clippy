import Foundation

public enum AIProvider: String, CaseIterable, Codable, Identifiable, Sendable {
    case gemini
    case openAI
    case claude
    case ollama

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .gemini: return "Gemini"
        case .openAI: return "OpenAI"
        case .claude: return "Claude"
        case .ollama: return "Ollama"
        }
    }

    public var defaultModel: String {
        switch self {
        case .gemini: return "gemini-2.5-flash"
        case .openAI: return "gpt-4o-mini"
        case .claude: return "claude-haiku-4-5"
        case .ollama: return "llama3.2"
        }
    }

    public var requiresAPIKey: Bool {
        switch self {
        case .ollama: return false
        case .gemini, .openAI, .claude: return true
        }
    }

    public var apiKeyPlaceholder: String {
        switch self {
        case .gemini: return "AIza..."
        case .openAI: return "sk-..."
        case .claude: return "sk-ant-..."
        case .ollama: return ""
        }
    }

    public var keySourceHint: String {
        switch self {
        case .gemini: return "Google AI Studio key"
        case .openAI: return "OpenAI API key"
        case .claude: return "Anthropic API key"
        case .ollama: return "Local Ollama — free, no key needed"
        }
    }
}

public enum AIRequestKind: Equatable, Sendable {
    case breakDown(goal: String)
    case polish(text: String?)
    case summarize(text: String?)
    case extractTasks(text: String?)
    case ask(question: String)

    public static func parse(_ rawQuestion: String) -> AIRequestKind {
        var cleaned = rawQuestion.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("?") {
            cleaned = String(cleaned.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let lower = cleaned.lowercased()

        // 1. Break down / plan / steps for
        let breakDownPrefixes = ["break down ", "breakdown ", "plan ", "steps for "]
        for prefix in breakDownPrefixes {
            if lower.hasPrefix(prefix) {
                let goal = String(cleaned.dropFirst(prefix.count))
                    .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ":")))
                if !goal.isEmpty {
                    return .breakDown(goal: goal)
                }
            }
        }

        // 2. Extract tasks from clipboard / text
        let exactExtractClipboard: Set<String> = [
            "tasks from clipboard",
            "extract tasks",
            "extract tasks from clipboard",
            "clipboard to tasks"
        ]
        if exactExtractClipboard.contains(lower) {
            return .extractTasks(text: nil)
        }
        if lower.hasPrefix("extract tasks ") {
            let rest = String(cleaned.dropFirst("extract tasks ".count))
                .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ":")))
            if rest.isEmpty || rest.lowercased() == "from clipboard" {
                return .extractTasks(text: nil)
            }
            return .extractTasks(text: rest)
        }

        // 3. Polish
        if lower == "polish" || lower == "polish clipboard" {
            return .polish(text: nil)
        }
        if lower.hasPrefix("polish ") || lower.hasPrefix("polish:") {
            let rest = String(cleaned.dropFirst("polish".count))
                .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ":")))
            return .polish(text: rest.isEmpty ? nil : rest)
        }

        // 4. Summarize / tldr
        if lower == "summarize" || lower == "summarize clipboard" || lower == "tldr" || lower == "tl;dr" {
            return .summarize(text: nil)
        }
        for prefix in ["summarize", "tldr", "tl;dr"] {
            if lower.hasPrefix(prefix + " ") || lower.hasPrefix(prefix + ":") {
                let rest = String(cleaned.dropFirst(prefix.count))
                    .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ":")))
                return .summarize(text: rest.isEmpty ? nil : rest)
            }
        }

        // 5. General question
        return .ask(question: cleaned)
    }

    public var previewLabel: String {
        switch self {
        case .breakDown(let goal):
            let clipped = goal.count > 28 ? String(goal.prefix(27)) + "…" : goal
            return "AI · Break down \"\(clipped)\""
        case .polish(let text):
            return text == nil ? "AI · Polish clipboard" : "AI · Polish text"
        case .summarize(let text):
            return text == nil ? "AI · Summarize clipboard" : "AI · Summarize text"
        case .extractTasks(let text):
            return text == nil ? "AI · Tasks from clipboard" : "AI · Extract tasks"
        case .ask:
            return "Ask AI"
        }
    }

    public var usesClipboardWhenInlineTextMissing: Bool {
        switch self {
        case .polish(nil), .summarize(nil), .extractTasks(nil):
            return true
        default:
            return false
        }
    }
}

public enum AIProtocolError: Error, LocalizedError, Equatable, Sendable {
    case missingAPIKey(provider: AIProvider)
    case invalidURL(String)
    case apiError(String)
    case malformedResponse(String)

    public var errorDescription: String? {
        switch self {
        case .missingAPIKey(let provider):
            return "Missing \(provider.displayName) API key."
        case .invalidURL(let url):
            return "Invalid URL: \(url)"
        case .apiError(let message):
            return message
        case .malformedResponse(let detail):
            return detail
        }
    }
}

public enum AIProtocolCodec {
    public static func buildPrompt(
        kind: AIRequestKind,
        clipboardText: String?
    ) -> (system: String, user: String)? {
        let trimmedClipboard = clipboardText?.trimmingCharacters(in: .whitespacesAndNewlines)

        switch kind {
        case .breakDown(let goal):
            return (
                system: "You are Clippy, a crisp productivity assistant. Break the user's goal into 3 to 6 concrete, actionable checklist tasks. Return ONLY a plain bulleted list where each line starts with '- '. No intro or outro text.",
                user: "Break down this goal into actionable tasks:\n\(goal)"
            )

        case .polish(let inlineText):
            let source = inlineText ?? trimmedClipboard
            guard let source, !source.isEmpty else { return nil }
            return (
                system: "You are Clippy, a concise writing assistant. Polish the text for clarity, grammar, and natural tone while preserving its original meaning. Return ONLY the polished text without commentary or quotes.",
                user: source
            )

        case .summarize(let inlineText):
            let source = inlineText ?? trimmedClipboard
            guard let source, !source.isEmpty else { return nil }
            return (
                system: "You are Clippy, a concise desktop assistant. Summarize the text clearly in 2 to 4 short sentences or crisp bullets. No filler.",
                user: source
            )

        case .extractTasks(let inlineText):
            let source = inlineText ?? trimmedClipboard
            guard let source, !source.isEmpty else { return nil }
            return (
                system: "You are Clippy, a crisp productivity assistant. Extract actionable to-do items from the text. Return ONLY a plain bulleted list (up to 8 tasks) where each line starts with '- '. No intro or outro text.",
                user: source
            )

        case .ask(let question):
            return (
                system: "You are Clippy, a concise, helpful desktop assistant. Answer clearly in 1 to 4 short sentences unless a brief list is clearer.",
                user: question
            )
        }
    }

    public static func buildURLRequest(
        provider: AIProvider,
        model: String,
        apiKey: String?,
        baseURL: String,
        systemPrompt: String,
        userPrompt: String
    ) throws -> URLRequest {
        let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveModel = trimmedModel.isEmpty ? provider.defaultModel : trimmedModel
        let trimmedKey = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        if provider.requiresAPIKey && trimmedKey.isEmpty {
            throw AIProtocolError.missingAPIKey(provider: provider)
        }

        switch provider {
        case .gemini:
            let encodedModel = effectiveModel.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? effectiveModel
            let urlString = "https://generativelanguage.googleapis.com/v1beta/models/\(encodedModel):generateContent"
            guard let url = URL(string: urlString) else {
                throw AIProtocolError.invalidURL(urlString)
            }
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue(trimmedKey, forHTTPHeaderField: "x-goog-api-key")
            let body: [String: Any] = [
                "systemInstruction": [
                    "parts": [["text": systemPrompt]]
                ],
                "contents": [
                    [
                        "role": "user",
                        "parts": [["text": userPrompt]]
                    ]
                ],
                "generationConfig": [
                    "temperature": 0.4
                ]
            ]
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            return request

        case .openAI:
            let urlString = "https://api.openai.com/v1/chat/completions"
            guard let url = URL(string: urlString) else {
                throw AIProtocolError.invalidURL(urlString)
            }
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("Bearer \(trimmedKey)", forHTTPHeaderField: "Authorization")
            let body: [String: Any] = [
                "model": effectiveModel,
                "messages": [
                    ["role": "system", "content": systemPrompt],
                    ["role": "user", "content": userPrompt]
                ],
                "temperature": 0.4
            ]
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            return request

        case .claude:
            let urlString = "https://api.anthropic.com/v1/messages"
            guard let url = URL(string: urlString) else {
                throw AIProtocolError.invalidURL(urlString)
            }
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue(trimmedKey, forHTTPHeaderField: "x-api-key")
            request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
            let body: [String: Any] = [
                "model": effectiveModel,
                "max_tokens": 512,
                "system": systemPrompt,
                "messages": [
                    ["role": "user", "content": userPrompt]
                ]
            ]
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            return request

        case .ollama:
            var sanitized = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            if sanitized.isEmpty {
                sanitized = "http://localhost:11434"
            }
            if !sanitized.hasPrefix("http://") && !sanitized.hasPrefix("https://") {
                sanitized = "http://" + sanitized
            }
            while sanitized.hasSuffix("/") {
                sanitized.removeLast()
            }
            let urlString = "\(sanitized)/api/chat"
            guard let url = URL(string: urlString) else {
                throw AIProtocolError.invalidURL(urlString)
            }
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            let body: [String: Any] = [
                "model": effectiveModel,
                "stream": false,
                "messages": [
                    ["role": "system", "content": systemPrompt],
                    ["role": "user", "content": userPrompt]
                ]
            ]
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            return request
        }
    }

    public static func extractResponseText(provider: AIProvider, data: Data) throws -> String {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AIProtocolError.malformedResponse("Unexpected response from \(provider.displayName).")
        }

        // Surface structured API errors cleanly across all 4 providers.
        if let errorObj = json["error"] as? [String: Any],
           let message = errorObj["message"] as? String,
           !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw AIProtocolError.apiError(message.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        if let errorString = json["error"] as? String,
           !errorString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw AIProtocolError.apiError(errorString.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        let extracted: String?
        switch provider {
        case .gemini:
            if let candidates = json["candidates"] as? [[String: Any]],
               let first = candidates.first,
               let content = first["content"] as? [String: Any],
               let parts = content["parts"] as? [[String: Any]] {
                let texts = parts.compactMap { $0["text"] as? String }
                extracted = texts.joined(separator: "\n")
            } else {
                extracted = nil
            }

        case .openAI:
            if let choices = json["choices"] as? [[String: Any]],
               let first = choices.first,
               let message = first["message"] as? [String: Any],
               let content = message["content"] as? String {
                extracted = content
            } else {
                extracted = nil
            }

        case .claude:
            if let blocks = json["content"] as? [[String: Any]] {
                let texts = blocks.compactMap { block -> String? in
                    guard (block["type"] as? String) == "text" else { return nil }
                    return block["text"] as? String
                }
                extracted = texts.joined(separator: "\n")
            } else {
                extracted = nil
            }

        case .ollama:
            if let message = json["message"] as? [String: Any],
               let content = message["content"] as? String {
                extracted = content
            } else if let response = json["response"] as? String {
                extracted = response
            } else {
                extracted = nil
            }
        }

        guard let text = extracted?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            throw AIProtocolError.malformedResponse("\(provider.displayName) returned an empty response.")
        }
        return text
    }

    public static func extractTasks(from rawText: String) -> [String] {
        let normalized = rawText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        let lines = normalized
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let listItemPattern = #"^(?:[-*•◦▪–—]\s+|\d+[.)]\s+|\[[ xX]?\]\s+)"#
        let hasExplicitListItems = lines.contains {
            $0.range(of: listItemPattern, options: .regularExpression) != nil
        }

        let filteredLines = lines.filter { line in
            // Ignore markdown code fences and headings.
            if line.hasPrefix("```") || line.hasPrefix("#") {
                return false
            }
            // Ignore common LLM intro/preamble lines ending in a colon (e.g. "Here are the tasks:").
            if line.hasSuffix(":") {
                return false
            }
            // When explicit list items exist, drop conversational preamble/outro lines.
            if hasExplicitListItems {
                return line.range(of: listItemPattern, options: .regularExpression) != nil
            }
            return true
        }

        let parsed = TodoInputParser.parse(filteredLines.joined(separator: "\n"))
        var seen = Set<String>()
        var result: [String] = []
        for task in parsed {
            let key = task.lowercased()
            if !seen.contains(key) {
                seen.insert(key)
                result.append(task)
            }
            if result.count == 8 {
                break
            }
        }
        return result
    }
}
