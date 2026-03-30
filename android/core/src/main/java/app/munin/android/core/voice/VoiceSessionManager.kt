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

package app.munin.android.core.voice

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow

/// Coordinates speech recognition and synthesis for hands-free mode.
/// Mirrors iOS VoiceSessionManager.
class VoiceSessionManager(
    val recognizer: SpeechRecognizerWrapper = SpeechRecognizerWrapper(),
    val synthesizer: SpeechSynthesizerWrapper = SpeechSynthesizerWrapper(),
) {
    enum class SessionState {
        IDLE,
        LISTENING,
        PROCESSING,
        SPEAKING,
    }

    private val _state = MutableStateFlow(SessionState.IDLE)
    val state = _state.asStateFlow()

    /// Start a voice interaction session (listen -> process -> speak).
    fun startSession() {
        _state.value = SessionState.LISTENING
        recognizer.startListening()
    }

    /// Transition to processing state (after voice input received).
    fun onInputReceived() {
        _state.value = SessionState.PROCESSING
        recognizer.stopListening()
    }

    /// Speak the response and transition to speaking state.
    fun speakResponse(text: String) {
        _state.value = SessionState.SPEAKING
        synthesizer.speak(text)
    }

    /// End the session.
    fun endSession() {
        recognizer.stopListening()
        synthesizer.stop()
        _state.value = SessionState.IDLE
    }

    /// Called when speech output completes — returns to idle or listens again.
    fun onSpeechComplete(continuousMode: Boolean = false) {
        if (continuousMode) {
            _state.value = SessionState.LISTENING
            recognizer.startListening()
        } else {
            _state.value = SessionState.IDLE
        }
    }
}
