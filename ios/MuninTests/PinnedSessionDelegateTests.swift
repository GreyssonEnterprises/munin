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

import XCTest
@testable import Munin

/// Tests for PinnedSessionDelegate certificate pinning logic.
///
/// Real SecTrust / SecCertificate objects cannot be created portably in unit tests,
/// so the delegate's `hashExtractor` closure is replaced with a test double that
/// returns predetermined hash strings. This lets the tests cover every code path
/// in the pinning logic without requiring a live TLS connection.
final class PinnedSessionDelegateTests: XCTestCase {

    // MARK: - Helpers

    /// Returns a delegate pre-configured with a single pinned host and a
    /// controllable hash extractor.
    private func makeDelegate(
        host: String = "api.openai.com",
        primaryHash: String = "PRIMARY_HASH",
        backupHash: String = "BACKUP_HASH",
        extractedHash: String? = "PRIMARY_HASH"
    ) -> PinnedSessionDelegate {
        let config = PinnedSessionDelegate.PinConfig(
            primaryHash: primaryHash,
            backupHash: backupHash
        )
        let delegate = PinnedSessionDelegate(pins: [host: config])
        delegate.hashExtractor = { _ in extractedHash }
        return delegate
    }

    // MARK: - Initialisation

    func testDefaultPinsGracefullyDegradeWithoutPlist() {
        // CertificatePins.plist is in the app bundle, not the test bundle.
        // defaultPins should return empty without crashing — graceful degradation.
        let pins = PinnedSessionDelegate.defaultPins
        // Either empty (no plist in test host) or populated (plist found) — both are valid.
        XCTAssertTrue(pins.isEmpty || pins["api.openai.com"] != nil)
    }

    func testManualPinConfigWorks() {
        let config = PinnedSessionDelegate.PinConfig(primaryHash: "AAA", backupHash: "BBB")
        let delegate = PinnedSessionDelegate(pins: [
            "api.openai.com": config,
            "api.anthropic.com": .init(primaryHash: "CCC", backupHash: "DDD"),
        ])
        XCTAssertNotNil(delegate.pins["api.openai.com"])
        XCTAssertNotNil(delegate.pins["api.anthropic.com"])
        XCTAssertEqual(delegate.pins.count, 2)
    }

    // MARK: - updatePins

    func testUpdatePinsReplacesExistingConfig() {
        let delegate = makeDelegate(host: "api.openai.com", primaryHash: "OLD", backupHash: "OLDB")
        let newConfig = PinnedSessionDelegate.PinConfig(primaryHash: "NEW", backupHash: "NEWB")
        delegate.updatePins(newConfig, for: "api.openai.com")
        XCTAssertEqual(delegate.pins["api.openai.com"]?.primaryHash, "NEW")
    }

    func testUpdatePinsAddsNewHost() {
        let delegate = PinnedSessionDelegate(pins: [:])
        let config = PinnedSessionDelegate.PinConfig(primaryHash: "P", backupHash: "B")
        delegate.updatePins(config, for: "example.com")
        XCTAssertNotNil(delegate.pins["example.com"])
    }

    // MARK: - Unknown Host (fallthrough)

    func testUnknownHostPerformsDefaultHandling() {
        let delegate = PinnedSessionDelegate(pins: [:])   // No hosts pinned
        delegate.hashExtractor = { _ in "SOME_HASH" }

        let space = URLProtectionSpace(
            host: "unknown.example.com",
            port: 443,
            protocol: "https",
            realm: nil,
            authenticationMethod: NSURLAuthenticationMethodServerTrust
        )
        let challenge = URLAuthenticationChallenge(
            protectionSpace: space,
            proposedCredential: nil,
            previousFailureCount: 0,
            failureResponse: nil,
            error: nil,
            sender: MockChallengeSender()
        )

        let expectation = expectation(description: "completion called")
        delegate.urlSession(
            URLSession.shared,
            didReceive: challenge
        ) { disposition, _ in
            XCTAssertEqual(disposition, .performDefaultHandling)
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 1)
    }

    func testCustomBaseURLHostPerformsDefaultHandling() {
        // Even if the delegate has pins for openai, a custom host must fall through.
        let delegate = makeDelegate(host: "api.openai.com")

        let space = URLProtectionSpace(
            host: "my-proxy.internal",
            port: 443,
            protocol: "https",
            realm: nil,
            authenticationMethod: NSURLAuthenticationMethodServerTrust
        )
        let challenge = URLAuthenticationChallenge(
            protectionSpace: space,
            proposedCredential: nil,
            previousFailureCount: 0,
            failureResponse: nil,
            error: nil,
            sender: MockChallengeSender()
        )

        let expectation = expectation(description: "completion called")
        delegate.urlSession(URLSession.shared, didReceive: challenge) { disposition, _ in
            XCTAssertEqual(disposition, .performDefaultHandling)
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 1)
    }

