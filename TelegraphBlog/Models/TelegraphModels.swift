//
//  TelegraphModels.swift
//  TelegraphBlog
//
//  Models for Telegraph API responses
//

import Foundation

// MARK: - API Response Wrapper
struct TelegraphResponse<T: Codable>: Codable {
    let ok: Bool
    let result: T?
    let error: String?
}

// MARK: - Account
struct TelegraphAccount: Codable {
    let shortName: String
    let authorName: String?
    let authorUrl: String?
    let accessToken: String?
    let authUrl: String?
    let pageCount: Int?
    
    enum CodingKeys: String, CodingKey {
        case shortName = "short_name"
        case authorName = "author_name"
        case authorUrl = "author_url"
        case accessToken = "access_token"
        case authUrl = "auth_url"
        case pageCount = "page_count"
    }
}

// MARK: - Page
struct TelegraphPage: Codable {
    let path: String
    let url: String
    let title: String
    let description: String
    let authorName: String?
    let authorUrl: String?
    let imageUrl: String?
    let content: [TelegraphNode]?
    let views: Int
    let canEdit: Bool?
    
    enum CodingKeys: String, CodingKey {
        case path, url, title, description, content, views
        case authorName = "author_name"
        case authorUrl = "author_url"
        case imageUrl = "image_url"
        case canEdit = "can_edit"
    }
}

// MARK: - PageList
struct TelegraphPageList: Codable {
    let totalCount: Int
    let pages: [TelegraphPage]
    
    enum CodingKeys: String, CodingKey {
        case totalCount = "total_count"
        case pages
    }
}

// MARK: - PageViews
struct TelegraphPageViews: Codable {
    let views: Int
}

// MARK: - Node (DOM representation)
enum TelegraphNode: Codable {
    case text(String)
    case element(TelegraphNodeElement)
    
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        
        // Try to decode as string first
        if let text = try? container.decode(String.self) {
            self = .text(text)
            return
        }
        
        // Try to decode as element
        if let element = try? container.decode(TelegraphNodeElement.self) {
            self = .element(element)
            return
        }
        
        throw DecodingError.typeMismatch(
            TelegraphNode.self,
            DecodingError.Context(
                codingPath: decoder.codingPath,
                debugDescription: "Expected String or NodeElement"
            )
        )
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .text(let text):
            try container.encode(text)
        case .element(let element):
            try container.encode(element)
        }
    }
}

// MARK: - NodeElement
struct TelegraphNodeElement: Codable {
    let tag: String
    let attrs: [String: String]?
    let children: [TelegraphNode]?
    
    init(tag: String, attrs: [String: String]? = nil, children: [TelegraphNode]? = nil) {
        self.tag = tag
        self.attrs = attrs
        self.children = children
    }
}

// MARK: - Upload Response
struct TelegraphUploadResponse: Codable {
    let src: String?
    let error: String?
}

// MARK: - Available Tags
enum TelegraphTag: String, CaseIterable {
    case a, aside, b, blockquote, br, code, em
    case figcaption, figure, h3, h4, hr, i, iframe
    case img, li, ol, p, pre, s, strong, u, ul, video
}
