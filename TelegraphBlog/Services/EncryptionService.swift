//
//  EncryptionService.swift
//  TelegraphBlog
//
//  AES-256-GCM encryption utilities
//

import Foundation
import CryptoKit
import Security

enum EncryptionService {
    static let payloadPrefix = "TB_ENC_V1:"
    static let saltLength = 16

    static func generateKey() -> SymmetricKey {
        SymmetricKey(size: .bits256)
    }

    static func generateSalt() throws -> Data {
        var bytes = [UInt8](repeating: 0, count: saltLength)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        guard status == errSecSuccess else {
            throw EncryptionError.encryptionFailed
        }
        return Data(bytes)
    }

    static func deriveKey(password: String, salt: Data) -> SymmetricKey {
        var data = Data(password.utf8)
        data.append(salt)
        let hash = SHA256.hash(data: data)
        return SymmetricKey(data: Data(hash))
    }

    static func encrypt(plaintext: String, key: SymmetricKey) throws -> Data {
        let data = Data(plaintext.utf8)
        let sealedBox = try AES.GCM.seal(data, using: key)
        guard let combined = sealedBox.combined else {
            throw EncryptionError.encryptionFailed
        }
        return combined
    }

    static func decrypt(ciphertext: Data, key: SymmetricKey) throws -> String {
        let box = try AES.GCM.SealedBox(combined: ciphertext)
        let data = try AES.GCM.open(box, using: key)
        guard let text = String(data: data, encoding: .utf8) else {
            throw EncryptionError.invalidPlaintext
        }
        return text
    }

    static func buildPayload(salt: Data, ciphertext: Data) -> Data {
        var payload = Data()
        payload.append(salt)
        payload.append(ciphertext)
        return payload
    }

    static func extractSalt(from payload: Data) -> Data? {
        guard payload.count > saltLength else { return nil }
        return payload.prefix(saltLength)
    }

    static func extractCiphertext(from payload: Data) -> Data? {
        guard payload.count > saltLength else { return nil }
        return payload.dropFirst(saltLength)
    }

    static func payloadString(from payload: Data) -> String {
        payload.base64EncodedString()
    }

    static func parsePayload(_ text: String) -> Data? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return nil
        }

        let base64: String
        if trimmed.hasPrefix(payloadPrefix) {
            base64 = String(trimmed.dropFirst(payloadPrefix.count))
        } else {
            base64 = trimmed
        }

        guard let data = Data(base64Encoded: base64), data.count > saltLength + 16 else {
            return nil
        }

        return data
    }

    static func decryptPayload(_ payload: Data, password: String) throws -> String {
        guard let salt = extractSalt(from: payload),
              let ciphertext = extractCiphertext(from: payload) else {
            throw EncryptionError.invalidPlaintext
        }
        let key = deriveKey(password: password, salt: salt)
        return try decrypt(ciphertext: ciphertext, key: key)
    }

    static func storeKey(_ key: SymmetricKey, forArticleId id: UUID) throws {
        let data = keyData(key)
        try KeychainService.shared.save(
            key: KeychainService.Keys.articleEncryptionKey(for: id),
            value: data.base64EncodedString()
        )
    }

    static func storeKey(_ key: SymmetricKey, forTelegraphPath path: String) throws {
        let data = keyData(key)
        try KeychainService.shared.save(
            key: KeychainService.Keys.telegraphEncryptionKey(for: path),
            value: data.base64EncodedString()
        )
    }

    static func loadKey(forArticleId id: UUID) -> SymmetricKey? {
        guard let encoded = (try? KeychainService.shared.load(
            key: KeychainService.Keys.articleEncryptionKey(for: id)
        )) ?? nil else {
            return nil
        }
        guard let data = Data(base64Encoded: encoded) else {
            return nil
        }
        return SymmetricKey(data: data)
    }

    static func loadKey(forTelegraphPath path: String) -> SymmetricKey? {
        guard let encoded = (try? KeychainService.shared.load(
            key: KeychainService.Keys.telegraphEncryptionKey(for: path)
        )) ?? nil else {
            return nil
        }
        guard let data = Data(base64Encoded: encoded) else {
            return nil
        }
        return SymmetricKey(data: data)
    }

    static func deleteKey(forArticleId id: UUID) {
        try? KeychainService.shared.delete(
            key: KeychainService.Keys.articleEncryptionKey(for: id)
        )
    }

    static func deleteKey(forTelegraphPath path: String) {
        try? KeychainService.shared.delete(
            key: KeychainService.Keys.telegraphEncryptionKey(for: path)
        )
    }

    private static func keyData(_ key: SymmetricKey) -> Data {
        key.withUnsafeBytes { Data($0) }
    }
}

enum EncryptionError: LocalizedError {
    case encryptionFailed
    case invalidPlaintext
    case missingKey

    var errorDescription: String? {
        switch self {
        case .encryptionFailed:
            return "Encryption failed"
        case .invalidPlaintext:
            return "Invalid plaintext"
        case .missingKey:
            return "Missing encryption key"
        }
    }
}
