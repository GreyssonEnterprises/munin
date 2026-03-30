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

// MARK: - LocationCache

/// Actor-isolated cache for the most recent location fix.
private actor LocationCache {
    private var lastLocation: (latitude: Double, longitude: Double, accuracy: Double)?
    private var lastFetchedAt: Date?

    /// The cache TTL in seconds.
    private let ttl: TimeInterval = 60

    /// Returns the cached location if it was fetched within the TTL window.
    func get() -> (latitude: Double, longitude: Double, accuracy: Double)? {
        guard let time = lastFetchedAt,
              let loc = lastLocation,
              Date().timeIntervalSince(time) < ttl else { return nil }
        return loc
    }

    /// Stores a fresh location reading.
    func set(_ location: (latitude: Double, longitude: Double, accuracy: Double)) {
        lastLocation = location
        lastFetchedAt = Date()
    }
}

// MARK: - LocationTool

/// Agent tool providing GPS, reverse-geocoding, and forward-geocoding.
///
/// All device access is gated through `PermissionManager`. Errors are
/// returned as descriptive strings — this tool never throws.
struct LocationTool: AgentTool {
    let name = "location"
    let description = "Access device location. Actions: current (GPS fix), reverseGeocode (lat/lon → address), forwardGeocode (address → lat/lon)."
    let parametersSchema = """
    {
      "type": "object",
      "properties": {
        "action": {
          "type": "string",
          "enum": ["current", "reverseGeocode", "forwardGeocode"],
          "description": "The location action to perform"
        },
        "accuracy": {
          "type": "string",
          "enum": ["best", "nearestTenMeters", "hundredMeters", "kilometer", "threeKilometers"],
          "description": "Desired accuracy for current location (optional, default: best)"
        },
        "latitude": {
          "type": "number",
          "description": "Latitude for reverseGeocode action"
        },
        "longitude": {
          "type": "number",
          "description": "Longitude for reverseGeocode action"
        },
        "address": {
          "type": "string",
          "description": "Address string for forwardGeocode action"
        }
      },
      "required": ["action"]
    }
    """

    private let permissionManager: PermissionManager
    private let locationProvider: any LocationProviding
    private let cache: LocationCache

    init(
        permissionManager: PermissionManager,
        locationProvider: any LocationProviding = StubLocationProvider()
    ) {
        self.permissionManager = permissionManager
        self.locationProvider = locationProvider
        self.cache = LocationCache()
    }

    // MARK: - Execute

    func execute(arguments: String) async throws -> String {
        guard let data = arguments.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return "Error: Invalid JSON arguments."
        }

        guard let action = json["action"] as? String else {
            return "Error: Missing required 'action' parameter. Use 'current', 'reverseGeocode', or 'forwardGeocode'."
        }

        let status = await permissionManager.requestAccess(.location, toolName: name, conversationId: nil)
        guard status == .allowed else {
            return "Location access denied. Please enable in Settings > Privacy & Security > Location Services."
        }

        Log.tools.info("LocationTool: executing action '\(action, privacy: .public)'")

        switch action {
        case "current":
            return await handleCurrent(json)
        case "reverseGeocode":
            return await handleReverseGeocode(json)
        case "forwardGeocode":
            return await handleForwardGeocode(json)
        default:
            return "Error: Unknown action '\(action)'. Use 'current', 'reverseGeocode', or 'forwardGeocode'."
        }
    }

    // MARK: - Actions

    private func handleCurrent(_ json: [String: Any]) async -> String {
        // Return cached location if fresh
        if let cached = await cache.get() {
            return formatLocation(cached.latitude, cached.longitude, cached.accuracy, fromCache: true)
        }

        do {
            let loc = try await locationProvider.currentLocation()
            await cache.set(loc)
            return formatLocation(loc.latitude, loc.longitude, loc.accuracy, fromCache: false)
        } catch {
            Log.tools.error("LocationTool: currentLocation failed: \(error.localizedDescription, privacy: .public)")
            return "Error: Could not determine location — \(error.localizedDescription)"
        }
    }

    private func handleReverseGeocode(_ json: [String: Any]) async -> String {
        guard let latitude = json["latitude"] as? Double,
              let longitude = json["longitude"] as? Double else {
            return "Error: 'reverseGeocode' requires 'latitude' and 'longitude' (numbers)."
        }

        guard (-90...90).contains(latitude) else {
            return "Error: 'latitude' must be between -90 and 90. Got \(latitude)."
        }
        guard (-180...180).contains(longitude) else {
            return "Error: 'longitude' must be between -180 and 180. Got \(longitude)."
        }

        do {
            let address = try await locationProvider.reverseGeocode(latitude: latitude, longitude: longitude)
            return "📍 Address for (\(formatCoord(latitude)), \(formatCoord(longitude))):\n\(address)"
        } catch {
            Log.tools.error("LocationTool: reverseGeocode failed: \(error.localizedDescription, privacy: .public)")
            return "Error: Reverse geocoding failed — \(error.localizedDescription)"
        }
    }

    private func handleForwardGeocode(_ json: [String: Any]) async -> String {
        guard let address = json["address"] as? String, !address.trimmingCharacters(in: .whitespaces).isEmpty else {
            return "Error: 'forwardGeocode' requires a non-empty 'address' string."
        }

        do {
            let result = try await locationProvider.forwardGeocode(address: address)
            return "📍 Geocoded '\(address)':\n🌐 Latitude: \(formatCoord(result.latitude))\n🌐 Longitude: \(formatCoord(result.longitude))\n📮 Address: \(result.address)"
        } catch {
            Log.tools.error("LocationTool: forwardGeocode failed: \(error.localizedDescription, privacy: .public)")
            return "Error: Forward geocoding failed — \(error.localizedDescription)"
        }
    }

    // MARK: - Formatting

    private func formatLocation(_ lat: Double, _ lon: Double, _ accuracy: Double, fromCache: Bool) -> String {
        let cacheNote = fromCache ? " (cached)" : ""
        return "📍 Current Location\(cacheNote):\n🌐 Latitude: \(formatCoord(lat))\n🌐 Longitude: \(formatCoord(lon))\n🎯 Accuracy: ±\(Int(accuracy))m"
    }

    private func formatCoord(_ value: Double) -> String {
        String(format: "%.6f", value)
    }
}
