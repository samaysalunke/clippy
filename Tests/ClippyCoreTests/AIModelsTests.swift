import ClippyCore
import Foundation
import Testing

@Suite("AI Mode Models & Codec")
struct AIModelsTests {
    @Test("Parses AIRequestKind commands and general questions")
    func parsesRequestKinds() {
        #expect(AIRequestKind.parse("break down launch event") == .breakDown(goal: "launch event"))
        #expect(AIRequestKind.parse("breakdown Q4 roadmap") == .breakDown(goal: "Q4 roadmap"))
        #expect(AIRequestKind.parse("plan weekend trip") == .breakDown(goal: "weekend trip"))
        #expect(AIRequestKind.parse("steps for moving apartment") == .breakDown(goal: "moving apartment"))

        #expect(AIRequestKind.parse("polish") == .polish(text: nil))
        #expect(AIRequestKind.parse("polish").usesClipboardWhenInlineTextMissing == true)
        #expect(AIRequestKind.parse("polish fix this sentence") == .polish(text: "fix this sentence"))
        #expect(AIRequestKind.parse("polish fix this sentence").usesClipboardWhenInlineTextMissing == false)

        #expect(AIRequestKind.parse("summarize") == .summarize(text: nil))
        #expect(AIRequestKind.parse("tldr") == .summarize(text: nil))
        #expect(AIRequestKind.parse("summarize long notes here") == .summarize(text: "long notes here"))

        #expect(AIRequestKind.parse("tasks from clipboard") == .extractTasks(text: nil))
        #expect(AIRequestKind.parse("extract tasks") == .extractTasks(text: nil))
        #expect(AIRequestKind.parse("clipboard to tasks") == .extractTasks(text: nil))

        #expect(AIRequestKind.parse("what is the capital of Japan") == .ask(question: "what is the capital of Japan"))
    }

    @Test("Returns nil prompt when clipboard is required and empty")
    func clipboardRequiredPromptGuard() {
        #expect(AIProtocolCodec.buildPrompt(kind: .polish(text: nil), clipboardText: nil) == nil)
        #expect(AIProtocolCodec.buildPrompt(kind: .summarize(text: nil), clipboardText: "   ") == nil)
        #expect(AIProtocolCodec.buildPrompt(kind: .extractTasks(text: nil), clipboardText: "") == nil)

        let valid = AIProtocolCodec.buildPrompt(kind: .polish(text: nil), clipboardText: "pls send asap")
        #expect(valid?.user == "pls send asap")
    }

