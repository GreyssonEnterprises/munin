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

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.CalendarMonth
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.DeleteForever
import androidx.compose.material.icons.filled.Memory
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.Security
import androidx.compose.material.icons.filled.Storage
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import app.munin.android.R
import app.munin.android.core.storage.entity.ProviderEntity
import app.munin.android.ui.components.ProviderHealthCard
import java.text.NumberFormat
import java.util.Locale

/// Settings screen — provider setup, spending, privacy, audit log, navigation to memories/tasks.
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SettingsScreen(
    onBack: () -> Unit,
    onMemoriesClick: () -> Unit = {},
    onScheduledTasksClick: () -> Unit = {},
    onPersonalityClick: () -> Unit = {},
    onStorageClick: () -> Unit = {},
    onProviderClick: (String?) -> Unit = {},
    viewModel: SettingsViewModel = hiltViewModel(),
) {
    val providers by viewModel.providers.collectAsState()
    val totalCostToday by viewModel.totalCostToday.collectAsState()
    val providerHealth by viewModel.providerHealthMap.collectAsState()
    val auditLogs by viewModel.auditLogs.collectAsState()
    val saveResult by viewModel.saveResult.collectAsState()

    val snackbarHostState = remember { SnackbarHostState() }

    LaunchedEffect(saveResult) {
        saveResult?.let {
            snackbarHostState.showSnackbar(it)
            viewModel.dismissSaveResult()
        }
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.settings_title)) },
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.nav_back))
                    }
                },
            )
        },
        snackbarHost = { SnackbarHost(snackbarHostState) },
    ) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .verticalScroll(rememberScrollState())
                .padding(16.dp),
        ) {
            // Provider Setup
            SectionHeader(stringResource(R.string.settings_providers))

            if (providers.isEmpty()) {
                Text(
                    stringResource(R.string.provider_no_providers),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(vertical = 8.dp),
                )
            } else {
                providers.forEach { provider ->
                    ProviderRow(
                        provider = provider,
                        hasKey = viewModel.hasApiKey(provider.id),
                        onClick = { onProviderClick(provider.id) },
                    )
                }
            }

            Spacer(modifier = Modifier.height(8.dp))

            OutlinedButton(
                onClick = { onProviderClick(null) },
                modifier = Modifier.fillMaxWidth(),
            ) {
                Icon(Icons.Default.Add, contentDescription = null)
                Spacer(modifier = Modifier.width(8.dp))
                Text(stringResource(R.string.provider_add))
            }

            // Provider Health
            if (providerHealth.isNotEmpty()) {
                Spacer(modifier = Modifier.height(20.dp))
                SectionHeader(stringResource(R.string.settings_provider_health))
                providerHealth.forEach { (id, health) ->
                    val name = providers.find { it.id == id }?.name ?: id
                    ProviderHealthCard(
                        providerName = name,
                        health = health,
                        modifier = Modifier.padding(vertical = 4.dp),
                    )
                }
            }

            // Spending
            Spacer(modifier = Modifier.height(20.dp))
            SectionHeader(stringResource(R.string.settings_spending))
            Card(modifier = Modifier.fillMaxWidth()) {
                Column(modifier = Modifier.padding(16.dp)) {
                    Text(stringResource(R.string.settings_today_cost), style = MaterialTheme.typography.bodyMedium)
                    Text(
                        text = NumberFormat.getCurrencyInstance(Locale.US).format(totalCostToday),
                        style = MaterialTheme.typography.headlineSmall,
                        color = MaterialTheme.colorScheme.primary,
                    )
                    Spacer(modifier = Modifier.height(8.dp))
                    Button(
                        onClick = { viewModel.clearUsageData() },
                        colors = ButtonDefaults.buttonColors(
                            containerColor = MaterialTheme.colorScheme.errorContainer,
                            contentColor = MaterialTheme.colorScheme.onErrorContainer,
                        ),
                    ) {
                        Text(stringResource(R.string.settings_clear_usage))
                    }
                }
            }

            // Navigation items
            Spacer(modifier = Modifier.height(20.dp))
            SectionHeader(stringResource(R.string.settings_data))

            NavigationRow(
                icon = { Icon(Icons.Default.Person, contentDescription = null) },
                title = stringResource(R.string.personality_title),
                onClick = onPersonalityClick,
            )
            NavigationRow(
                icon = { Icon(Icons.Default.Memory, contentDescription = null) },
                title = stringResource(R.string.settings_memories),
                onClick = onMemoriesClick,
            )
            NavigationRow(
                icon = { Icon(Icons.Default.CalendarMonth, contentDescription = null) },
                title = stringResource(R.string.settings_scheduled_tasks),
                onClick = onScheduledTasksClick,
            )
            NavigationRow(
                icon = { Icon(Icons.Default.Storage, contentDescription = null) },
                title = stringResource(R.string.storage_title),
                onClick = onStorageClick,
            )

            // Privacy
            Spacer(modifier = Modifier.height(20.dp))
            SectionHeader(stringResource(R.string.settings_privacy))
            Text(
                text = stringResource(R.string.settings_privacy_desc),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(vertical = 4.dp),
            )

            // Audit Log
            Spacer(modifier = Modifier.height(20.dp))
            SectionHeader(stringResource(R.string.settings_audit_log))
            if (auditLogs.isEmpty()) {
                Text(
                    stringResource(R.string.settings_audit_empty),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            } else {
                Card(modifier = Modifier.fillMaxWidth()) {
                    Column(modifier = Modifier.padding(12.dp)) {
                        auditLogs.take(10).forEachIndexed { index, entry ->
                            Text(
                                text = "${entry.action}: ${entry.result}",
                                style = MaterialTheme.typography.bodySmall,
                            )
                            if (index < minOf(auditLogs.size - 1, 9)) {
                                HorizontalDivider(modifier = Modifier.padding(vertical = 4.dp))
                            }
                        }
                        if (auditLogs.size > 10) {
                            Text(
                                text = stringResource(R.string.audit_more, auditLogs.size - 10),
                                style = MaterialTheme.typography.labelSmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                modifier = Modifier.padding(top = 4.dp),
                            )
                        }
                    }
                }
                Spacer(modifier = Modifier.height(8.dp))
                Button(
                    onClick = { viewModel.clearAuditLog() },
                    colors = ButtonDefaults.buttonColors(
                        containerColor = MaterialTheme.colorScheme.errorContainer,
                        contentColor = MaterialTheme.colorScheme.onErrorContainer,
                    ),
                ) {
                    Icon(Icons.Default.DeleteForever, contentDescription = null)
                    Spacer(modifier = Modifier.width(4.dp))
                    Text(stringResource(R.string.settings_clear_audit))
                }
            }

            // About
            Spacer(modifier = Modifier.height(20.dp))
            SectionHeader(stringResource(R.string.settings_about))
            Text(
                text = stringResource(R.string.settings_about_text),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )

            Spacer(modifier = Modifier.height(32.dp))
        }
    }
}

