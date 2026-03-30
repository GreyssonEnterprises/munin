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

package app.munin.android.core.sync

/**
 * The relationship between two vector clocks.
 */
enum class VectorClockRelation {
    /** The first clock strictly dominates the second. */
    DOMINATES,
    /** The second clock strictly dominates the first. */
    DOMINATED,
    /** Neither clock dominates — the changes are concurrent. */
    CONCURRENT,
    /** The clocks are identical. */
    EQUAL
}

/**
 * Utilities for comparing and merging vector clocks used in sync conflict resolution.
 *
 * A vector clock is a `Map<String, Long>` mapping device IDs to logical timestamps.
 * Each device increments its own entry on every write.
 */
object SyncVectorClock {

    /**
     * Compares two vector clocks and returns their causal relationship.
     *
     * @param a The first vector clock.
     * @param b The second vector clock.
     * @return The [VectorClockRelation] between a and b.
     */
    fun compare(a: Map<String, Long>, b: Map<String, Long>): VectorClockRelation {
        val allKeys = a.keys + b.keys
        var aGreater = false
        var bGreater = false

        for (key in allKeys) {
            val aVal = a[key] ?: 0L
            val bVal = b[key] ?: 0L
            if (aVal > bVal) aGreater = true
            if (bVal > aVal) bGreater = true
        }

        return when {
            aGreater && !bGreater -> VectorClockRelation.DOMINATES
            !aGreater && bGreater -> VectorClockRelation.DOMINATED
            aGreater && bGreater -> VectorClockRelation.CONCURRENT
            else -> VectorClockRelation.EQUAL
        }
    }

    /**
     * Merges two vector clocks by taking the maximum value for each device ID.
     *
     * @param a The first vector clock.
     * @param b The second vector clock.
     * @return A merged clock with the maximum timestamp per device.
     */
    fun merge(a: Map<String, Long>, b: Map<String, Long>): Map<String, Long> {
        val result = a.toMutableMap()
        for ((key, value) in b) {
            result[key] = maxOf(result[key] ?: 0L, value)
        }
        return result
    }

    /**
     * Increments the local device's entry in the vector clock.
     *
     * @param clock The current vector clock.
     * @param deviceId The local device's unique identifier.
     * @return A new clock with the device's entry incremented by 1.
     */
    fun increment(clock: Map<String, Long>, deviceId: String): Map<String, Long> {
        val result = clock.toMutableMap()
        result[deviceId] = (result[deviceId] ?: 0L) + 1L
        return result
    }
}