    @Test("Builds valid URLRequests for Gemini, OpenAI, Claude, and Ollama")
    func buildsURLRequestsForAllProviders() throws {
        // Gemini
        let geminiReq = try AIProtocolCodec.buildURLRequest(
            provider: .gemini,
            model: "",
            apiKey: "AIza-test-key",
            baseURL: "",
            systemPrompt: "sys",
            userPrompt: "hello"
        )
        #expect(geminiReq.url?.absoluteString == "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent")
        #expect(geminiReq.httpMethod == "POST")
        #expect(geminiReq.value(forHTTPHeaderField: "x-goog-api-key") == "AIza-test-key")
        let geminiBody = try #require(geminiReq.httpBody)
        let geminiJSON = try #require(JSONSerialization.jsonObject(with: geminiBody) as? [String: Any])
        #expect(geminiJSON["systemInstruction"] != nil)
        #expect(geminiJSON["contents"] != nil)

        // OpenAI
        let openAIReq = try AIProtocolCodec.buildURLRequest(
            provider: .openAI,
            model: "gpt-4o",
            apiKey: "sk-test-key",
            baseURL: "",
            systemPrompt: "sys",
            userPrompt: "hello"
        )
        #expect(openAIReq.url?.absoluteString == "https://api.openai.com/v1/chat/completions")
        #expect(openAIReq.value(forHTTPHeaderField: "Authorization") == "Bearer sk-test-key")
        let openAIBody = try #require(openAIReq.httpBody)
        let openAIJSON = try #require(JSONSerialization.jsonObject(with: openAIBody) as? [String: Any])
        #expect(openAIJSON["model"] as? String == "gpt-4o")
        #expect((openAIJSON["messages"] as? [[String: Any]])?.count == 2)

        // Claude
        let claudeReq = try AIProtocolCodec.buildURLRequest(
            provider: .claude,
            model: "",
            apiKey: "sk-ant-test",
            baseURL: "",
            systemPrompt: "sys",
            userPrompt: "hello"
        )
        #expect(claudeReq.url?.absoluteString == "https://api.anthropic.com/v1/messages")
        #expect(claudeReq.value(forHTTPHeaderField: "x-api-key") == "sk-ant-test")
        #expect(claudeReq.value(forHTTPHeaderField: "anthropic-version") == "2023-06-01")
        let claudeBody = try #require(claudeReq.httpBody)
        let claudeJSON = try #require(JSONSerialization.jsonObject(with: claudeBody) as? [String: Any])
        #expect(claudeJSON["model"] as? String == "claude-haiku-4-5")
        #expect(claudeJSON["max_tokens"] as? Int == 512)
        #expect(claudeJSON["system"] as? String == "sys")

        // Ollama
        let ollamaReq = try AIProtocolCodec.buildURLRequest(
            provider: .ollama,
            model: "",
            apiKey: nil,
            baseURL: "http://localhost:11434/",
            systemPrompt: "sys",
            userPrompt: "hello"
        )
        #expect(ollamaReq.url?.absoluteString == "http://localhost:11434/api/chat")
        let ollamaBody = try #require(ollamaReq.httpBody)
        let ollamaJSON = try #require(JSONSerialization.jsonObject(with: ollamaBody) as? [String: Any])
        #expect(ollamaJSON["model"] as? String == "llama3.2")
        #expect(ollamaJSON["stream"] as? Bool == false)
        #expect((ollamaJSON["messages"] as? [[String: Any]])?.count == 2)

        // Missing API key throws
        #expect(throws: AIProtocolError.missingAPIKey(provider: .gemini)) {
            _ = try AIProtocolCodec.buildURLRequest(
                provider: .gemini,
                model: "",
                apiKey: "   ",
                baseURL: "",
                systemPrompt: "sys",
                userPrompt: "hi"
            )
        }
    }

    @Test("Extracts valid response text and surfaces API errors across all 4 providers")
    func extractsResponsesAndErrors() throws {
        // Gemini success & error
        let geminiOK = Data(#"{"candidates":[{"content":{"parts":[{"text":"Tokyo is the capital."}]}}]}"#.utf8)
        #expect(try AIProtocolCodec.extractResponseText(provider: .gemini, data: geminiOK) == "Tokyo is the capital.")
        let geminiErr = Data(#"{"error":{"code":400,"message":"API key not valid."}}"#.utf8)
        #expect(throws: AIProtocolError.apiError("API key not valid.")) {
            _ = try AIProtocolCodec.extractResponseText(provider: .gemini, data: geminiErr)
        }

        // OpenAI success & error
        let openAIOK = Data(#"{"choices":[{"message":{"content":"Polished sentence."}}]}"#.utf8)
        #expect(try AIProtocolCodec.extractResponseText(provider: .openAI, data: openAIOK) == "Polished sentence.")
        let openAIErr = Data(#"{"error":{"message":"Incorrect API key provided"}}"#.utf8)
        #expect(throws: AIProtocolError.apiError("Incorrect API key provided")) {
            _ = try AIProtocolCodec.extractResponseText(provider: .openAI, data: openAIErr)
        }

        // Claude success & error
        let claudeOK = Data(#"{"content":[{"type":"text","text":"Short summary."}]}"#.utf8)
        #expect(try AIProtocolCodec.extractResponseText(provider: .claude, data: claudeOK) == "Short summary.")
        let claudeErr = Data(#"{"error":{"type":"authentication_error","message":"invalid x-api-key"}}"#.utf8)
        #expect(throws: AIProtocolError.apiError("invalid x-api-key")) {
            _ = try AIProtocolCodec.extractResponseText(provider: .claude, data: claudeErr)
        }

        // Ollama success & error
        let ollamaOK = Data(#"{"message":{"role":"assistant","content":"Local reply."}}"#.utf8)
        #expect(try AIProtocolCodec.extractResponseText(provider: .ollama, data: ollamaOK) == "Local reply.")
        let ollamaErr = Data(#"{"error":"model 'llama3.2' not found"}"#.utf8)
        #expect(throws: AIProtocolError.apiError("model 'llama3.2' not found")) {
            _ = try AIProtocolCodec.extractResponseText(provider: .ollama, data: ollamaErr)
        }
    }

    @Test("Extracts clean tasks from bulleted and numbered LLM output")
    func extractsTasksCleanly() {
        let raw = """
        Here are the steps for your launch event:

        - Book venue and catering
        - [ ] Send invites to guests
        3. Finalize slide deck
        4) Run AV tech check

        Good luck with your event!
        """

        let tasks = AIProtocolCodec.extractTasks(from: raw)
        #expect(tasks == [
            "Book venue and catering",
            "Send invites to guests",
            "Finalize slide deck",
            "Run AV tech check"
        ])

        // Caps at 8 tasks
        let many = (1...12).map { "- Task \($0)" }.joined(separator: "\n")
        #expect(AIProtocolCodec.extractTasks(from: many).count == 8)
    }
}
