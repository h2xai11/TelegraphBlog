//
//  AIAssistantViewModel.swift
//  TelegraphBlog
//
//  ViewModel for AI writing assistant
//

import Foundation
import SwiftUI
import SwiftData

@MainActor
@Observable
final class AIAssistantViewModel {
    // MARK: - Properties
    
    var isProcessing: Bool = false
    var generatedText: String = ""
    var selectedFunction: AIFunction = .rewrite
    var topicInput: String = ""
    var errorMessage: String?
    var showError: Bool = false
    
    private var modelContext: ModelContext?
    private var currentTask: Task<Void, Never>?
    
    // MARK: - Configuration
    
    func configure(modelContext: ModelContext) {
        self.modelContext = modelContext
    }
    
    // MARK: - AI Model Management
    
    func getDefaultModel() -> AIModelConfig? {
        guard let modelContext = modelContext else { return nil }
        
        let descriptor = FetchDescriptor<AIModelConfig>(
            predicate: #Predicate { $0.isDefault == true }
        )
        
        do {
            let models = try modelContext.fetch(descriptor)
            if let defaultModel = models.first {
                return defaultModel
            }
            
            // If no default, return first available
            let allDescriptor = FetchDescriptor<AIModelConfig>()
            let allModels = try modelContext.fetch(allDescriptor)
            return allModels.first
        } catch {
            print("Failed to fetch AI models: \(error)")
            return nil
        }
    }
    
    func getAllModels() -> [AIModelConfig] {
        guard let modelContext = modelContext else { return [] }
        
        let descriptor = FetchDescriptor<AIModelConfig>(
            sortBy: [SortDescriptor(\.createdAt)]
        )
        
        do {
            return try modelContext.fetch(descriptor)
        } catch {
            return []
        }
    }
    
    // MARK: - AI Functions
    
    func executeFunction(with content: String) async {
        guard let config = getDefaultModel() else {
            showError(message: "No AI model configured. Please add one in Settings.")
            return
        }
        
        guard !config.apiKey.isEmpty else {
            showError(message: "API key is missing for the selected model.")
            return
        }
        
        isProcessing = true
        generatedText = ""

        let selectedFunction = selectedFunction
        let topic = topicInput
        let inputContent = content

        currentTask = Task.detached { [weak self] in
            guard let self else { return }
            do {
                let stream: AsyncThrowingStream<String, Error>

                switch selectedFunction {
                case .rewrite:
                    stream = try await AIService.shared.rewriteArticle(content: inputContent, config: config)
                case .summarize:
                    stream = try await AIService.shared.summarizeArticle(content: inputContent, config: config)
                case .writeFromTopic:
                    stream = try await AIService.shared.writeFromTopic(topic: topic, config: config)
                case .askQuestions:
                    stream = try await AIService.shared.askQuestions(content: inputContent, config: config)
                }

                for try await chunk in stream {
                    if Task.isCancelled { break }
                    await MainActor.run {
                        self.generatedText += chunk
                    }
                }
            } catch {
                if !Task.isCancelled {
                    await MainActor.run {
                        self.showError(message: "AI generation failed: \(error.localizedDescription)")
                    }
                }
            }

            await MainActor.run {
                self.isProcessing = false
            }
        }
    }
    
    func cancel() {
        currentTask?.cancel()
        currentTask = nil
        isProcessing = false
    }
    
    func clear() {
        generatedText = ""
        topicInput = ""
        errorMessage = nil
    }
    
    // MARK: - Private Methods
    
    private func showError(message: String) {
        errorMessage = message
        showError = true
    }
}

// MARK: - AI Panel State
enum AIAssistantState {
    case idle
    case processing
    case completed
    case error(String)
}
