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

// MARK: - VectorClockRelation

/// The relationship between two vector clocks.
enum VectorClockRelation: Sendable {
    /// The first clock strictly dominates the second (all entries >=, at least one >).
    case dominates
    /// The second clock strictly dominates the first.
    case dominated
    /// Neither clock dominates — the changes are concurrent.
    case concurrent
    /// The clocks are identical.
    case equal
}

// MARK: - SyncVectorClock

/// Utilities for comparing and merging vector clocks used in sync conflict resolution.
///
/// A vector clock is a `[String: Int64]` mapping device IDs to logical timestamps.
/// Each device increments its own entry on every write.
enum SyncVectorClock {

    /// Compares two vector clocks and returns their causal relationship.
    ///
    /// - Parameters:
    ///   - a: The first vector clock.
    ///   - b: The second vector clock.
    /// - Returns: The ``VectorClockRelation`` between `a` and `b`.
    static func compare(_ a: [String: Int64], _ b: [String: Int64]) -> VectorClockRelation {
        let allKeys = Set(a.keys).union(b.keys)
        var aGreater = false
        var bGreater = false

        for key in allKeys {
            let aVal = a[key] ?? 0
            let bVal = b[key] ?? 0
            if aVal > bVal { aGreater = true }
            if bVal > aVal { bGreater = true }
        }

        switch (aGreater, bGreater) {
        case (true, false):  return .dominates
        case (false, true):  return .dominated
        case (true, true):   return .concurrent
        case (false, false): return .equal
        }
    }

    /// Merges two vector clocks by taking the maximum value for each device ID.
    ///
    /// - Parameters:
    ///   - a: The first vector clock.
    ///   - b: The second vector clock.
    /// - Returns: A merged clock with the maximum timestamp per device.
    static func merge(_ a: [String: Int64], _ b: [String: Int64]) -> [String: Int64] {
        var result = a
        for (key, value) in b {
            result[key] = max(result[key] ?? 0, value)
        }
        return result
    }

    /// Increments the local device's entry in the vector clock.
    ///
    /// - Parameters:
    ///   - clock: The current vector clock.
    ///   - deviceId: The local device's unique identifier.
    /// - Returns: A new clock with the device's entry incremented by 1.
    static func increment(_ clock: [String: Int64], for deviceId: String) -> [String: Int64] {
        var result = clock
        result[deviceId] = (result[deviceId] ?? 0) + 1
        return result
    }
}
