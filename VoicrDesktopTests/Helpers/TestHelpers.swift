import XCTest
import SwiftData
@testable import Voicr_Desktop

/// Creates an in-memory SwiftData ModelContainer for testing
func makeTestModelContainer() throws -> ModelContainer {
    let schema = Schema([
        Recording.self, Note.self, Rule.self,
        Correction.self, Snippet.self, AppSettings.self,
    ])
    let config = ModelConfiguration(isStoredInMemoryOnly: true)
    return try ModelContainer(for: schema, configurations: [config])
}

/// Creates a fresh UserDefaults suite for isolated testing
func makeTestUserDefaults() -> UserDefaults {
    let suiteName = "com.voicr-desktop.tests.\(UUID().uuidString)"
    return UserDefaults(suiteName: suiteName)!
}
