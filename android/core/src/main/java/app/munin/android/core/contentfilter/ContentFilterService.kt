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

package app.munin.android.core.contentfilter

/// Content filtering service combining provider safety and local patterns.
/// Mirrors iOS ContentFilterService.
class ContentFilterService(
    private val localFilter: LocalContentFilter = LocalContentFilter(),
) {
    /// Filter user input before sending to LLM.
    fun filterInput(text: String): FilterResult {
        return localFilter.filter(text)
    }

    /// Filter LLM output before displaying.
    fun filterOutput(text: String): FilterResult {
        return localFilter.filter(text)
    }
}

/// Result of content filtering.
sealed class FilterResult {
    /// Content passed all filters.
    data class Allowed(val content: String) : FilterResult()

    /// Content was blocked by a filter.
    data class Blocked(val reason: String) : FilterResult()

    /// Content was modified (e.g., redacted).
    data class Modified(val original: String, val filtered: String) : FilterResult()
}
