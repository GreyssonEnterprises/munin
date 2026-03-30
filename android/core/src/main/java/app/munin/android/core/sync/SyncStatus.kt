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

import java.time.Instant
import java.time.temporal.ChronoUnit

/**
 * Represents the current state of the cloud sync system.
 */
sealed class SyncStatus {
    /** Sync is idle — no active operations. */
    data object Idle : SyncStatus()

    /** Sync is actively in progress. */
    data class Syncing(val progress: Double) : SyncStatus()

    /** Sync completed successfully at the given instant. */
    data class LastSynced(val at: Instant) : SyncStatus()

    /** Sync encountered an error. */
    data class Error(val message: String) : SyncStatus()

    /** Sync is disabled by the user. */
    data object Disabled : SyncStatus()

    /** A human-readable description of the current sync status. */
    val displayText: String
        get() = when (this) {
            is Idle -> "Ready"
            is Syncing -> "Syncing… ${(progress * 100).toInt()}%"
            is LastSynced -> {
                val minutesAgo = ChronoUnit.MINUTES.between(at, Instant.now())
                when {
                    minutesAgo < 1 -> "Synced just now"
                    minutesAgo < 60 -> "Synced ${minutesAgo}m ago"
                    else -> "Synced ${minutesAgo / 60}h ago"
                }
            }
            is Error -> "Error: $message"
            is Disabled -> "Disabled"
        }
}
