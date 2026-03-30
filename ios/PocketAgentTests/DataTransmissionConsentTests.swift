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

// MARK: - DataTransmissionConsentStoreTests

final class DataTransmissionConsentStoreTests: XCTestCase {

    private let testKey = "testTool_\(UUID().uuidString)"

    override func setUp() {
        super.setUp()
        // Ensure clean state — revoke all then check individually.
        DataTransmissionConsentStore.revokeAll()
    }

    override func tearDown() {
        DataTransmissionConsentStore.revokeAll()
        super.tearDown()
    }

    func testDefaultStateIsNotConsented() {
        XCTAssertFalse(DataTransmissionConsentStore.hasConsented(for: testKey))
    }

    func testSetConsentedReturnsTrueAfterwards() {
        DataTransmissionConsentStore.setConsented(for: testKey)
        XCTAssertTrue(DataTransmissionConsentStore.hasConsented(for: testKey))
    }

    func testDifferentToolsTrackedIndependently() {
        let toolA = "location_\(UUID().uuidString)"
        let toolB = "contacts_\(UUID().uuidString)"

        DataTransmissionConsentStore.setConsented(for: toolA)
        XCTAssertTrue(DataTransmissionConsentStore.hasConsented(for: toolA))
        XCTAssertFalse(DataTransmissionConsentStore.hasConsented(for: toolB))
    }

    func testRevokeAllClearsAllConsents() {
        DataTransmissionConsentStore.setConsented(for: "location")
        DataTransmissionConsentStore.setConsented(for: "contacts")
        DataTransmissionConsentStore.setConsented(for: "reminders")

        DataTransmissionConsentStore.revokeAll()

        XCTAssertFalse(DataTransmissionConsentStore.hasConsented(for: "location"))
        XCTAssertFalse(DataTransmissionConsentStore.hasConsented(for: "contacts"))
        XCTAssertFalse(DataTransmissionConsentStore.hasConsented(for: "reminders"))
    }

    func testRevokeAllIsIdempotent() {
        DataTransmissionConsentStore.revokeAll()
        DataTransmissionConsentStore.revokeAll()
        XCTAssertFalse(DataTransmissionConsentStore.hasConsented(for: "location"))
    }
}

// MARK: - ToolRegistryDataConsentTests

final class ToolRegistryDataConsentTests: XCTestCase {

    // MARK: - dataConsentToolNames

    func testDataConsentToolNamesContainsExpectedTools() {
        let names = ToolRegistry.dataConsentToolNames
        XCTAssertTrue(names.contains("location"))
        XCTAssertTrue(names.contains("contacts"))
        XCTAssertTrue(names.contains("reminders"))
        XCTAssertTrue(names.contains("calendar"))
        XCTAssertTrue(names.contains("camera_tool"))
    }

    func testCalculatorIsNotADataConsentTool() {
        XCTAssertFalse(ToolRegistry.dataConsentToolNames.contains("calculator"))
    }

    func testWebSearchIsNotADataConsentTool() {
        XCTAssertFalse(ToolRegistry.dataConsentToolNames.contains("web_search"))
    }

    // MARK: - consentChecker integration

    func testToolExecutesWhenConsentCheckerGrantsConsent() async throws {
        let registry = ToolRegistry()
        await registry.register(CalculatorTool())
        // No consentChecker needed for calculator.
        let result = try await registry.execute(name: "calculator", arguments: "{\"expression\":\"1+1\"}")
        XCTAssertTrue(result.contains("2"))
    }

    func testDataConsentToolBlockedWhenConsentDenied() async throws {
        let registry = ToolRegistry()
        // Register a stub tool whose name is in the data-consent set.
        await registry.register(ConsentTestTool())
        // Wire a consent checker that always denies.
        await registry.setConsentChecker { _ in false }

        let result = try await registry.execute(name: "location", arguments: "{}")
        XCTAssertTrue(result.contains("consent"), "Expected consent error, got: \(result)")
    }

    func testDataConsentToolExecutesWhenConsentGranted() async throws {
        let registry = ToolRegistry()
        await registry.register(ConsentTestTool())
        // Wire a consent checker that always grants.
        await registry.setConsentChecker { _ in true }

        let result = try await registry.execute(name: "location", arguments: "{}")
        XCTAssertEqual(result, "consent-test-ok")
    }

    func testNilConsentCheckerAllowsExecutionWithoutCheck() async throws {
        // Default registry has nil consentChecker — existing behaviour preserved.
        let registry = ToolRegistry()
        await registry.register(ConsentTestTool())
        // No consentChecker set — should execute freely.
        let result = try await registry.execute(name: "location", arguments: "{}")
        XCTAssertEqual(result, "consent-test-ok")
    }
}

// MARK: - Helpers

/// Minimal AgentTool stub whose name is "location" (a data-consent tool).
private struct ConsentTestTool: AgentTool {
    let name = "location"
    let description = "Test stub for consent checks."
    let parametersSchema = "{}"

    func execute(arguments: String) async throws -> String {
        "consent-test-ok"
    }
}

// MARK: - ToolRegistry extension for test access

private extension ToolRegistry {
    /// Test helper to set the consentChecker from non-isolated context.
    func setConsentChecker(_ checker: @escaping @Sendable (String) async -> Bool) {
        self.consentChecker = checker
    }
}
