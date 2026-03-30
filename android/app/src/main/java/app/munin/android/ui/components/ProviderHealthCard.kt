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

package app.munin.android.ui.components

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import app.munin.android.core.storage.entity.ProviderHealthEntity
import app.munin.android.ui.theme.MuninTheme
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/// Card displaying provider health — success/failure ratio and last check time.
@Composable
fun ProviderHealthCard(
    providerName: String,
    health: ProviderHealthEntity?,
    modifier: Modifier = Modifier,
) {
    val total = (health?.successCount ?: 0) + (health?.failureCount ?: 0)
    val successRate = if (total > 0) {
        (health?.successCount ?: 0).toFloat() / total * 100
    } else {
        0f
    }
    val lastChecked = health?.lastChecked?.let {
        SimpleDateFormat("MMM d, h:mm a", Locale.getDefault()).format(Date(it))
    } ?: "Never"

    Card(
        modifier = modifier
            .fillMaxWidth()
            .semantics { contentDescription = "$providerName health: ${successRate.toInt()}% success" },
        colors = CardDefaults.cardColors(
            containerColor = MaterialTheme.colorScheme.surfaceVariant,
        ),
    ) {
        Column(modifier = Modifier.padding(12.dp)) {
            Text(
                text = providerName,
                style = MaterialTheme.typography.titleSmall,
            )

            Row(
                modifier = Modifier.padding(top = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = "${successRate.toInt()}% success",
                    style = MaterialTheme.typography.bodyMedium,
                    color = if (successRate >= 90f) MaterialTheme.colorScheme.primary
                    else if (successRate >= 50f) MaterialTheme.colorScheme.tertiary
                    else MaterialTheme.colorScheme.error,
                )
                Spacer(modifier = Modifier.width(12.dp))
                Text(
                    text = "${health?.successCount ?: 0}/${total} calls",
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }

            Text(
                text = "Last checked: $lastChecked",
                modifier = Modifier.padding(top = 2.dp),
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

@Preview(showBackground = true)
@Composable
private fun ProviderHealthCardPreview() {
    MuninTheme {
        ProviderHealthCard(
            providerName = "OpenAI",
            health = ProviderHealthEntity(
                providerId = "openai", lastChecked = System.currentTimeMillis(),
                successCount = 42, failureCount = 3,
            ),
        )
    }
}
