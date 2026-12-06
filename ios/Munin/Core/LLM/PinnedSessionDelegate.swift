// Copyright 2026 Munin Contributors
// SPDX-License-Identifier: Apache-2.0
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import CryptoKit
import Foundation
import os

// MARK: - PinnedSessionDelegate

/// URLSessionDelegate that validates TLS certificates against pinned SPKI hashes.
///
/// Certificate pinning is applied only to known LLM API hosts (api.openai.com and
/// api.anthropic.com). Requests to any other host — including custom base URLs and
/// proxy endpoints — fall through to default system trust evaluation.
///
/// Each pinned host is configured with a primary hash and a backup hash to support
/// smooth certificate rotation. When only the backup hash matches, a warning is logged
/// so the primary pin can be updated before it expires.
///
/// - Important: **Placeholder SPKI hashes are included.** Before release, replace them
///   with real SHA-256 SPKI hashes obtained for each host:
///   ```
///   echo | openssl s_client -connect api.openai.com:443 2>/dev/null \
///     | openssl x509 -pubkey -noout \
///     | openssl pkey -pubin -outform DER \
///     | openssl dgst -sha256 -binary \
///     | base64
///   ```
///
/// - Note: `hashExtractor` is a var to allow injection in tests. It must be set
///   before the URLSession makes its first request; do not mutate it concurrently.
final class PinnedSessionDelegate: NSObject, URLSessionDelegate, @unchecked Sendable {

    // MARK: - Pin Configuration

    /// A pair of SPKI pin hashes (SHA-256, Base64-encoded) for a single host.
    struct PinConfig: Sendable {
        /// The current, preferred SHA-256 SPKI hash (Base64-encoded).
        ///
        /// When a server certificate's public key matches this hash, the challenge is
        /// accepted without logging a warning. Update this value as part of planned
        /// certificate rotation before the current certificate expires.
        let primaryHash: String
        /// Fallback SHA-256 SPKI hash used during certificate rotation.
        ///
        /// Matching this hash allows the connection but logs a warning at `.warning`
        /// level so the primary pin can be updated before the backup certificate
        /// also expires. Must differ from `primaryHash`.
        let backupHash: String
    }

    // MARK: - Certificate Pinning Configuration

    /// Configuration source for certificate pins.
    ///
    /// In production, pins are loaded from `CertificatePins.plist` bundled in the app.
    /// This allows pin rotation via app updates without code changes. The plist structure:
    /// ```xml
    /// <dict>
    ///   <key>api.openai.com</key>
    ///   <dict>
    ///     <key>primaryHash</key><string>BASE64_HASH</string>
    ///     <key>backupHash</key><string>BASE64_HASH</string>
    ///   </dict>
    /// </dict>
    /// ```
    ///
    /// When the plist is missing (e.g. in tests), pinning is disabled and connections
    /// fall through to default system trust evaluation with a logged warning.
    struct CertificatePinningConfig: Sendable {
        let pins: [String: PinConfig]

        /// Loads pins from the bundled `CertificatePins.plist`.
        /// Returns an empty config (pinning disabled) if the file is absent or malformed.
        static func loadFromBundle(_ bundle: Bundle = .main) -> CertificatePinningConfig {
            guard let url = bundle.url(forResource: "CertificatePins", withExtension: "plist"),
                  let data = try? Data(contentsOf: url),
                  let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: [String: String]]
            else {
                Log.network.warning("CertificatePins.plist not found — certificate pinning disabled")
                return CertificatePinningConfig(pins: [:])
            }

            var result: [String: PinConfig] = [:]
            for (host, values) in dict {
                guard let primary = values["primaryHash"],
                      let backup = values["backupHash"] else {
                    Log.network.warning("Malformed pin entry for \(host, privacy: .public) — skipping")
                    continue
                }
                result[host] = PinConfig(primaryHash: primary, backupHash: backup)
            }

            let expectedHosts = ["api.openai.com", "api.anthropic.com", "api.openrouter.ai"]
            for host in expectedHosts where result[host] == nil {
                Log.network.warning("CertificatePins.plist missing entry for \(host, privacy: .public)")
            }

