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

import android.content.SharedPreferences

/**
 * Tracks local changes that need to be synced to the cloud.
 *
 * Uses SharedPreferences to store the last-synced version per entity type.
 * Local writes increment the sync version; pending changes are those
 * with a version higher than the last-synced version.
 */
class SyncChangeTracker(private val prefs: SharedPreferences) {

    companion object {
        private const val KEY_PREFIX = "cloud_sync_last_version_"
    }

    /**
     * Returns the last-synced version for the given entity type.
     *
     * @param entityType The sync entity type.
     * @return The last-synced version, or 0 if never synced.
     */
    fun lastSyncedVersion(entityType: SyncEntityType): Long {
        return prefs.getLong(KEY_PREFIX + entityType.name, 0L)
    }

    /**
     * Updates the last-synced version for the given entity type.
     *
     * @param version The new last-synced version.
     * @param entityType The sync entity type.
     */
    fun setLastSyncedVersion(version: Long, entityType: SyncEntityType) {
        prefs.edit().putLong(KEY_PREFIX + entityType.name, version).apply()
    }

    /**
     * Resets all last-synced versions to 0, forcing a full re-sync.
     */
    fun resetAll() {
        val editor = prefs.edit()
        for (entityType in SyncEntityType.entries) {
            editor.remove(KEY_PREFIX + entityType.name)
        }
        editor.apply()
    }
}
