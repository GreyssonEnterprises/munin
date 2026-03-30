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
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import javax.inject.Inject

/// ViewModel for the scheduled task edit screen.
@HiltViewModel
class ScheduledTaskEditViewModel @Inject constructor(
    private val scheduledTaskDao: ScheduledTaskDao,
) : ViewModel() {

    private val _task = MutableStateFlow<ScheduledTaskEntity?>(null)
    val task: StateFlow<ScheduledTaskEntity?> = _task.asStateFlow()

    fun loadTask(id: String) {
        viewModelScope.launch {
            _task.value = scheduledTaskDao.getById(id)
        }
    }

    fun saveTask(title: String, prompt: String, enabled: Boolean) {
        val current = _task.value ?: return
        viewModelScope.launch {
            scheduledTaskDao.update(
                current.copy(
                    title = title,
                    prompt = prompt,
                    enabled = enabled,
                )
            )
        }
    }

    fun deleteTask() {
        val id = _task.value?.id ?: return
        viewModelScope.launch {
            scheduledTaskDao.deleteById(id)
        }
    }
}
