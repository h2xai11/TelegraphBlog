//
//  AIAssistantPanel.swift
//  TelegraphBlog
//
//  AI writing assistant panel
//

import SwiftUI

struct AIAssistantPanel: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var viewModel: AIAssistantViewModel
    
    let content: String
    let onInsert: (String) -> Void
    
    var body: some View {
        let isGenerateDisabled = viewModel.isProcessing ||
        (viewModel.selectedFunction == .writeFromTopic && viewModel.topicInput.isEmpty) ||
        (viewModel.selectedFunction != .writeFromTopic && content.isEmpty)

        VStack(spacing: 0) {
            // Header
            HStack {
                Text("AI Assistant")
                    .font(.headline)
                
                Spacer()
                
                Button(action: { dismiss() }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
            }
            .padding()
            
            Divider()
            
            // Function Selection
            HStack(spacing: 12) {
                ForEach(AIFunction.allCases) { function in
                    FunctionButton(
                        function: function,
                        isSelected: viewModel.selectedFunction == function
                    ) {
                        viewModel.selectedFunction = function
                    }
                }
            }
            .padding()
            
            Divider()
            
            // Topic input for "Write from Topic"
            if viewModel.selectedFunction == .writeFromTopic {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Topic")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    
                    TextField("Enter the topic you want to write about...", text: $viewModel.topicInput)
                        .textFieldStyle(.roundedBorder)
                }
                .padding()
                
                Divider()
            }
            
            // Content preview
            if viewModel.selectedFunction != .writeFromTopic && !content.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Selected Content")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    
                    ScrollView {
                        Text(content.truncated(to: 500))
                            .font(.system(.body, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 100)
                    .padding(8)
                    .background(Color.secondary.opacity(0.1))
                    .cornerRadius(8)
                }
                .padding(.horizontal)
                .padding(.top)
            }
            
            // Generate button
            HStack {
                Button(action: {
                    Task {
                        await viewModel.executeFunction(with: content)
                    }
                }) {
                    HStack(spacing: 8) {
                        if viewModel.isProcessing {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "sparkles")
                        }

                        Text(viewModel.isProcessing ?
                             LocalizedStringKey("Generating...") :
                                LocalizedStringKey("Generate"))
                    }
                    .frame(minWidth: 120)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 16)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.accentColor.opacity(isGenerateDisabled ? 0.5 : 1))
                    )
                    .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .disabled(isGenerateDisabled)
                
                if viewModel.isProcessing {
                    Button("Cancel") {
                        viewModel.cancel()
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding()
            
            Divider()
            
            // Generated result
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Result")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    
                    Spacer()
                    
                    if !viewModel.generatedText.isEmpty {
                        Button("Copy") {
                            NSPasteboard.copyString(viewModel.generatedText)
                        }
                        .buttonStyle(.borderless)
                        
                        Button("Clear") {
                            viewModel.clear()
                        }
                        .buttonStyle(.borderless)
                    }
                }
                
                ScrollView {
                    if viewModel.generatedText.isEmpty {
                        if viewModel.isProcessing {
                            HStack {
                                ProgressView()
                                Text("Generating content...")
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding()
                        } else {
                            Text("Generated content will appear here")
                                .foregroundStyle(.tertiary)
                                .frame(maxWidth: .infinity)
                                .padding()
                        }
                    } else {
                        Text(viewModel.generatedText)
                            .font(.system(.body))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .frame(maxHeight: 300)
                .padding(8)
                .background(Color.secondary.opacity(0.05))
                .cornerRadius(8)
            }
            .padding()
            
            Divider()
            
            // Footer actions
            HStack {
                Spacer()
                
                Button("Cancel") {
                    dismiss()
                }
                .buttonStyle(.bordered)
                
                Button("Insert") {
                    onInsert(viewModel.generatedText)
                }
                .buttonStyle(.borderedProminent)
                .disabled(viewModel.generatedText.isEmpty)
            }
            .padding()
        }
        .frame(width: 600, height: 700)
        .alert("Error", isPresented: $viewModel.showError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(LocalizedStringKey(viewModel.errorMessage ?? "Unknown error"))
        }
    }
}

// MARK: - Function Button

struct FunctionButton: View {
    let function: AIFunction
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: function.icon)
                    .font(.title2)
                
                Text(function.titleKey)
                    .font(.caption)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(isSelected ? Color.accentColor.opacity(0.1) : Color.clear)
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isSelected ? Color.accentColor : Color.secondary.opacity(0.3), lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(Text(function.descriptionKey))
    }
}

private extension AIFunction {
    var titleKey: LocalizedStringKey {
        switch self {
        case .rewrite:
            return "Rewrite"
        case .summarize:
            return "Summarize"
        case .writeFromTopic:
            return "Write from Topic"
        case .askQuestions:
            return "Ask Questions"
        }
    }

    var descriptionKey: LocalizedStringKey {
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

#Preview {
    AIAssistantPanel(
        viewModel: AIAssistantViewModel(),
        content: "This is some sample content that we want to process with AI.",
        onInsert: { _ in }
    )
}
