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

import android.content.Context
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import app.munin.android.core.llm.ApiKeyStore
import app.munin.android.core.llm.ProviderType
import app.munin.android.core.storage.dao.ProviderDao
import app.munin.android.core.storage.entity.ProviderEntity
import dagger.hilt.android.lifecycle.HiltViewModel
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import java.util.UUID
import javax.inject.Inject

/// ViewModel for the provider add/edit form. Manages provider type selection,
/// API key entry, model selection, connection testing, and persistence.
@HiltViewModel
class ProviderSetupViewModel @Inject constructor(
    private val providerDao: ProviderDao,
    @ApplicationContext private val context: Context,
) : ViewModel() {

    private val apiKeyStore = ApiKeyStore(context)

    private val _selectedType = MutableStateFlow(ProviderType.OPENAI)
    val selectedType: StateFlow<ProviderType> = _selectedType.asStateFlow()

    private val _apiKey = MutableStateFlow("")
    val apiKey: StateFlow<String> = _apiKey.asStateFlow()

    private val _selectedModel = MutableStateFlow(ProviderType.OPENAI.defaultModel)
    val selectedModel: StateFlow<String> = _selectedModel.asStateFlow()

    private val _isTesting = MutableStateFlow(false)
    val isTesting: StateFlow<Boolean> = _isTesting.asStateFlow()

    private val _testResult = MutableStateFlow<Boolean?>(null)
    val testResult: StateFlow<Boolean?> = _testResult.asStateFlow()

    private val _isSaving = MutableStateFlow(false)
    val isSaving: StateFlow<Boolean> = _isSaving.asStateFlow()

    private val _saveComplete = MutableStateFlow(false)
    val saveComplete: StateFlow<Boolean> = _saveComplete.asStateFlow()

    private var editingProviderId: String? = null

    /// Load an existing provider for editing. Populates all fields from DB and ApiKeyStore.
    fun loadProvider(providerId: String) {
        viewModelScope.launch {
            val entity = providerDao.getById(providerId) ?: return@launch
            editingProviderId = providerId
            _selectedType.value = ProviderType.fromValue(entity.type)
            _selectedModel.value = entity.defaultModel ?: _selectedType.value.defaultModel
            _apiKey.value = apiKeyStore.retrieve(providerId) ?: ""
        }
    }

    /// Update selected provider type. Resets model to the new type's default and clears test result.
    fun onTypeChanged(type: ProviderType) {
        _selectedType.value = type
        _selectedModel.value = type.defaultModel
        _testResult.value = null
    }

    /// Update API key text. Clears any previous test result.
    fun onApiKeyChanged(key: String) {
        _apiKey.value = key
        _testResult.value = null
    }

    /// Update the selected model.
    fun onModelChanged(model: String) {
        _selectedModel.value = model
    }

    /// Simulate a connection test. Placeholder that always succeeds after a 1-second delay.
    fun testConnection() {
        viewModelScope.launch {
            _isTesting.value = true
            _testResult.value = null
            delay(1000)
            _testResult.value = true
            _isTesting.value = false
        }
    }

    /// Validate and save the provider. Stores the API key, upserts the provider entity,
    /// and signals completion for navigation.
    fun save() {
        val key = _apiKey.value
        if (key.isBlank()) return

        viewModelScope.launch {
            _isSaving.value = true

            val providerId = editingProviderId ?: UUID.randomUUID().toString()
            val type = _selectedType.value

            apiKeyStore.store(providerId, key)

            val entity = ProviderEntity(
                id = providerId,
                type = type.value,
                name = type.displayName,
                defaultModel = _selectedModel.value,
                createdAt = System.currentTimeMillis(),
            )

            val existing = providerDao.getById(providerId)
            if (existing != null) {
                providerDao.update(entity)
            } else {
                providerDao.insert(entity)
            }

            _isSaving.value = false
            _saveComplete.value = true
        }
    }

    /// Delete a provider and its API key from storage.
    fun deleteProvider() {
        val providerId = editingProviderId ?: return
        viewModelScope.launch {
            providerDao.deleteById(providerId)
            apiKeyStore.delete(providerId)
            _saveComplete.value = true
        }
    }
}
