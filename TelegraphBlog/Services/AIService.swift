//
//  AIService.swift
//  TelegraphBlog
//
//  AI service for OpenAI-compatible API calls
//

import Foundation

actor AIService {
    static let shared = AIService()
    
    private let session: URLSession
    
    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 120
        config.timeoutIntervalForResource = 300
        self.session = URLSession(configuration: config)
    }
    
    // MARK: - Public Methods
    
    /// Generate text completion with streaming
    func generateStream(
        config: AIModelConfig,
        messages: [AIMessage],
        onChunk: @escaping (String) -> Void
    ) async throws {
        let request = try buildRequest(config: config, messages: messages, stream: true)
        
        let (bytes, response) = try await session.bytes(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
            throw AIError.httpError(statusCode)
        }
        
        for try await line in bytes.lines {
            if line.hasPrefix("data: ") {
                let data = String(line.dropFirst(6))
                if data == "[DONE]" {
                    break
                }
                
                if let jsonData = data.data(using: .utf8),
                   let chunk = try? JSONDecoder().decode(StreamChunk.self, from: jsonData),
                   let content = chunk.choices.first?.delta.content {
                    onChunk(content)
                }
            }
        }
    }
    
    /// Generate text completion without streaming
    func generate(
        config: AIModelConfig,
        messages: [AIMessage]
    ) async throws -> String {
        let request = try buildRequest(config: config, messages: messages, stream: false)
        
        let (data, response) = try await session.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
            throw AIError.httpError(statusCode)
        }
        
        let result = try JSONDecoder().decode(CompletionResponse.self, from: data)
        
        guard let content = result.choices.first?.message.content else {
            throw AIError.noContent
        }
        
        return content
    }
    
    // MARK: - Predefined Prompts
    
    func rewriteArticle(content: String, config: AIModelConfig) async throws -> AsyncThrowingStream<String, Error> {
        let messages = [
            AIMessage(role: "system", content: "You are a professional editor. Rewrite the given text to improve clarity, flow, and engagement while maintaining the original meaning. Output in the same language as the input."),
            AIMessage(role: "user", content: "Please rewrite the following text:\n\n\(content)")
        ]
        
        return createStream(config: config, messages: messages)
    }
    
    func summarizeArticle(content: String, config: AIModelConfig) async throws -> AsyncThrowingStream<String, Error> {
        let messages = [
            AIMessage(role: "system", content: "You are a professional summarizer. Create a concise summary of the given text, capturing the key points and main ideas. Output in the same language as the input."),
            AIMessage(role: "user", content: "Please summarize the following text:\n\n\(content)")
        ]
        
        return createStream(config: config, messages: messages)
    }
    
    func writeFromTopic(topic: String, config: AIModelConfig) async throws -> AsyncThrowingStream<String, Error> {
        let messages = [
            AIMessage(role: "system", content: "You are a professional writer. Write a well-structured article on the given topic. Include an introduction, main points, and conclusion. Output in the same language as the input topic."),
            AIMessage(role: "user", content: "Please write an article about: \(topic)")
        ]
        
        return createStream(config: config, messages: messages)
    }
    
    func askQuestions(content: String, config: AIModelConfig) async throws -> AsyncThrowingStream<String, Error> {
        let messages = [
            AIMessage(role: "system", content: "You are an insightful reader. Based on the given text, generate 3-5 thought-provoking questions that could help the author improve or expand their content. Output in the same language as the input."),
            AIMessage(role: "user", content: "Please generate questions for the following text:\n\n\(content)")
        ]
        
        return createStream(config: config, messages: messages)
    }
    
    // MARK: - Private Methods
    
    private func createStream(config: AIModelConfig, messages: [AIMessage]) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            Task {
                do {
                    try await generateStream(config: config, messages: messages) { chunk in
                        continuation.yield(chunk)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }
    
    private func buildRequest(
        config: AIModelConfig,
        messages: [AIMessage],
        stream: Bool
    ) throws -> URLRequest {
        guard let url = URL(string: "\(config.baseURL)/chat/completions") else {
            throw AIError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        
        let body = CompletionRequest(
            model: config.modelIdentifier,
            messages: messages,
            stream: stream
        )
        
        request.httpBody = try JSONEncoder().encode(body)
        
        return request
    }
}

// MARK: - Request/Response Models

struct AIMessage: Codable {
    let role: String
    let content: String
}

struct CompletionRequest: Codable {
    let model: String
    let messages: [AIMessage]
    let stream: Bool
}

struct CompletionResponse: Codable {
    let choices: [Choice]
    
    struct Choice: Codable {
        let message: AIMessage
    }
}

struct StreamChunk: Codable {
    let choices: [StreamChoice]
    
    struct StreamChoice: Codable {
        let delta: Delta
    }
    
    struct Delta: Codable {
        let content: String?
    }
}

// MARK: - AI Function Types
enum AIFunction: String, CaseIterable, Identifiable {
    case rewrite = "Rewrite"
    case summarize = "Summarize"
    case writeFromTopic = "Write from Topic"
    case askQuestions = "Ask Questions"
    
    var id: String { rawValue }
    
    var icon: String {
        switch self {
        case .rewrite: return "arrow.triangle.2.circlepath"
        case .summarize: return "doc.text.magnifyingglass"
        case .writeFromTopic: return "pencil.line"
        case .askQuestions: return "questionmark.bubble"
        }
    }
    
    var description: String {
        switch self {
        case .rewrite:
            return "Rewrite selected text to improve clarity and engagement"
        case .summarize:
            return "Generate a concise summary of the content"
        case .writeFromTopic:
            return "Write a new article based on a topic"
        case .askQuestions:
            return "Generate thought-provoking questions about the content"
        }
    }
}

// MARK: - Errors
enum AIError: LocalizedError {
    case invalidURL
    case httpError(Int)
    case noContent
    case notConfigured
    
    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid API URL"
        case .httpError(let code):
            return "API error: \(code)"
        case .noContent:
            return "No content in response"
        case .notConfigured:
            return "AI model not configured"
        }
    }
}