            Log.network.info("Loaded certificate pins for \(result.count, privacy: .public) host(s)")
            return CertificatePinningConfig(pins: result)
        }
    }

    // MARK: - Default Pins

    /// Default pin map loaded from bundled plist configuration.
    /// Returns empty when plist is absent, effectively disabling pinning with a warning.
    static let defaultPins: [String: PinConfig] = CertificatePinningConfig.loadFromBundle().pins

    // MARK: - Mutable State

    private let lock = NSLock()
    private var _pins: [String: PinConfig]

    /// Injectable hash extractor. Override in tests to supply deterministic hashes.
    /// In production this uses `PinnedSessionDelegate.spkiHash(for:)`.
    var hashExtractor: (SecCertificate) -> String? = PinnedSessionDelegate.spkiHash(for:)

    // MARK: - Init

    /// Creates a delegate with the given pin map. Defaults to ``defaultPins``.
    init(pins: [String: PinConfig] = PinnedSessionDelegate.defaultPins) {
        self._pins = pins
    }

    // MARK: - Pin Management

    /// Replaces the pin configuration for `host`. Intended for remote pin rotation.
    func updatePins(_ config: PinConfig, for host: String) {
        lock.lock()
        defer { lock.unlock() }
        _pins[host] = config
    }

    /// Returns a thread-safe snapshot of the current pin map.
    var pins: [String: PinConfig] {
        lock.lock()
        defer { lock.unlock() }
        return _pins
    }

    // MARK: - URLSessionDelegate

    /// Handles server authentication challenges by validating SPKI pins.
    ///
    /// The evaluation sequence is:
    /// 1. Ignore non-server-trust challenges and unknown hosts (default handling).
    /// 2. Evaluate the TLS chain via the system policy; cancel on failure.
    /// 3. Walk the certificate chain looking for a primary or backup SPKI hash match.
    ///    - Primary match → accept without logging.
    ///    - Backup match  → accept and log a `.warning` to prompt pin refresh.
    ///    - No match      → cancel the challenge and log an `.error`.
    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let serverTrust = challenge.protectionSpace.serverTrust else {
            completionHandler(.performDefaultHandling, nil)
            return
        }

        let host = challenge.protectionSpace.host

        // Unknown host: fall through to default system trust evaluation.
        guard let pinConfig = pins[host] else {
            completionHandler(.performDefaultHandling, nil)
            return
        }

        // Evaluate the TLS chain using the system policy first.
        var cfError: CFError?
        guard SecTrustEvaluateWithError(serverTrust, &cfError) else {
            Log.network.error("TLS trust evaluation failed for \(host, privacy: .public)")
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }

        // Walk the certificate chain looking for a matching SPKI hash.
        let certCount = SecTrustGetCertificateCount(serverTrust)
        for i in 0..<certCount {
            guard let cert = SecTrustGetCertificateAtIndex(serverTrust, i) else { continue }
            guard let hash = hashExtractor(cert) else { continue }

            if hash == pinConfig.primaryHash {
                completionHandler(.useCredential, URLCredential(trust: serverTrust))
                return
            }
            if hash == pinConfig.backupHash {
                Log.network.warning(
                    "Cert pinning: \(host, privacy: .public) matched backup pin — update primary soon"
                )
                completionHandler(.useCredential, URLCredential(trust: serverTrust))
                return
            }
        }

        Log.network.error(
            "Cert pinning FAILED for \(host, privacy: .public): no SPKI match in \(certCount) cert(s)"
        )
        completionHandler(.cancelAuthenticationChallenge, nil)
    }

    // MARK: - SPKI Hash Extraction

    /// Extracts the SHA-256 hash of a certificate's SubjectPublicKeyInfo (SPKI).
    ///
    /// Returns a Base64-encoded string, or `nil` if the certificate DER cannot be
    /// parsed. The SPKI is taken directly from the certificate's ASN.1 DER encoding,
    /// so pinning works for any public-key algorithm (RSA, EC, Ed25519, ML-DSA, …)
    /// without per-algorithm header tables.
    ///
    /// This matches the pin-generation pipeline documented above
    /// (`openssl x509 -pubkey | openssl pkey -pubin -outform DER | openssl dgst -sha256`).
    static func spkiHash(for certificate: SecCertificate) -> String? {
        let der = SecCertificateCopyData(certificate) as Data
        return spkiHash(fromCertificateDER: der)
    }

    /// SHA-256 SPKI pin for a certificate's DER bytes. Exposed for unit tests.
    static func spkiHash(fromCertificateDER der: Data) -> String? {
        guard let spki = extractSubjectPublicKeyInfo(fromCertificateDER: der) else {
            Log.network.warning("SPKI pin: failed to extract SubjectPublicKeyInfo from certificate DER")
            return nil
        }
        let digest = SHA256.hash(data: spki)
        return Data(digest).base64EncodedString()
    }

    /// Returns the DER-encoded `SubjectPublicKeyInfo` SEQUENCE from an X.509
    /// certificate, or `nil` if the structure is malformed.
    ///
    /// Walks `Certificate → tbsCertificate → subjectPublicKeyInfo` per RFC 5280
    /// without interpreting the key algorithm, so new key types keep working.
    static func extractSubjectPublicKeyInfo(fromCertificateDER der: Data) -> Data? {
        var offset = 0
        guard let cert = try? ASN1.consumeSequence(der, offset: &offset),
              offset == der.count else {
            return nil
        }

        var tbsOffset = 0
        guard let tbs = try? ASN1.consumeSequence(cert, offset: &tbsOffset) else {
            return nil
        }

        var cursor = 0
        // version [0] EXPLICIT is optional (DEFAULT v1).
        if cursor < tbs.count, tbs[cursor] == 0xa0 {
            guard (try? ASN1.skipTLV(tbs, offset: &cursor)) != nil else { return nil }
        }

        // serialNumber (INTEGER), signature (AlgorithmIdentifier), issuer, validity, subject.
        for _ in 0..<5 {
            guard (try? ASN1.skipTLV(tbs, offset: &cursor)) != nil else { return nil }
        }

        // subjectPublicKeyInfo — return the full SEQUENCE TLV bytes.
        let spkiStart = cursor
        guard (try? ASN1.skipTLV(tbs, offset: &cursor)) != nil, cursor <= tbs.count else {
            return nil
        }
        guard tbs[spkiStart] == 0x30 else { return nil }
        return tbs.subdata(in: spkiStart..<cursor)
    }
}

