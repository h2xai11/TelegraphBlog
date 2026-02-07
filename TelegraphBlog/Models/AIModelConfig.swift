//
//  AIModelConfig.swift
//  TelegraphBlog
//
//  AI model configuration for custom LLM integration
//

import Foundation
import SwiftData

@Model
final class AIModelConfig {
    var id: UUID
    var name: String           // Display name (e.g., "GPT-4", "Claude")
    var modelIdentifier: String // Model ID for API (e.g., "gpt-4", "claude-3-opus")
    var apiKey: String         // API key (should be stored securely)
    var baseURL: String        // API endpoint (e.g., "https://api.openai.com/v1")
    var isDefault: Bool        // Default model to use
    var createdAt: Date
    
    init(
        id: UUID = UUID(),
        name: String = "",
        modelIdentifier: String = "",
        apiKey: String = "",
        baseURL: String = "https://api.openai.com/v1",
        isDefault: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.modelIdentifier = modelIdentifier
        self.apiKey = apiKey
        self.baseURL = baseURL
        self.isDefault = isDefault
        self.createdAt = createdAt
    }
}

// MARK: - Presets
extension AIModelConfig {
    static var openAIPreset: AIModelConfig {
        AIModelConfig(
            name: "OpenAI GPT-4",
            modelIdentifier: "gpt-4",
            baseURL: "https://api.openai.com/v1"
        )
    }
    
    static var claudePreset: AIModelConfig {
        AIModelConfig(
            name: "Claude 3",
            modelIdentifier: "claude-3-opus-20240229",
            baseURL: "https://api.anthropic.com/v1"
        )
    }
}
