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

package app.munin.android.ui.voice

import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material.icons.filled.MicOff
import androidx.compose.material.icons.filled.Stop
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.scale
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import app.munin.android.R
import app.munin.android.core.voice.VoiceSessionManager.SessionState

/// Full-screen hands-free voice interaction. Mirrors iOS HandsFreeView.
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HandsFreeScreen(
    viewModel: VoiceViewModel,
    onBack: () -> Unit,
) {
    val sessionState by viewModel.sessionState.collectAsState()
    val partialResult by viewModel.partialResult.collectAsState()
    val lastResponse by viewModel.lastResponse.collectAsState()

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.voice_hands_free)) },
                navigationIcon = {
                    IconButton(onClick = {
                        viewModel.endSession()
                        onBack()
                    }) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.nav_back))
                    }
                },
            )
        },
        floatingActionButton = {
            FloatingActionButton(
                onClick = {
                    when (sessionState) {
                        SessionState.IDLE -> viewModel.startSession()
                        SessionState.LISTENING -> viewModel.stopListening()
                        SessionState.PROCESSING -> { /* wait */ }
                        SessionState.SPEAKING -> viewModel.stopSpeaking()
                    }
                },
                modifier = Modifier.semantics {
                    contentDescription = when (sessionState) {
                        SessionState.IDLE -> "Start listening"
                        SessionState.LISTENING -> "Stop listening"
                        SessionState.PROCESSING -> "Processing"
                        SessionState.SPEAKING -> "Stop speaking"
                    }
                },
            ) {
                Icon(
                    imageVector = when (sessionState) {
                        SessionState.IDLE -> Icons.Default.Mic
                        SessionState.LISTENING -> Icons.Default.Stop
                        SessionState.PROCESSING -> Icons.Default.MicOff
                        SessionState.SPEAKING -> Icons.Default.Stop
                    },
                    contentDescription = null,
                )
            }
        },
    ) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .padding(24.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center,
        ) {
            // State indicator
            VoiceStateOrb(state = sessionState)

            Spacer(modifier = Modifier.height(24.dp))

            Text(
                text = when (sessionState) {
                    SessionState.IDLE -> stringResource(R.string.voice_tap_to_start)
                    SessionState.LISTENING -> stringResource(R.string.voice_listening)
                    SessionState.PROCESSING -> stringResource(R.string.voice_processing)
                    SessionState.SPEAKING -> stringResource(R.string.voice_speaking)
                },
                style = MaterialTheme.typography.headlineSmall,
                color = MaterialTheme.colorScheme.onSurface,
            )

            // Partial result while listening
            if (sessionState == SessionState.LISTENING && partialResult.isNotEmpty()) {
                Spacer(modifier = Modifier.height(16.dp))
                Text(
                    text = partialResult,
                    style = MaterialTheme.typography.bodyLarge,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }

            // Last response
            if (lastResponse.isNotEmpty()) {
                Spacer(modifier = Modifier.height(24.dp))
                Text(
                    text = lastResponse,
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurface,
                )
            }
        }
    }
}

@Composable
private fun VoiceStateOrb(state: SessionState) {
    val infiniteTransition = rememberInfiniteTransition(label = "orb")
    val scale by infiniteTransition.animateFloat(
        initialValue = 1f,
        targetValue = if (state == SessionState.LISTENING) 1.3f else 1.1f,
        animationSpec = infiniteRepeatable(
            animation = tween(if (state == SessionState.LISTENING) 600 else 1200),
            repeatMode = RepeatMode.Reverse,
        ),
        label = "orb_scale",
    )

    val color = when (state) {
        SessionState.IDLE -> MaterialTheme.colorScheme.surfaceVariant
        SessionState.LISTENING -> MaterialTheme.colorScheme.error
        SessionState.PROCESSING -> MaterialTheme.colorScheme.tertiary
        SessionState.SPEAKING -> MaterialTheme.colorScheme.primary
    }

    Box(
        modifier = Modifier
            .size(120.dp)
            .scale(if (state != SessionState.IDLE) scale else 1f)
            .background(color, CircleShape),
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            imageVector = when (state) {
                SessionState.IDLE -> Icons.Default.Mic
                SessionState.LISTENING -> Icons.Default.Mic
                SessionState.PROCESSING -> Icons.Default.MicOff
                SessionState.SPEAKING -> Icons.Default.MicOff
            },
            contentDescription = null,
            modifier = Modifier.size(48.dp),
            tint = MaterialTheme.colorScheme.onPrimary,
        )
    }
}
