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
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import javax.inject.Inject

/// ViewModel for the memory list screen.
@HiltViewModel
class MemoryListViewModel @Inject constructor(
    private val memoryDao: MemoryDao,
) : ViewModel() {

    private val allMemories = memoryDao.observeAll()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    private val _selectedType = MutableStateFlow<String?>(null)
    val selectedType: StateFlow<String?> = _selectedType.asStateFlow()

    private val _searchQuery = MutableStateFlow("")

    val filteredMemories: StateFlow<List<MemoryEntity>> =
        combine(allMemories, _selectedType, _searchQuery) { memories, type, query ->
            var result = memories

            if (type == "vault") {
                result = result.filter { it.isVault }
            } else if (type != null) {
                result = result.filter { it.type == type }
            }

            if (query.isNotBlank()) {
                result = result.filter { it.content.contains(query, ignoreCase = true) }
            }

            result
        }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    fun filterByType(type: String?) {
        _selectedType.value = type
    }

    fun search(query: String) {
        _searchQuery.value = query
    }
}
