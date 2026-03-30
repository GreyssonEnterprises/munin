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
import app.munin.android.core.storage.dao.AuditDao
import app.munin.android.core.storage.dao.ProviderDao
import app.munin.android.core.storage.dao.UsageDao
import app.munin.android.core.storage.entity.AuditLogEntity
import app.munin.android.core.storage.entity.ProviderEntity
import app.munin.android.core.storage.entity.ProviderHealthEntity
import app.munin.android.core.storage.entity.UsageRecordEntity
import dagger.hilt.android.lifecycle.HiltViewModel
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import java.util.UUID
import javax.inject.Inject

/// ViewModel for the Settings screen. Manages providers, API keys, spending, and audit log.
@HiltViewModel
class SettingsViewModel @Inject constructor(
    private val providerDao: ProviderDao,
    private val usageDao: UsageDao,
    private val auditDao: AuditDao,
    @ApplicationContext private val context: Context,
) : ViewModel() {

    private val apiKeyStore = ApiKeyStore(context)

    val providers: StateFlow<List<ProviderEntity>> =
        providerDao.observeAll()
            .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    val usageRecords: StateFlow<List<UsageRecordEntity>> =
        usageDao.observeAll()
            .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    val auditLogs: StateFlow<List<AuditLogEntity>> =
        auditDao.observeAuditLogs()
            .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    private val _totalCostToday = MutableStateFlow(0.0)
    val totalCostToday: StateFlow<Double> = _totalCostToday.asStateFlow()

    private val _providerHealthMap = MutableStateFlow<Map<String, ProviderHealthEntity>>(emptyMap())
    val providerHealthMap: StateFlow<Map<String, ProviderHealthEntity>> = _providerHealthMap.asStateFlow()

    private val _saveResult = MutableStateFlow<String?>(null)
    val saveResult: StateFlow<String?> = _saveResult.asStateFlow()

    init {
        loadTodayCost()
        loadProviderHealth()
    }

    fun saveApiKey(providerType: ProviderType, apiKey: String) {
        if (apiKey.isBlank()) return
        viewModelScope.launch {
            val providerId = providerType.value
            apiKeyStore.store(providerId, apiKey)

            // Ensure provider entity exists
            val existing = providerDao.getById(providerId)
            if (existing == null) {
                providerDao.insert(
                    ProviderEntity(
                        id = providerId,
                        type = providerType.value,
                        name = providerType.name,
                        createdAt = System.currentTimeMillis(),
                    )
                )
            }
            _saveResult.value = "API key saved for ${providerType.name}"
        }
    }

    fun deleteProvider(providerId: String) {
        viewModelScope.launch {
            providerDao.deleteById(providerId)
            apiKeyStore.delete(providerId)
        }
    }

    fun hasApiKey(providerId: String): Boolean {
        return apiKeyStore.retrieve(providerId) != null
    }

    fun clearAuditLog() {
        viewModelScope.launch { auditDao.clearAuditLog() }
    }

    fun clearUsageData() {
        viewModelScope.launch { usageDao.deleteAll() }
    }

    fun dismissSaveResult() {
        _saveResult.value = null
    }

    private fun loadTodayCost() {
        viewModelScope.launch {
            val startOfDay = System.currentTimeMillis() - (System.currentTimeMillis() % 86_400_000)
            _totalCostToday.value = usageDao.totalCostSince(startOfDay) ?: 0.0
        }
    }

    private fun loadProviderHealth() {
        viewModelScope.launch {
            val providers = providerDao.getAll()
            val healthMap = mutableMapOf<String, ProviderHealthEntity>()
            for (provider in providers) {
                providerDao.getHealth(provider.id)?.let { healthMap[provider.id] = it }
            }
            _providerHealthMap.value = healthMap
        }
    }
}
