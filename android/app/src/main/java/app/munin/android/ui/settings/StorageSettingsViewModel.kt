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

package app.munin.android.ui.settings

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import app.munin.android.core.storage.knowledge.KnowledgeStorageError
import app.munin.android.core.storage.knowledge.KnowledgeStorageManager
import app.munin.android.core.storage.knowledge.KnowledgeStorageProvider
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import javax.inject.Inject

/**
 * ViewModel for the storage settings screen.
 *
 * Exposes the list of registered providers, the active provider,
 * migration progress, and error state.
 */
@HiltViewModel
class StorageSettingsViewModel @Inject constructor(
    private val storageManager: KnowledgeStorageManager,
) : ViewModel() {

    /** Provider name → provider instance. */
    private val _providers = MutableStateFlow<Map<String, KnowledgeStorageProvider>>(emptyMap())
    val providers: StateFlow<Map<String, KnowledgeStorageProvider>> = _providers.asStateFlow()

    private val _activeProviderName = MutableStateFlow("")
    val activeProviderName: StateFlow<String> = _activeProviderName.asStateFlow()

    private val _isMigrating = MutableStateFlow(false)
    val isMigrating: StateFlow<Boolean> = _isMigrating.asStateFlow()

    private val _error = MutableStateFlow<String?>(null)
    val error: StateFlow<String?> = _error.asStateFlow()

    init {
        refreshState()
    }

    private fun refreshState() {
        _providers.value = storageManager.providers
        _activeProviderName.value = storageManager.activeProviderName
    }

    /** Attempt to switch the active storage provider, migrating data. */
    fun selectProvider(name: String) {
        if (name == _activeProviderName.value || _isMigrating.value) return

        viewModelScope.launch {
            _isMigrating.value = true
            _error.value = null
            try {
                storageManager.migrateTo(name)
                refreshState()
            } catch (e: KnowledgeStorageError) {
                _error.value = e.message
            } finally {
                _isMigrating.value = false
            }
        }
    }

    fun dismissError() {
        _error.value = null
    }
}
