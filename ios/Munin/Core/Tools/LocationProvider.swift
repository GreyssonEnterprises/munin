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

import Foundation

// MARK: - LocationProviding Protocol

/// Abstraction over CLLocationManager for testability.
///
/// The real implementation bridges the delegate-based CLLocationManager API
/// to async/await via a CheckedContinuation. For simulator builds and tests,
/// the `StubLocationProvider` returns sample data.
protocol LocationProviding: Sendable {
    /// Returns the device's current GPS coordinates and accuracy in metres.
    func currentLocation() async throws -> (latitude: Double, longitude: Double, accuracy: Double)

    /// Converts GPS coordinates to a human-readable address string.
    func reverseGeocode(latitude: Double, longitude: Double) async throws -> String

    /// Converts a text address to GPS coordinates and a normalised address string.
    func forwardGeocode(address: String) async throws -> (latitude: Double, longitude: Double, address: String)
}

// MARK: - LocationProviderError

enum LocationProviderError: Error, LocalizedError {
    case locationServicesDisabled
    case geocodingFailed(String)
    case noResults

    var errorDescription: String? {
        switch self {
        case .locationServicesDisabled: return "Location services are disabled on this device."
        case .geocodingFailed(let msg): return "Geocoding failed: \(msg)"
        case .noResults: return "No results found."
        }
    }
}

// MARK: - StubLocationProvider

/// Stub location provider returning sample data for simulator testing.
///
/// Replace with a real CLLocationManager-backed implementation for production
/// hardware access. The real implementation would use `CheckedContinuation` to
/// bridge the delegate-based CLLocationManager callbacks to async/await.
final class StubLocationProvider: LocationProviding, @unchecked Sendable {

    func currentLocation() async throws -> (latitude: Double, longitude: Double, accuracy: Double) {
        // Sample data: Cupertino, CA (Apple Park area)
        (latitude: 37.334900, longitude: -122.009020, accuracy: 65.0)
    }

    func reverseGeocode(latitude: Double, longitude: Double) async throws -> String {
        "One Apple Park Way, Cupertino, CA 95014, United States"
    }

    func forwardGeocode(address: String) async throws -> (latitude: Double, longitude: Double, address: String) {
        (latitude: 37.334900, longitude: -122.009020, address: "1 Apple Park Way, Cupertino, CA 95014, United States")
    }
}
