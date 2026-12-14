import os

/// Centralized loggers for the Voicr app using Apple's os.Logger
enum Log {
    static let app = Logger(subsystem: "pro.voicr.desktop", category: "app")
    static let recording = Logger(subsystem: "pro.voicr.desktop", category: "recording")
    static let api = Logger(subsystem: "pro.voicr.desktop", category: "api")
    static let hotkey = Logger(subsystem: "pro.voicr.desktop", category: "hotkey")
    static let correction = Logger(subsystem: "pro.voicr.desktop", category: "correction")
    static let settings = Logger(subsystem: "pro.voicr.desktop", category: "settings")
    static let rules = Logger(subsystem: "pro.voicr.desktop", category: "rules")
    static let text = Logger(subsystem: "pro.voicr.desktop", category: "text")
    static let storage = Logger(subsystem: "pro.voicr.desktop", category: "storage")
    static let snippets = Logger(subsystem: "pro.voicr.desktop", category: "snippets")
    static let ai = Logger(subsystem: "pro.voicr.desktop", category: "ai")
    static let models = Logger(subsystem: "pro.voicr.desktop", category: "models")
}
