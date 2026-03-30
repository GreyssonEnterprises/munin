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

package app.munin.android.ui.scheduledtasks

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import app.munin.android.core.storage.dao.ScheduledTaskDao
import app.munin.android.core.storage.entity.ScheduledTaskEntity
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import java.util.UUID
import javax.inject.Inject

/// ViewModel for the scheduled tasks list.
@HiltViewModel
class ScheduledTasksViewModel @Inject constructor(
    private val scheduledTaskDao: ScheduledTaskDao,
) : ViewModel() {

    val tasks: StateFlow<List<ScheduledTaskEntity>> =
        scheduledTaskDao.observeAll()
            .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    fun createTask(): String {
        val id = UUID.randomUUID().toString()
        viewModelScope.launch {
            scheduledTaskDao.insert(
                ScheduledTaskEntity(
                    id = id,
                    title = "New Task",
                    prompt = "",
                    scheduleJson = "{}",
                    enabled = false,
                    createdAt = System.currentTimeMillis(),
                )
            )
        }
        return id
    }

    fun toggleEnabled(task: ScheduledTaskEntity) {
        viewModelScope.launch {
            scheduledTaskDao.update(task.copy(enabled = !task.enabled))
        }
    }

    fun deleteTask(id: String) {
        viewModelScope.launch {
            scheduledTaskDao.deleteById(id)
        }
    }
}