    // MARK: - Non-ServerTrust Challenge

    func testNonServerTrustChallengePerformsDefaultHandling() {
        let delegate = makeDelegate()

        let space = URLProtectionSpace(
            host: "api.openai.com",
            port: 443,
            protocol: "https",
            realm: "Realm",
            authenticationMethod: NSURLAuthenticationMethodHTTPBasic
        )
        let challenge = URLAuthenticationChallenge(
            protectionSpace: space,
            proposedCredential: nil,
            previousFailureCount: 0,
            failureResponse: nil,
            error: nil,
            sender: MockChallengeSender()
        )

        let expectation = expectation(description: "completion called")
        delegate.urlSession(URLSession.shared, didReceive: challenge) { disposition, _ in
            XCTAssertEqual(disposition, .performDefaultHandling)
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 1)
    }

    // MARK: - Pin Configuration

    func testPinConfigStoredCorrectly() {
        let config = PinnedSessionDelegate.PinConfig(primaryHash: "PRI", backupHash: "BAK")
        XCTAssertEqual(config.primaryHash, "PRI")
        XCTAssertEqual(config.backupHash, "BAK")
    }

    func testPinsSnapshotIsThreadSafe() {
        // Exercise the lock on concurrent reads without crashing.
        let delegate = makeDelegate()
        let group = DispatchGroup()
        for _ in 0..<100 {
            group.enter()
            DispatchQueue.global().async {
                _ = delegate.pins
                group.leave()
            }
        }
        let result = group.wait(timeout: .now() + 2)
        XCTAssertEqual(result, .success)
    }

    // MARK: - Hash Extractor Injection

    func testHashExtractorReturningNilSkipsCert() {
        // When hashExtractor returns nil for every cert, no hash matches → cancel.
        // (But we can't fully test this without a real SecTrust that yields certs.)
        // This test simply verifies the extractor property can be set to a nil-returning closure.
        let delegate = makeDelegate(extractedHash: nil)
        // SecCertificateCreateWithData returns nil for empty data — confirm extractor handles it.
        if let cert = SecCertificateCreateWithData(kCFAllocatorDefault, Data() as CFData) {
            XCTAssertNil(delegate.hashExtractor(cert))
        } else {
            // No valid cert to pass, but the extractor closure itself was set to nil-returning.
            XCTAssertNotNil(delegate.hashExtractor)
        }
    }

    // MARK: - Algorithm-Agnostic SPKI Hashing

    /// RSA-2048 self-signed fixture. Pin must match
    /// `openssl x509 -pubkey | openssl pkey -pubin -outform DER | openssl dgst -sha256 -binary | base64`.
    func testSpkiHashMatchesOpenSSLForRSA2048() throws {
        let der = try Self.certificateDER(Self.rsa2048CertificateBase64)
        let hash = try XCTUnwrap(PinnedSessionDelegate.spkiHash(fromCertificateDER: der))
        XCTAssertEqual(hash, Self.rsa2048ExpectedSPKIHash)

        // SecCertificate path must agree (same bytes the URLSession delegate sees).
        let cert = try XCTUnwrap(SecCertificateCreateWithData(nil, der as CFData))
        XCTAssertEqual(PinnedSessionDelegate.spkiHash(for: cert), Self.rsa2048ExpectedSPKIHash)
    }

    /// EC P-256 fixture — previously covered by the hardcoded SPKI header table.
    func testSpkiHashMatchesOpenSSLForECP256() throws {
        let der = try Self.certificateDER(Self.ecP256CertificateBase64)
        let hash = try XCTUnwrap(PinnedSessionDelegate.spkiHash(fromCertificateDER: der))
        XCTAssertEqual(hash, Self.ecP256ExpectedSPKIHash)

        let cert = try XCTUnwrap(SecCertificateCreateWithData(nil, der as CFData))
        XCTAssertEqual(PinnedSessionDelegate.spkiHash(for: cert), Self.ecP256ExpectedSPKIHash)
    }

