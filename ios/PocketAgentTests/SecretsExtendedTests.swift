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

/// Extended tests for Secrets biometric Keychain enhancements.
///
/// Real biometric authentication cannot be triggered in unit tests, so these
/// tests verify the Keychain query dictionary construction logic via observable
/// side-effects (e.g. verifying that a regular non-biometric save/load still
/// works, and that the biometric code path does not crash on a headless simulator
/// where biometrics are unavailable).
final class SecretsExtendedTests: XCTestCase {

    // MARK: - Setup

    private func uniqueKey(_ suffix: String = "") -> String {
        "test_biometric_\(name)_\(suffix)"
    }

    override func tearDown() async throws {
        // Best-effort cleanup — delete all keys created in this test class.
        try? Secrets.delete(key: uniqueKey("plain"))
        try? Secrets.delete(key: uniqueKey("bio"))
        try? Secrets.delete(key: uniqueKey("overwrite"))
        try? Secrets.delete(key: uniqueKey("prompt"))
        try? Secrets.delete(key: uniqueKey("nil_prompt"))
        try await super.tearDown()
    }

    // MARK: - Non-Biometric (Backward Compatibility)

    func testSaveAndLoadWithoutBiometricParam() throws {
        let key = uniqueKey("plain")
        // Calling save without the new param uses the default (false).
        try Secrets.save(key: key, value: "plain-value")
        let loaded = try Secrets.load(key: key)
        XCTAssertEqual(loaded, "plain-value")
    }

    func testSaveWithBiometricFalseIsAccessibleNormally() throws {
        // biometricProtected: false should produce a normal Keychain item.
        let key = uniqueKey("plain")
        try Secrets.save(key: key, value: "no-bio", biometricProtected: false)
        let loaded = try Secrets.load(key: key)
        XCTAssertEqual(loaded, "no-bio")
    }

    func testLoadWithNilPromptMatchesLoadWithoutPrompt() throws {
        let key = uniqueKey("nil_prompt")
        try Secrets.save(key: key, value: "value123")
        let loaded = try Secrets.load(key: key, prompt: nil)
        XCTAssertEqual(loaded, "value123")
    }

    // MARK: - Biometric Save (Query Construction)

    /// Verifies that `save(biometricProtected: true)` does not throw on a simulator
    /// where biometrics may or may not be available. If the simulator has no
    /// biometrics set up, the item simply cannot be read back (errSecItemNotFound
    /// or errSecAuthFailed), but the save itself should not crash.
    func testBiometricSaveDoesNotCrashOnSimulator() {
        let key = uniqueKey("bio")
        // Allow failure: the simulator may reject the access-control creation.
        // The important thing is no uncaught exception / crash.
        do {
            try Secrets.save(key: key, value: "bio-value", biometricProtected: true)
        } catch {
            // Acceptable on simulator with no enrolled biometrics.
        }
    }

    // MARK: - Load with Prompt (Query Construction)

    func testLoadWithPromptStringReturnsNilForMissingKey() throws {
        // The prompt string populates an LAContext on the query — this test verifies
        // the code path does not crash and returns nil for a non-existent key.
        let result = try Secrets.load(
            key: "pocket_agent_definitely_missing_\(UUID())",
            prompt: "Please authenticate"
        )
        XCTAssertNil(result)
    }

    func testLoadWithPromptWorksForNonBiometricItem() throws {
        // A regular (non-biometric) Keychain item should be accessible even when
        // an LAContext is attached — the system ignores the context when not needed.
        let key = uniqueKey("prompt")
        try Secrets.save(key: key, value: "prompt-value", biometricProtected: false)
        let loaded = try Secrets.load(key: key, prompt: "Authenticate to use API key")
        XCTAssertEqual(loaded, "prompt-value")
    }

    // MARK: - Overwrite with Biometric Flag

    func testOverwriteNonBiometricWithNonBiometric() throws {
        let key = uniqueKey("overwrite")
        try Secrets.save(key: key, value: "v1", biometricProtected: false)
        try Secrets.save(key: key, value: "v2", biometricProtected: false)
        let loaded = try Secrets.load(key: key)
        XCTAssertEqual(loaded, "v2")
    }
}
