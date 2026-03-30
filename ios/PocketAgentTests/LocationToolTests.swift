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
import GRDB
@testable import PocketAgent

// MARK: - MockLocationProvider

/// Configurable mock for LocationProviding used in tests.
final class MockLocationProvider: LocationProviding, @unchecked Sendable {
    var currentLocationResult: Result<(latitude: Double, longitude: Double, accuracy: Double), Error> =
        .success((latitude: 37.7749, longitude: -122.4194, accuracy: 10.0))

    var reverseGeocodeResult: Result<String, Error> =
        .success("123 Main St, San Francisco, CA 94102")

    var forwardGeocodeResult: Result<(latitude: Double, longitude: Double, address: String), Error> =
        .success((latitude: 37.7749, longitude: -122.4194, address: "123 Main St, San Francisco, CA 94102"))

    var currentLocationCallCount = 0
    var reverseGeocodeCallCount = 0
    var forwardGeocodeCallCount = 0

    func currentLocation() async throws -> (latitude: Double, longitude: Double, accuracy: Double) {
        currentLocationCallCount += 1
        switch currentLocationResult {
        case .success(let loc): return loc
        case .failure(let err): throw err
        }
    }

    func reverseGeocode(latitude: Double, longitude: Double) async throws -> String {
        reverseGeocodeCallCount += 1
        switch reverseGeocodeResult {
        case .success(let addr): return addr
        case .failure(let err): throw err
        }
    }

    func forwardGeocode(address: String) async throws -> (latitude: Double, longitude: Double, address: String) {
        forwardGeocodeCallCount += 1
        switch forwardGeocodeResult {
        case .success(let result): return result
        case .failure(let err): throw err
        }
    }
}

// MARK: - LocationToolTests

final class LocationToolTests: XCTestCase {

    private var dbQueue: DatabaseQueue!
    private var permissionManager: PermissionManager!
    private var mockProvider: MockLocationProvider!

    override func setUp() async throws {
        try await super.setUp()
        dbQueue = try TestHelpers.makeDatabase()
        let permStore = PermissionStore(dbQueue: dbQueue)
        let auditStore = AuditStore(dbQueue: dbQueue)
        permissionManager = PermissionManager(
            permissionStore: permStore,
            auditStore: auditStore,
            systemBridge: SystemPermissionBridge()
        )
        // Always allow location in these tests
        await permissionManager.setPreference(.location, preference: .alwaysAllow)
        mockProvider = MockLocationProvider()
    }

    override func tearDown() async throws {
        permissionManager = nil
        mockProvider = nil
        dbQueue = nil
        try await super.tearDown()
    }

    private func makeTool() -> LocationTool {
        LocationTool(permissionManager: permissionManager, locationProvider: mockProvider)
    }

    // MARK: - Invalid Arguments