// MARK: - Minimal DER helpers

/// Tiny ASN.1 DER reader used only for locating SubjectPublicKeyInfo.
/// Intentionally rejects indefinite-length encodings (not used in X.509 certs).
private enum ASN1 {
    enum Error: Swift.Error {
        case truncated
        case indefiniteLength
        case unexpectedTag(UInt8)
    }

    static func consumeSequence(_ data: Data, offset: inout Int) throws -> Data {
        let tag = try readByte(data, offset: &offset)
        guard tag == 0x30 else { throw Error.unexpectedTag(tag) }
        let length = try readLength(data, offset: &offset)
        let end = offset + length
        guard end <= data.count else { throw Error.truncated }
        let content = data.subdata(in: offset..<end)
        offset = end
        return content
    }

    static func skipTLV(_ data: Data, offset: inout Int) throws {
        _ = try readByte(data, offset: &offset) // tag
        let length = try readLength(data, offset: &offset)
        let end = offset + length
        guard end <= data.count else { throw Error.truncated }
        offset = end
    }

    private static func readByte(_ data: Data, offset: inout Int) throws -> UInt8 {
        guard offset < data.count else { throw Error.truncated }
        let byte = data[offset]
        offset += 1
        return byte
    }

    private static func readLength(_ data: Data, offset: inout Int) throws -> Int {
        let first = try readByte(data, offset: &offset)
        if first & 0x80 == 0 {
            return Int(first)
        }
        let count = Int(first & 0x7f)
        guard count > 0 else { throw Error.indefiniteLength }
        guard count <= 4, offset + count <= data.count else { throw Error.truncated }
        var length = 0
        for _ in 0..<count {
            length = (length << 8) | Int(try readByte(data, offset: &offset))
        }
        return length
    }
}
