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

import android.content.Context
import android.util.Log
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import app.munin.android.core.storage.MuninDatabase
import app.munin.android.core.storage.dao.ScheduledTaskDao
import app.munin.android.core.storage.entity.ScheduledTaskEntity
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.util.concurrent.TimeUnit

/// Manages scheduled task execution using AndroidX WorkManager.
/// Mirrors iOS ScheduleManager (BGTaskScheduler) — polls for due tasks and triggers execution.
class ScheduleManager(
    private val scheduledTaskDao: ScheduledTaskDao,
    private val context: Context,
) {
    companion object {
        private const val TAG = "ScheduleManager"
        private const val WORK_NAME = "munin_schedule_check"
        private const val POLL_INTERVAL_MINUTES = 15L // WorkManager minimum is 15 min
    }

    /// Callback invoked when a task is due. Wired by DI.
    var onExecuteTask: (suspend (ScheduledTaskEntity) -> Unit)? = null

    /// Starts periodic WorkManager job. Safe to call multiple times.
    fun start() {
        val workRequest = PeriodicWorkRequestBuilder<ScheduleCheckWorker>(
            POLL_INTERVAL_MINUTES, TimeUnit.MINUTES
        ).build()

        WorkManager.getInstance(context).enqueueUniquePeriodicWork(
            WORK_NAME,
            ExistingPeriodicWorkPolicy.KEEP,
            workRequest,
        )

        Log.i(TAG, "started periodic schedule check (${POLL_INTERVAL_MINUTES}min)")
    }

    /// Stops the periodic check.
    fun stop() {
        WorkManager.getInstance(context).cancelUniqueWork(WORK_NAME)
        Log.i(TAG, "stopped")
    }

    /// Checks for due tasks, executes them, and advances their schedule.
    /// Called by the WorkManager worker and can also be called manually.
    suspend fun checkDueTasks() {
        val now = System.currentTimeMillis()
        val dueTasks = scheduledTaskDao.getDueTasks(now)

        if (dueTasks.isEmpty()) return
        Log.i(TAG, "${dueTasks.size} task(s) due")

        for (task in dueTasks) {
            Log.i(TAG, "executing '${task.title}'")
            onExecuteTask?.invoke(task)

            val nextRun = computeNextRun(task)
            val enabled = nextRun != null

            scheduledTaskDao.update(
                task.copy(
                    lastRun = now,
                    nextRun = nextRun,
                    enabled = enabled,
                )
            )
        }
    }

    /// Computes the next run timestamp based on the schedule JSON.
    private fun computeNextRun(task: ScheduledTaskEntity): Long? {
        return try {
            val schedule = Json.decodeFromString<ScheduleSpec>(task.scheduleJson)
            when (schedule.type) {
                "once" -> null // One-shot: disable after execution
                "daily" -> System.currentTimeMillis() + 24 * 60 * 60 * 1000L
                "weekly" -> System.currentTimeMillis() + 7 * 24 * 60 * 60 * 1000L
                "hourly" -> System.currentTimeMillis() + 60 * 60 * 1000L
                "interval" -> {
                    val intervalMs = (schedule.intervalSeconds ?: 3600) * 1000L
                    System.currentTimeMillis() + intervalMs
                }
                else -> null
            }
        } catch (e: Exception) {
            Log.e(TAG, "failed to parse schedule for '${task.title}': ${e.message}")
            null
        }
    }

    @Serializable
    private data class ScheduleSpec(
        val type: String,
        val intervalSeconds: Long? = null,
    )
}

/// WorkManager Worker that triggers ScheduleManager.checkDueTasks().
/// Note: In a full Hilt-WorkManager setup, this would use @HiltWorker.
/// For now, it accesses the database directly.
class ScheduleCheckWorker(
    appContext: Context,
    params: WorkerParameters,
) : CoroutineWorker(appContext, params) {

    override suspend fun doWork(): Result {
        return try {
            val db = MuninDatabase.create(applicationContext)
            val scheduleManager = ScheduleManager(db.scheduledTaskDao(), applicationContext)
            scheduleManager.checkDueTasks()
            Log.i("ScheduleCheckWorker", "periodic check completed")
            Result.success()
        } catch (e: Exception) {
            Log.e("ScheduleCheckWorker", "check failed: ${e.message}")
            Result.retry()
        }
    }
}
