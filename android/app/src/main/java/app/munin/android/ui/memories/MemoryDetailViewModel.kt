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

package app.munin.android.ui.memories

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import app.munin.android.core.storage.dao.MemoryDao
import app.munin.android.core.storage.entity.MemoryEntity
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import javax.inject.Inject

/// ViewModel for the memory detail screen.
@HiltViewModel
class MemoryDetailViewModel @Inject constructor(
    private val memoryDao: MemoryDao,
) : ViewModel() {

    private val _memory = MutableStateFlow<MemoryEntity?>(null)
    val memory: StateFlow<MemoryEntity?> = _memory.asStateFlow()

    fun loadMemory(id: String) {
        viewModelScope.launch {
            _memory.value = memoryDao.getById(id)
        }
    }

    fun toggleVault() {
        val current = _memory.value ?: return
        val updated = current.copy(isVault = !current.isVault)
        _memory.value = updated
        viewModelScope.launch {
            memoryDao.update(updated)
        }
    }

    fun deleteMemory() {
        val id = _memory.value?.id ?: return
        viewModelScope.launch {
            memoryDao.deleteById(id)
        }
    }
}
