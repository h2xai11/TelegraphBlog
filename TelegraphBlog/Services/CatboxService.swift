//
//  CatboxService.swift
//  TelegraphBlog
//
//  Image/file upload service using catbox.moe API
//

import Foundation

actor CatboxService {
    static let shared = CatboxService()

    private let apiURL = "https://catbox.moe/user/api.php"
    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 120
        session = URLSession(configuration: config)
    }

    func uploadFile(data: Data, filename: String, mimeType: String) async throws -> String {
        var request = URLRequest(url: URL(string: apiURL)!)
        request.httpMethod = "POST"
        request.setValue("text/plain", forHTTPHeaderField: "Accept")

        let boundary = UUID().uuidString
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"reqtype\"\r\n\r\n".data(using: .utf8)!)
        body.append("fileupload\r\n".data(using: .utf8)!)

        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"fileToUpload\"; filename=\"\(filename)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: \(mimeType)\r\n\r\n".data(using: .utf8)!)
        body.append(data)
        body.append("\r\n".data(using: .utf8)!)
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)

        request.httpBody = body
        request.setValue(String(body.count), forHTTPHeaderField: "Content-Length")

        let (responseData, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw CatboxError.invalidResponse
        }

        guard httpResponse.statusCode == 200 else {
            let bodyText = String(data: responseData, encoding: .utf8)
            throw CatboxError.httpError(httpResponse.statusCode, bodyText)
        }

        let responseText = (String(data: responseData, encoding: .utf8) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard responseText.hasPrefix("http") else {
            throw CatboxError.apiError(responseText.isEmpty ? "Unknown error" : responseText)
        }

        return responseText
    }
}

enum CatboxError: LocalizedError {
    case invalidResponse
    case httpError(Int, String?)
    case apiError(String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Invalid response from Catbox"
        case .httpError(let code, let body):
            if let body, !body.isEmpty {
                return "Catbox HTTP error \(code): \(body)"
            }
            return "Catbox HTTP error: \(code)"
        case .apiError(let message):
            return "Catbox API error: \(message)"
        }
    }
}
