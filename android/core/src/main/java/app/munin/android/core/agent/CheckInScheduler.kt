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

package app.munin.android.core.agent

import android.util.Log
import app.munin.android.core.storage.dao.MemoryDao
import app.munin.android.core.storage.dao.PersonalityProfileDao
import app.munin.android.core.storage.entity.MemoryType
/// Determines whether a personality check-in should happen at the start
/// of a new conversation. Mirrors iOS CheckInScheduler.
///
/// Schedule:
/// - Session 5: first check-in
/// - Every 20 sessions thereafter
/// - After 3+ new unconfirmed personality traits since last check-in
class CheckInScheduler(
    private val profileDao: PersonalityProfileDao,
    private val memoryDao: MemoryDao,
) {
    companion object {
        private const val TAG = "CheckInScheduler"

        /// First check-in fires at this session number.
        private const val FIRST_CHECK_IN_AT = 5

        /// Periodic check-in interval after the first.
        private const val PERIODIC_INTERVAL = 20

        /// Trigger early check-in after this many new traits.
        private const val NEW_TRAIT_THRESHOLD = 3
    }

    /// Returns true when a check-in should be presented at conversation start.
    suspend fun shouldCheckIn(): Boolean {
        val profile = profileDao.get() ?: return false
        val sessionCount = profile.sessionCount

        // First check-in at session 5.
        if (sessionCount == FIRST_CHECK_IN_AT && profile.lastCheckIn == null) {
            return true
        }

        // Periodic check-in every 20 sessions.
        if (sessionCount > FIRST_CHECK_IN_AT && sessionCount % PERIODIC_INTERVAL == 0) {
            return true
        }

        // Early check-in if enough new unconfirmed traits.
        if (hasEnoughNewTraits(profile.lastCheckIn)) {
            return true
        }

        return false
    }

    /// Builds a check-in message based on recent personality observations.
    suspend fun buildCheckInMessage(): String? {
        val profile = profileDao.get() ?: return null

        val allTraits = try {
            memoryDao.getByType(MemoryType.PERSONALITY.value)
        } catch (e: Exception) {
            Log.e(TAG, "Failed to fetch personality traits", e)
            return null
        }

        val recentTraits = allTraits
            .filter { !it.isVault }
            .take(5)

        if (recentTraits.isEmpty()) return null

        val userName = profile.userName ?: "there"
        val lines = mutableListOf(
            "Hey $userName! Quick check-in — I've picked up a few things about how you like to work:\n"
        )

        for (trait in recentTraits) {
            lines.add("• ${trait.content}")
        }

        lines.add("\nAny of that sound right? Feel free to say \"yeah, all good\" or correct anything.")

        return lines.joinToString("\n")
    }

    /// Marks that a check-in just happened.
    suspend fun recordCheckIn() {
        val profile = profileDao.get() ?: return
        profileDao.recordCheckIn(profile.id)
    }

    private suspend fun hasEnoughNewTraits(lastCheckIn: Long?): Boolean {
        return try {
            val allTraits = memoryDao.getByType(MemoryType.PERSONALITY.value)
            val unconfirmedTraits = if (lastCheckIn != null) {
                allTraits.filter { !it.isVault && it.createdAt > lastCheckIn }
            } else {
                allTraits.filter { !it.isVault }
            }
            unconfirmedTraits.size >= NEW_TRAIT_THRESHOLD
        } catch (e: Exception) {
            false
        }
    }
}
