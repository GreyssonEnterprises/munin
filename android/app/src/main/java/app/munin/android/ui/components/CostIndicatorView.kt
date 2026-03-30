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

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.tooling.preview.Preview
import app.munin.android.ui.theme.MuninTheme
import java.text.NumberFormat
import java.util.Locale

/// Displays estimated cost in a subtle label.
@Composable
fun CostIndicatorView(
    costDollars: Double,
    modifier: Modifier = Modifier,
) {
    if (costDollars <= 0.0) return

    val formatted = formatCost(costDollars)

    Text(
        text = formatted,
        modifier = modifier.semantics {
            contentDescription = "Estimated cost: $formatted"
        },
        style = MaterialTheme.typography.labelSmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.7f),
    )
}

private fun formatCost(cost: Double): String {
    val formatter = NumberFormat.getCurrencyInstance(Locale.US)
    formatter.minimumFractionDigits = if (cost < 0.01) 4 else 2
    formatter.maximumFractionDigits = if (cost < 0.01) 4 else 2
    return formatter.format(cost)
}

@Preview(showBackground = true)
@Composable
private fun CostIndicatorPreview() {
    MuninTheme {
        CostIndicatorView(costDollars = 0.0023)
    }
}
