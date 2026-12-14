import Foundation

/// One locally installed Ollama model, as reported by `GET /api/tags`.
public struct OllamaModel: Identifiable, Sendable, Equatable {
    /// The id passed as `model` in chat requests, e.g. "qwen3:32b".
    public let name: String
    /// Human-readable parameter count as Ollama reports it, e.g. "32.8B".
    public let parameterSizeText: String?
    /// Parsed parameter count in billions, for sorting + the weak-model warning.
    public let parameterBillions: Double?
    /// On-disk size in bytes.
    public let sizeBytes: Int64?

    public var id: String { name }

    public init(name: String, parameterSizeText: String?, parameterBillions: Double?, sizeBytes: Int64?) {
        self.name = name
        self.parameterSizeText = parameterSizeText
        self.parameterBillions = parameterBillions
        self.sizeBytes = sizeBytes
    }
}

/// Discovery for the On-device (Ollama) path: is Ollama running, and which
/// models does it have? UI drives its three states straight off this.
public enum OllamaService {
    public enum Status: Sendable, Equatable {
        /// Nothing answered on the Ollama port — not installed or not running.
        case notDetected
        /// Ollama responded; the list may be empty ("no models" state).
        /// Sorted largest parameter count first, so `first` is the
        /// recommended pick.
        case ready([OllamaModel])
    }

    /// Models below this many billions of parameters get the quality warning
    /// in the picker (small models produce poor summaries).
    public static let weakModelThresholdBillions = 7.9

    public static func probe(baseURL: String = OllamaAdapter.baseURL) async -> Status {
        guard let request = OllamaWire.buildTagsRequest(baseURL: baseURL) else {
            return .notDetected
        }
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let models = OllamaWire.parseTags(data)
        else { return .notDetected }

        let sorted = models.sorted {
            ($0.parameterBillions ?? 0, $0.name) > ($1.parameterBillions ?? 0, $1.name)
        }
        return .ready(sorted)
    }
}
