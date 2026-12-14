import Foundation
import OSLog

/// Per-category `Logger` factories for the engine packages.
///
/// The app target has its own `Log` enum with the same subsystem — this exists
/// because packages can't reach app-target code. Categories are deliberately a
/// subset of the app's so Console.app filters keep working across the boundary.
public enum VoicrLog {
    private static let subsystem = "pro.voicr.desktop"

    public static let transcription = Logger(subsystem: subsystem, category: "transcription")
    public static let ai = Logger(subsystem: subsystem, category: "ai")
    public static let models = Logger(subsystem: subsystem, category: "models")
}