@Composable
private fun SectionHeader(title: String) {
    Text(
        text = title,
        style = MaterialTheme.typography.titleMedium,
        modifier = Modifier.padding(bottom = 8.dp),
    )
}

@Composable
private fun ProviderRow(
    provider: ProviderEntity,
    hasKey: Boolean,
    onClick: () -> Unit,
) {
    Card(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 4.dp)
            .clickable(onClick = onClick),
    ) {
        Row(
            modifier = Modifier.padding(16.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(modifier = Modifier.weight(1f)) {
                Text(provider.name, style = MaterialTheme.typography.titleSmall)
                val model = provider.defaultModel
                if (model != null) {
                    Text(
                        model,
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
            if (hasKey) {
                Icon(
                    Icons.Default.Security,
                    contentDescription = stringResource(R.string.provider_configured),
                    tint = MaterialTheme.colorScheme.primary,
                )
            }
            Spacer(modifier = Modifier.width(8.dp))
            Icon(
                Icons.Default.ChevronRight,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

@Composable
private fun NavigationRow(
    icon: @Composable () -> Unit,
    title: String,
    onClick: () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        icon()
        Spacer(modifier = Modifier.width(12.dp))
        Text(
            text = title,
            style = MaterialTheme.typography.bodyLarge,
            modifier = Modifier.weight(1f),
        )
        Icon(
            Icons.Default.ChevronRight,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
}
