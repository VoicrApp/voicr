import Foundation
import CryptoKit

/// Minimal AWS Signature Version 4 signer — enough to sign a single
/// `bedrock-runtime` JSON POST. Avoids pulling in the full AWS SDK.
enum SigV4Signer {
    /// Characters left unencoded in a canonical URI path segment (RFC 3986
    /// unreserved set, which AWS SigV4 also treats as unreserved).
    static let unreservedPathCharacters = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
    )

    /// Signs `request` in place. `canonicalPath` must be the exact, already
    /// percent-encoded path that appears in the request URL.
    ///
    /// `sessionToken` carries temporary (STS) credentials — when present it is
    /// added as the signed `x-amz-security-token` header (without it, STS/role
    /// credentials fail with a misleading "invalid credentials"). `date` is
    /// injectable so the signature is reproducible against a known test vector;
    /// production callers omit it and get the current time.
    static func sign(
        _ request: inout URLRequest,
        canonicalPath: String,
        body: Data,
        region: String,
        service: String,
        accessKeyID: String,
        secretAccessKey: String,
        sessionToken: String? = nil,
        date: Date = Date()
    ) {
        guard let host = request.url?.host else { return }

        let amzDate = formatted(date, "yyyyMMdd'T'HHmmss'Z'")
        let dateStamp = formatted(date, "yyyyMMdd")
        let payloadHash = hex(SHA256.hash(data: body))

        // Canonical headers must be sorted by lowercased name; build them as
        // pairs so an optional security-token slots into the right position.
        var headerPairs: [(name: String, value: String)] = [
            ("content-type", "application/json"),
            ("host", host),
            ("x-amz-content-sha256", payloadHash),
            ("x-amz-date", amzDate),
        ]
        if let sessionToken {
            headerPairs.append(("x-amz-security-token", sessionToken))
        }
        headerPairs.sort { $0.name < $1.name }
        let canonicalHeaders = headerPairs.map { "\($0.name):\($0.value)\n" }.joined()
        let signedHeaders = headerPairs.map(\.name).joined(separator: ";")

        let canonicalRequest = [
            "POST",
            canonicalPath,
            "",                       // empty canonical query string
            canonicalHeaders,
            signedHeaders,
            payloadHash,
        ].joined(separator: "\n")

        let scope = "\(dateStamp)/\(region)/\(service)/aws4_request"
        let stringToSign = [
            "AWS4-HMAC-SHA256",
            amzDate,
            scope,
            hex(SHA256.hash(data: Data(canonicalRequest.utf8))),
        ].joined(separator: "\n")

        let kDate = hmac(Data("AWS4\(secretAccessKey)".utf8), Data(dateStamp.utf8))
        let kRegion = hmac(kDate, Data(region.utf8))
        let kService = hmac(kRegion, Data(service.utf8))
        let kSigning = hmac(kService, Data("aws4_request".utf8))
        let signature = hex(hmac(kSigning, Data(stringToSign.utf8)))

        let authorization =
            "AWS4-HMAC-SHA256 " +
            "Credential=\(accessKeyID)/\(scope), " +
            "SignedHeaders=\(signedHeaders), " +
            "Signature=\(signature)"

        request.setValue(amzDate, forHTTPHeaderField: "X-Amz-Date")
        request.setValue(payloadHash, forHTTPHeaderField: "X-Amz-Content-Sha256")
        if let sessionToken {
            request.setValue(sessionToken, forHTTPHeaderField: "X-Amz-Security-Token")
        }
        request.setValue(authorization, forHTTPHeaderField: "Authorization")
    }

    private static func formatted(_ date: Date, _ format: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = format
        return formatter.string(from: date)
    }

    private static func hmac(_ key: Data, _ data: Data) -> Data {
        Data(HMAC<SHA256>.authenticationCode(for: data, using: SymmetricKey(data: key)))
    }

    private static func hex<Bytes: Sequence>(_ bytes: Bytes) -> String where Bytes.Element == UInt8 {
        bytes.map { String(format: "%02x", $0) }.joined()
    }
}
