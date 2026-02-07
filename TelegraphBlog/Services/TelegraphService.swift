//
//  TelegraphService.swift
//  TelegraphBlog
//
//  Telegraph API service for all API interactions
//

import Foundation

actor TelegraphService {
    static let shared = TelegraphService()
    
    private let baseURL = "https://api.telegra.ph"
    private let uploadURL = "https://telegra.ph/upload"
    private let session: URLSession
    
    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 60
        self.session = URLSession(configuration: config)
    }
    
    // MARK: - Account Methods
    
    /// Create a new Telegraph account
    func createAccount(
        shortName: String,
        authorName: String? = nil,
        authorUrl: String? = nil
    ) async throws -> TelegraphAccount {
        var params: [String: String] = ["short_name": shortName]
        if let authorName = authorName {
            params["author_name"] = authorName
        }
        if let authorUrl = authorUrl {
            params["author_url"] = authorUrl
        }
        
        let response: TelegraphResponse<TelegraphAccount> = try await request(
            method: "createAccount",
            params: params
        )
        
        guard response.ok, let result = response.result else {
            throw TelegraphError.apiError(response.error ?? "Unknown error")
        }
        
        return result
    }
    
    /// Edit account info
    func editAccountInfo(
        accessToken: String,
        shortName: String? = nil,
        authorName: String? = nil,
        authorUrl: String? = nil
    ) async throws -> TelegraphAccount {
        var params: [String: String] = ["access_token": accessToken]
        if let shortName = shortName {
            params["short_name"] = shortName
        }
        if let authorName = authorName {
            params["author_name"] = authorName
        }
        if let authorUrl = authorUrl {
            params["author_url"] = authorUrl
        }
        
        let response: TelegraphResponse<TelegraphAccount> = try await request(
            method: "editAccountInfo",
            params: params
        )
        
        guard response.ok, let result = response.result else {
            throw TelegraphError.apiError(response.error ?? "Unknown error")
        }
        
        return result
    }
    
    /// Get account info
    func getAccountInfo(
        accessToken: String,
        fields: [String] = ["short_name", "author_name", "author_url", "page_count"]
    ) async throws -> TelegraphAccount {
        let fieldsJSON = try JSONEncoder().encode(fields)
        let fieldsString = String(data: fieldsJSON, encoding: .utf8) ?? "[]"
        
        let params: [String: String] = [
            "access_token": accessToken,
            "fields": fieldsString
        ]
        
        let response: TelegraphResponse<TelegraphAccount> = try await request(
            method: "getAccountInfo",
            params: params
        )
        
        guard response.ok, let result = response.result else {
            throw TelegraphError.apiError(response.error ?? "Unknown error")
        }
        
        return result
    }
    
    /// Revoke access token and get a new one
    func revokeAccessToken(accessToken: String) async throws -> TelegraphAccount {
        let params: [String: String] = ["access_token": accessToken]
        
        let response: TelegraphResponse<TelegraphAccount> = try await request(
            method: "revokeAccessToken",
            params: params
        )
        
        guard response.ok, let result = response.result else {
            throw TelegraphError.apiError(response.error ?? "Unknown error")
        }
        
        return result
    }
    
    // MARK: - Page Methods
    
    /// Create a new page
    func createPage(
        accessToken: String,
        title: String,
        content: [TelegraphNode],
        authorName: String? = nil,
        authorUrl: String? = nil,
        returnContent: Bool = false
    ) async throws -> TelegraphPage {
        let contentJSON = try JSONEncoder().encode(content)
        let contentString = String(data: contentJSON, encoding: .utf8) ?? "[]"
        if contentJSON.count > 64 * 1024 {
            throw TelegraphError.apiError("CONTENT_TOO_LONG (max 64KB)")
        }
        
        var params: [String: String] = [
            "access_token": accessToken,
            "title": title,
            "content": contentString,
            "return_content": returnContent ? "true" : "false"
        ]
        
        if let authorName = authorName {
            params["author_name"] = authorName
        }
        if let authorUrl = authorUrl {
            params["author_url"] = authorUrl
        }
        
        let response: TelegraphResponse<TelegraphPage> = try await request(
            method: "createPage",
            params: params,
            httpMethod: "POST"
        )
        
        guard response.ok, let result = response.result else {
            throw TelegraphError.apiError(response.error ?? "Unknown error")
        }
        
        return result
    }
    
    /// Edit an existing page
    func editPage(
        accessToken: String,
        path: String,
        title: String,
        content: [TelegraphNode],
        authorName: String? = nil,
        authorUrl: String? = nil,
        returnContent: Bool = false
    ) async throws -> TelegraphPage {
        let contentJSON = try JSONEncoder().encode(content)
        let contentString = String(data: contentJSON, encoding: .utf8) ?? "[]"
        if contentJSON.count > 64 * 1024 {
            throw TelegraphError.apiError("CONTENT_TOO_LONG (max 64KB)")
        }
        
        var params: [String: String] = [
            "access_token": accessToken,
            "title": title,
            "content": contentString,
            "return_content": returnContent ? "true" : "false"
        ]
        
        if let authorName = authorName {
            params["author_name"] = authorName
        }
        if let authorUrl = authorUrl {
            params["author_url"] = authorUrl
        }
        
        let response: TelegraphResponse<TelegraphPage> = try await request(
            method: "editPage/\(path)",
            params: params,
            httpMethod: "POST"
        )
        
        guard response.ok, let result = response.result else {
            throw TelegraphError.apiError(response.error ?? "Unknown error")
        }
        
        return result
    }
    
    /// Get a page by path
    func getPage(path: String, returnContent: Bool = true) async throws -> TelegraphPage {
        let params: [String: String] = [
            "return_content": returnContent ? "true" : "false"
        ]
        
        let response: TelegraphResponse<TelegraphPage> = try await request(
            method: "getPage/\(path)",
            params: params
        )
        
        guard response.ok, let result = response.result else {
            throw TelegraphError.apiError(response.error ?? "Unknown error")
        }
        
        return result
    }
    
    /// Get list of pages for an account
    func getPageList(
        accessToken: String,
        offset: Int = 0,
        limit: Int = 50
    ) async throws -> TelegraphPageList {
        let params: [String: String] = [
            "access_token": accessToken,
            "offset": String(offset),
            "limit": String(min(limit, 200))
        ]
        
        let response: TelegraphResponse<TelegraphPageList> = try await request(
            method: "getPageList",
            params: params
        )
        
        guard response.ok, let result = response.result else {
            throw TelegraphError.apiError(response.error ?? "Unknown error")
        }
        
        return result
    }
    
    /// Get page views
    func getViews(
        path: String,
        year: Int? = nil,
        month: Int? = nil,
        day: Int? = nil,
        hour: Int? = nil
    ) async throws -> TelegraphPageViews {
        var params: [String: String] = [:]
        
        if let year = year {
            params["year"] = String(year)
        }
        if let month = month {
            params["month"] = String(month)
        }
        if let day = day {
            params["day"] = String(day)
        }
        if let hour = hour {
            params["hour"] = String(hour)
        }
        
        let response: TelegraphResponse<TelegraphPageViews> = try await request(
            method: "getViews/\(path)",
            params: params
        )
        
        guard response.ok, let result = response.result else {
            throw TelegraphError.apiError(response.error ?? "Unknown error")
        }
        
        return result
    }
    
    // MARK: - Media Upload
    
    /// Upload an image or video file
    func uploadMedia(data: Data, filename: String, mimeType: String) async throws -> String {
        var request = URLRequest(url: URL(string: uploadURL)!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        
        let boundary = UUID().uuidString
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        
        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: \(mimeType)\r\n\r\n".data(using: .utf8)!)
        body.append(data)
        body.append("\r\n".data(using: .utf8)!)
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)
        
        request.httpBody = body
        request.setValue(String(body.count), forHTTPHeaderField: "Content-Length")
        
        let (responseData, response) = try await session.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            if let results = try? JSONDecoder().decode([TelegraphUploadResponse].self, from: responseData),
               let first = results.first,
               let error = first.error {
                throw TelegraphError.apiError(error)
            }
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
            if let responseBody = String(data: responseData, encoding: .utf8),
               !responseBody.isEmpty {
                throw TelegraphError.apiError("HTTP \(statusCode): \(responseBody)")
            }
            throw TelegraphError.httpError(statusCode)
        }
        
        // Response is an array
        let results = try JSONDecoder().decode([TelegraphUploadResponse].self, from: responseData)
        
        guard let first = results.first, let src = first.src else {
            if let error = results.first?.error {
                throw TelegraphError.apiError(error)
            }
            throw TelegraphError.uploadFailed
        }
        
        return "https://telegra.ph\(src)"
    }
    
    // MARK: - Private Methods
    
    private func request<T: Codable>(
        method: String,
        params: [String: String],
        httpMethod: String = "GET"
    ) async throws -> T {
        var urlComponents = URLComponents(string: "\(baseURL)/\(method)")!
        let encodedQuery = encodeParams(params)

        if httpMethod == "GET" {
            urlComponents.queryItems = params.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        
        guard let url = urlComponents.url else {
            throw TelegraphError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = httpMethod

        if httpMethod == "POST" {
            request.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
            request.httpBody = encodedQuery.data(using: .utf8)
        }
        
        let (data, response) = try await session.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw TelegraphError.invalidResponse
        }
        
        guard httpResponse.statusCode == 200 else {
            throw TelegraphError.httpError(httpResponse.statusCode)
        }
        
        let decoder = JSONDecoder()
        return try decoder.decode(T.self, from: data)
    }

    private func encodeParams(_ params: [String: String]) -> String {
        var components = URLComponents()
        components.queryItems = params.map { URLQueryItem(name: $0.key, value: $0.value) }
        return components.percentEncodedQuery ?? ""
    }
}

// MARK: - Errors
enum TelegraphError: LocalizedError {
    case invalidURL
    case invalidResponse
    case httpError(Int)
    case apiError(String)
    case uploadFailed
    case notConfigured
    
    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid URL"
        case .invalidResponse:
            return "Invalid response from server"
        case .httpError(let code):
            return "HTTP error: \(code)"
        case .apiError(let message):
            return "API error: \(message)"
        case .uploadFailed:
            return "Failed to upload media"
        case .notConfigured:
            return "Telegraph account not configured"
        }
    }
}
