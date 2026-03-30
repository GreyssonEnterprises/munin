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

import app.munin.android.core.permissions.AuditStore
import app.munin.android.core.permissions.DeviceCapability
import app.munin.android.core.permissions.PermissionDeniedException
import app.munin.android.core.permissions.PermissionManager
import app.munin.android.core.tools.AgentTool
import kotlinx.coroutines.CancellationException
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/// Tool for retrieving the device's current location.
/// Requires DeviceCapability.LOCATION permission.
class LocationTool(
    private val permissionManager: PermissionManager,
    private val auditStore: AuditStore,
    private val locationProvider: LocationProvider,
) : AgentTool {
    override val name = "location"
    override val description = "Get the device's current GPS location including coordinates and address."
    override val parametersSchema = """
        {
            "type": "object",
            "properties": {
                "accuracy": {
                    "type": "string",
                    "enum": ["high", "balanced", "low"],
                    "description": "Location accuracy level. 'high' uses GPS, 'balanced' uses WiFi/cell, 'low' is approximate."
                }
            }
        }
    """.trimIndent()

    private val json = Json { ignoreUnknownKeys = true }

    override suspend fun execute(arguments: String): String {
        return try {
            // Check permission
            permissionManager.requireAuthorization(DeviceCapability.LOCATION, name)

            val args = json.parseToJsonElement(arguments).jsonObject
            val accuracy = args["accuracy"]?.jsonPrimitive?.content ?: "balanced"

            val validAccuracies = setOf("high", "balanced", "low")
            val safeAccuracy = if (accuracy in validAccuracies) accuracy else "balanced"

            val result = locationProvider.getCurrentLocation(safeAccuracy)
                ?: run {
                    auditStore.logToolExecution(name, success = false, detail = "Location unavailable", capability = DeviceCapability.LOCATION)
                    return "Error: Unable to determine current location. Ensure location services are enabled."
                }

            auditStore.logToolExecution(name, success = true, detail = "lat=${result.latitude}, lon=${result.longitude}", capability = DeviceCapability.LOCATION)

            buildString {
                append("Location:\n")
                append("  Latitude: ${result.latitude}\n")
                append("  Longitude: ${result.longitude}\n")
                append("  Accuracy: ${result.accuracy}m")
                if (result.address != null) {
                    append("\n  Address: ${result.address}")
                }
            }
        } catch (e: PermissionDeniedException) {
            "Error: Location permission not granted. Please enable location access in settings."
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            auditStore.logToolExecution(name, success = false, detail = e.message, capability = DeviceCapability.LOCATION)
            "Error: Failed to get location - ${e.message}"
        }
    }
}
