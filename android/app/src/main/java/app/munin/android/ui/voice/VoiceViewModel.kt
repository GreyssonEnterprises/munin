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

import androidx.lifecycle.ViewModel
import app.munin.android.core.voice.VoiceSessionManager
import app.munin.android.core.voice.VoiceSessionManager.SessionState
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import javax.inject.Inject

/// ViewModel for voice UI screens. Bridges VoiceSessionManager to Compose.
@HiltViewModel
class VoiceViewModel @Inject constructor(
    private val voiceSessionManager: VoiceSessionManager,
) : ViewModel() {

    val sessionState = voiceSessionManager.state

    val partialResult = voiceSessionManager.recognizer.partialResult

    private val _lastResponse = MutableStateFlow("")
    val lastResponse = _lastResponse.asStateFlow()

    fun startSession() {
        voiceSessionManager.startSession()
    }

    fun stopListening() {
        voiceSessionManager.onInputReceived()
    }

    fun stopSpeaking() {
        voiceSessionManager.synthesizer.stop()
        voiceSessionManager.endSession()
    }

    fun endSession() {
        voiceSessionManager.endSession()
    }

    fun setLastResponse(text: String) {
        _lastResponse.value = text
    }
}