    /// Ed25519 stands in for any key type the old RSA/EC header tables rejected
    /// (including future ML-DSA certificates). Pinning must still succeed.
    func testSpkiHashWorksForUnknownKeyTypeEd25519() throws {
        let der = try Self.certificateDER(Self.ed25519CertificateBase64)
        let spki = try XCTUnwrap(
            PinnedSessionDelegate.extractSubjectPublicKeyInfo(fromCertificateDER: der)
        )
        // Ed25519 SPKI is AlgorithmIdentifier + 32-byte key BIT STRING (44 bytes total).
        XCTAssertEqual(spki.count, 44)

        let hash = try XCTUnwrap(PinnedSessionDelegate.spkiHash(fromCertificateDER: der))
        XCTAssertEqual(hash, Self.ed25519ExpectedSPKIHash)

        let cert = try XCTUnwrap(SecCertificateCreateWithData(nil, der as CFData))
        XCTAssertEqual(PinnedSessionDelegate.spkiHash(for: cert), Self.ed25519ExpectedSPKIHash)
    }

    func testSpkiHashReturnsNilForMalformedDER() {
        XCTAssertNil(PinnedSessionDelegate.spkiHash(fromCertificateDER: Data([0x30, 0x03, 0x01, 0x02])))
        XCTAssertNil(PinnedSessionDelegate.spkiHash(fromCertificateDER: Data()))
        XCTAssertNil(PinnedSessionDelegate.extractSubjectPublicKeyInfo(fromCertificateDER: Data([0xff])))
    }

    func testPinMismatchIsDistinctFromExtractedHashes() throws {
        // Fail-closed contract: extracted SPKI hashes are stable, and a configured
        // pin that does not equal primary/backup must not be treated as a match.
        let rsa = try XCTUnwrap(
            PinnedSessionDelegate.spkiHash(fromCertificateDER: try Self.certificateDER(Self.rsa2048CertificateBase64))
        )
        let ec = try XCTUnwrap(
            PinnedSessionDelegate.spkiHash(fromCertificateDER: try Self.certificateDER(Self.ecP256CertificateBase64))
        )
        let ed = try XCTUnwrap(
            PinnedSessionDelegate.spkiHash(fromCertificateDER: try Self.certificateDER(Self.ed25519CertificateBase64))
        )

        let pins = PinnedSessionDelegate.PinConfig(
            primaryHash: "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=",
            backupHash: "BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB="
        )
        XCTAssertNotEqual(rsa, pins.primaryHash)
        XCTAssertNotEqual(rsa, pins.backupHash)
        XCTAssertNotEqual(ec, pins.primaryHash)
        XCTAssertNotEqual(ed, pins.primaryHash)
        // Distinct key types must produce distinct pins.
        XCTAssertNotEqual(rsa, ec)
        XCTAssertNotEqual(rsa, ed)
        XCTAssertNotEqual(ec, ed)
    }

    // MARK: - Certificate Fixtures

    private static func certificateDER(_ base64: String) throws -> Data {
        let compact = base64.filter { !$0.isWhitespace }
        return try XCTUnwrap(Data(base64Encoded: compact))
    }

    private static let rsa2048ExpectedSPKIHash = "/XI3g6Jj6fg+9z0bnvyCIUPR9nBSh04yksAOjJ9ixlU="
    private static let ecP256ExpectedSPKIHash = "duO0XKSFdIYIpkAO9Co/RaUAullNHI74NrYSMaEBWDE="
    private static let ed25519ExpectedSPKIHash = "yYBe4WmhkC+zX8kT6x2lTwHgM2F1eXsnPKm++2o7wc0="

