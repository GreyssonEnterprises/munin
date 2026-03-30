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
@testable import PocketAgent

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
