import Foundation
import SwiftData
import CryptoKit

@Model
final class Note {
    var id: UUID
    var content: String
    var createdAt: Date
    var sourceRecordingId: UUID?
    var contentHash: String

    init(
        id: UUID = UUID(),
        content: String,
        createdAt: Date = Date(),
        sourceRecordingId: UUID? = nil
    ) {
        self.id = id
        self.content = content
        self.createdAt = createdAt
        self.sourceRecordingId = sourceRecordingId
        self.contentHash = Note.generateContentHash(content)
    }

    var preview: String {
        let maxLength = 100
        if content.count <= maxLength {
            return content
        }
        return String(content.prefix(maxLength)) + "..."
    }

    static func generateContentHash(_ content: String) -> String {
        let data = Data(content.utf8)
        let hash = Insecure.MD5.hash(data: data)
        return hash.map { String(format: "%02x", $0) }.joined()
    }

    func updateContent(_ newContent: String) {
        content = newContent
        contentHash = Note.generateContentHash(newContent)
    }
}
