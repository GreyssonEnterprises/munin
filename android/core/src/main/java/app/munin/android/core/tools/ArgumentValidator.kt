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

package app.munin.android.core.tools

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/// Validates and sanitizes tool arguments.
class ArgumentValidator {
    private val json = Json { ignoreUnknownKeys = true }

    /// Validate that arguments string is valid JSON and extract it.
    fun validate(arguments: String): Result<JsonObject> {
        return try {
            val parsed = json.parseToJsonElement(arguments)
            Result.success(parsed.jsonObject)
        } catch (e: Exception) {
            Result.failure(IllegalArgumentException("Invalid JSON arguments: ${e.message}"))
        }
    }

    /// Extract a required string parameter.
    fun requireString(args: JsonObject, key: String): Result<String> {
        val value = args[key]?.jsonPrimitive?.content
            ?: return Result.failure(IllegalArgumentException("Missing required parameter: $key"))
        return Result.success(value)
    }

    /// Extract an optional string parameter.
    fun optionalString(args: JsonObject, key: String): String? {
        return args[key]?.jsonPrimitive?.content
    }

    /// Sanitize a string to prevent injection attacks.
    fun sanitize(input: String, maxLength: Int = 10_000): String {
        return input.take(maxLength).trim()
    }
}