    func testInvalidJSONReturnsError() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: "not json")
        XCTAssertTrue(result.hasPrefix("Error:"), "Expected error for invalid JSON, got: \(result)")
    }

    func testMissingActionReturnsError() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"accuracy": "best"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
        XCTAssertTrue(result.contains("action"))
    }

    func testUnknownActionReturnsError() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"action": "teleport"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
        XCTAssertTrue(result.lowercased().contains("unknown"))
    }

    // MARK: - Current Location

    func testCurrentLocationSuccess() async throws {
        let tool = makeTool()
        mockProvider.currentLocationResult = .success((latitude: 48.8566, longitude: 2.3522, accuracy: 20.0))
        let result = try await tool.execute(arguments: #"{"action": "current"}"#)
        XCTAssertTrue(result.contains("48.856600"), "Expected latitude in output, got: \(result)")
        XCTAssertTrue(result.contains("2.352200"), "Expected longitude in output, got: \(result)")
        XCTAssertTrue(result.contains("±20m"))
        XCTAssertEqual(mockProvider.currentLocationCallCount, 1)
    }

    func testCurrentLocationError() async throws {
        let tool = makeTool()
        mockProvider.currentLocationResult = .failure(LocationProviderError.locationServicesDisabled)
        let result = try await tool.execute(arguments: #"{"action": "current"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    func testCurrentLocationCaching() async throws {
        let tool = makeTool()
        mockProvider.currentLocationResult = .success((latitude: 51.5074, longitude: -0.1278, accuracy: 15.0))
        // First call fetches from provider
        let result1 = try await tool.execute(arguments: #"{"action": "current"}"#)
        // Second call should use cache
        let result2 = try await tool.execute(arguments: #"{"action": "current"}"#)
        XCTAssertEqual(mockProvider.currentLocationCallCount, 1, "Provider should be called only once due to caching")
        XCTAssertTrue(result2.contains("cached"), "Second result should indicate cached data")
        XCTAssertTrue(result1.contains("51.507400"))
    }

    // MARK: - Reverse Geocode

    func testReverseGeocodeSuccess() async throws {
        let tool = makeTool()
        mockProvider.reverseGeocodeResult = .success("221B Baker Street, London, UK")
        let result = try await tool.execute(arguments: #"{"action": "reverseGeocode", "latitude": 51.5237, "longitude": -0.1585}"#)
        XCTAssertTrue(result.contains("221B Baker Street"))
        XCTAssertEqual(mockProvider.reverseGeocodeCallCount, 1)
    }

    func testReverseGeocodeMissingLatitude() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"action": "reverseGeocode", "longitude": -0.1585}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
        XCTAssertTrue(result.lowercased().contains("latitude"))
    }

    func testReverseGeocodeMissingLongitude() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"action": "reverseGeocode", "latitude": 51.52}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
        XCTAssertTrue(result.lowercased().contains("longitude"))
    }

    func testReverseGeocodeInvalidLatitude() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"action": "reverseGeocode", "latitude": 99.0, "longitude": 0.0}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
        XCTAssertTrue(result.lowercased().contains("latitude"))
    }

    func testReverseGeocodeInvalidLongitude() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"action": "reverseGeocode", "latitude": 0.0, "longitude": 200.0}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
        XCTAssertTrue(result.lowercased().contains("longitude"))
    }

    func testReverseGeocodeProviderError() async throws {
        let tool = makeTool()
        mockProvider.reverseGeocodeResult = .failure(LocationProviderError.geocodingFailed("timeout"))
        let result = try await tool.execute(arguments: #"{"action": "reverseGeocode", "latitude": 51.5, "longitude": -0.1}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    // MARK: - Forward Geocode

    func testForwardGeocodeSuccess() async throws {
        let tool = makeTool()
        mockProvider.forwardGeocodeResult = .success((latitude: 48.8566, longitude: 2.3522, address: "Eiffel Tower, Paris, France"))
        let result = try await tool.execute(arguments: #"{"action": "forwardGeocode", "address": "Eiffel Tower"}"#)
        XCTAssertTrue(result.contains("48.856600"))
        XCTAssertTrue(result.contains("2.352200"))
        XCTAssertTrue(result.contains("Eiffel Tower"))
        XCTAssertEqual(mockProvider.forwardGeocodeCallCount, 1)
    }

    func testForwardGeocodeMissingAddress() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"action": "forwardGeocode"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
        XCTAssertTrue(result.lowercased().contains("address"))
    }

    func testForwardGeocodeEmptyAddress() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"action": "forwardGeocode", "address": "   "}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    func testForwardGeocodeProviderError() async throws {
        let tool = makeTool()
        mockProvider.forwardGeocodeResult = .failure(LocationProviderError.noResults)
        let result = try await tool.execute(arguments: #"{"action": "forwardGeocode", "address": "nonexistent place xyz"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    // MARK: - Permission Denied

    func testPermissionDeniedReturnsMessage() async throws {
        await permissionManager.setPreference(.location, preference: .alwaysDeny)
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"action": "current"}"#)
        XCTAssertFalse(result.hasPrefix("Error:"), "Denial should return friendly message, not 'Error:'")
        XCTAssertTrue(result.lowercased().contains("denied") || result.lowercased().contains("access"),
                      "Should explain access is denied, got: \(result)")
    }

    // MARK: - Tool Metadata

    func testToolNameAndDescription() {
        let tool = makeTool()
        XCTAssertEqual(tool.name, "location")
        XCTAssertFalse(tool.description.isEmpty)
        XCTAssertFalse(tool.parametersSchema.isEmpty)
    }

    func testParametersSchemaIsValidJSON() throws {
        let tool = makeTool()
        let data = tool.parametersSchema.data(using: .utf8)!
        XCTAssertNoThrow(try JSONSerialization.jsonObject(with: data))
    }
}
