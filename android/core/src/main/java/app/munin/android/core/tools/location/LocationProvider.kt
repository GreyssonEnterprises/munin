/*
 * Copyright 2026 Munin Contributors
 * SPDX-License-Identifier: Apache-2.0
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

package app.munin.android.core.tools.location

/// Abstraction over Android's FusedLocationProviderClient for testability.
interface LocationProvider {
    /// Get the current location. Returns null if unavailable.
    /// @param accuracy One of "high", "balanced", "low"
    /// @param timeoutMs Maximum time to wait for a location fix
    suspend fun getCurrentLocation(accuracy: String = "balanced", timeoutMs: Long = 10_000): LocationResult?
}

/// Result from a location request.
data class LocationResult(
    val latitude: Double,
    val longitude: Double,
    val accuracy: Float,
    val address: String? = null,
)