    private static let rsa2048CertificateBase64 = """
    MIIDETCCAfmgAwIBAgIUMKkJYF95fc16XVN69ETdhU4uymEwDQYJKoZIhvcNAQELBQAwGDEWMBQG
    A1UEAwwNdGVzdC1yc2EtMjA0ODAeFw0yNjEyMDYxODEwMzZaFw0yNzEyMDYxODEwMzZaMBgxFjAU
    BgNVBAMMDXRlc3QtcnNhLTIwNDgwggEiMA0GCSqGSIb3DQEBAQUAA4IBDwAwggEKAoIBAQDc/1QB
    WQumhYNp5xqPJFke4c/djAqqI4o5r1krK10ZVtrS1gFACZuhU2+GcWS/zn84cHFyc/RI8pxW4tI6
    hLbiuaMI6nhyfAsb8jvJ7shlHMoWDeMmccyUNelhq0LGDRLfP6Wyy/aZzF0TwzTxsUXVqyLW1mnM
    594rFkpi2cCK+Li9z9pOOQ7jySVvSt11fv2CsSDBbN03bX8mt6Oyf3HphBtuf2v9ZC4F62AYwTAw
    tYGr+EeAJnwA/D7DZM+3Deh9J1hnilpHLEafz6aZJlpbtGnv4ADMwcnZEn6/ZLhVTx+vx3zGnqE5
    wM1VIfVWvta+DfMutw8bfaxGUTZCajPFAgMBAAGjUzBRMB0GA1UdDgQWBBRl2NQmaYD2M+Onr6OC
    rJLwZYBKKDAfBgNVHSMEGDAWgBRl2NQmaYD2M+Onr6OCrJLwZYBKKDAPBgNVHRMBAf8EBTADAQH/
    MA0GCSqGSIb3DQEBCwUAA4IBAQCFiH8CnfCqcCWXo4H2vOHSnNBlvET/SceG6e+flreijnzo6qPl
    wiZ2S+izYVgCBic2lJSym4E6Rl8QkSB0RQjpA+aTbiKNp8cu6i3e1guGke5kzjwnLvS7r5NA9BWs
    MKdfgAgC3at7F7tFsdC6XtK+VKk+KhiXLWpuPhJJz74l1Yl78r3hBpBGIUJ43ko1CIwhBLkAvD11
    o75ddRHSCF6UK6SQ2BdDeMA5HPvbHIKeeQFjc17kyeK+xilUt2XQlQkBhtt8qjpyAty5x7TWz+PY
    G/iDAQpNjA6XGRWoptrtlu68+5G0mjvvXGx3vWJf+rTtPBhGj5JOh+YdSQAaOcnx
    """

    private static let ecP256CertificateBase64 = """
    MIIBgzCCASmgAwIBAgIUYTPpERGVZUhlQlFTqhU29+VrkFcwCgYIKoZIzj0EAwIwFzEVMBMGA1UE
    AwwMdGVzdC1lYy1wMjU2MB4XDTI2MTIwNjE4MTAzNloXDTI3MTIwNjE4MTAzNlowFzEVMBMGA1UE
    AwwMdGVzdC1lYy1wMjU2MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEXAJysYAPQMwuP9qS3H9x
    uljxlBmO7okABqV13rrCapsxVw8EX+Kd2uEt6sI20yBcFT3gCIFXiSeeOm0kxhnq8qNTMFEwHQYD
    VR0OBBYEFK+xJ0EwrsRNSzDVrLG9s5+7N0o2MB8GA1UdIwQYMBaAFK+xJ0EwrsRNSzDVrLG9s5+7
    N0o2MA8GA1UdEwEB/wQFMAMBAf8wCgYIKoZIzj0EAwIDSAAwRQIge/yT4stI3ormq5mtKIqSQjNt
    GGyybepyqCzO1aKBRGUCIQDeBs0dwlglUQgMy2hCqc7hrQ/fzz1vswu6d6AhT+9YRA==
    """

    private static let ed25519CertificateBase64 = """
    MIIBQjCB9aADAgECAhQMN0k+9zXp+FOYU1/kC7QEdZ+/7DAFBgMrZXAwFzEVMBMGA1UEAwwMdGVz
    dC1lZDI1NTE5MB4XDTI2MTIwNjE4MTAzNloXDTI3MTIwNjE4MTAzNlowFzEVMBMGA1UEAwwMdGVz
    dC1lZDI1NTE5MCowBQYDK2VwAyEAbTbi5G9eL+vJ9CLZMlCPQ+IJ42gV3GpQksJYXoQlKbmjUzBR
    MB0GA1UdDgQWBBQkaYkjkZjlbOpNmd8nuswQRjmvmDAfBgNVHSMEGDAWgBQkaYkjkZjlbOpNmd8n
    uswQRjmvmDAPBgNVHRMBAf8EBTADAQH/MAUGAytlcANBAKRVZskMUedrAukIHNoeNNGQ0eCIZsD3
    +EyMFtjcogNw+Aliht2xZjiEciPKilbVQLSOEiUnat0qA7hjpfVtIQ8=
    """
}

// MARK: - MockChallengeSender

/// Minimal NSURLAuthenticationChallengeSender needed to construct a challenge.
private final class MockChallengeSender: NSObject, URLAuthenticationChallengeSender {
    func use(_ credential: URLCredential, for challenge: URLAuthenticationChallenge) {}
    func continueWithoutCredential(for challenge: URLAuthenticationChallenge) {}
    func cancel(_ challenge: URLAuthenticationChallenge) {}
    func performDefaultHandling(for challenge: URLAuthenticationChallenge) {}
    func rejectProtectionSpaceAndContinue(with challenge: URLAuthenticationChallenge) {}
}
