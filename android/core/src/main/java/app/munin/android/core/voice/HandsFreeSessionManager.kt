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

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

/// A single turn in the hands-free conversation transcript.
data class ConversationTurn(
    val role: Role,
    val text: String,
) {
    enum class Role { USER, ASSISTANT }
}

/// Orchestrates the continuous hands-free conversation loop on Android.
///
/// State machine: idle → (awaitingWakeWord) → listening → processing → speaking → listening → …
/// Mirrors iOS HandsFreeSessionManager behavior.
class HandsFreeSessionManager(
    private val recognizer: SpeechRecognizerWrapper = SpeechRecognizerWrapper(),
    private val synthesizer: SpeechSynthesizerWrapper = SpeechSynthesizerWrapper(),
    private val wakeWordDetector: WakeWordDetector = WakeWordDetector(),
    private val onTranscriptionReady: suspend (String) -> String = { "" },
) {
    enum class SessionState {
        IDLE,
        AWAITING_WAKE_WORD,
        LISTENING,
        PROCESSING,
        SPEAKING,
        ERROR,
    }

    private val _state = MutableStateFlow(SessionState.IDLE)
    val state = _state.asStateFlow()

    private val _conversationHistory = MutableStateFlow<List<ConversationTurn>>(emptyList())
    val conversationHistory = _conversationHistory.asStateFlow()

    private val _errorMessage = MutableStateFlow("")
    val errorMessage = _errorMessage.asStateFlow()

    private val _partialText = MutableStateFlow("")
    val partialText = _partialText.asStateFlow()

    private val scope = CoroutineScope(Dispatchers.Main + SupervisorJob())
    private var silenceTimerJob: Job? = null
    private var isPaused = false
    private var continuousMode = true
    private var silenceTimeoutMs = 120_000L

    /// Start a hands-free session.
    fun startSession(useWakeWord: Boolean = false) {
        if (_state.value != SessionState.IDLE) return
        _conversationHistory.value = emptyList()
        _partialText.value = ""
        isPaused = false

        if (useWakeWord) {
            startWakeWordListening()
        } else {
            startListening()
        }
    }

    /// Stop the session entirely.
    fun stopSession() {
        silenceTimerJob?.cancel()
        recognizer.stopListening()
        synthesizer.stop()
        wakeWordDetector.stopListening()
        _state.value = SessionState.IDLE
        isPaused = false
    }

    /// Interrupt TTS and return to listening (or idle).
    fun skipSpeaking() {
        if (_state.value != SessionState.SPEAKING) return
        synthesizer.stop()
        if (continuousMode) {
            startListening()
        } else {
            _state.value = SessionState.IDLE
        }
    }

    /// Pause session (e.g., phone call interruption).
    fun pauseSession() {
        isPaused = true
        silenceTimerJob?.cancel()
        recognizer.stopListening()
        synthesizer.stop()
        wakeWordDetector.stopListening()
    }

    /// Resume from paused state.
    fun resumeSession() {
        if (!isPaused) return
        isPaused = false
        when (_state.value) {
            SessionState.LISTENING -> startListening()
            SessionState.AWAITING_WAKE_WORD -> startWakeWordListening()
            SessionState.SPEAKING -> { /* TTS will need to be restarted externally */ }
            else -> startListening()
        }
    }

    /// Dismiss error and return to idle.
    fun dismissError() {
        if (_state.value != SessionState.ERROR) return
        _state.value = SessionState.IDLE
        _errorMessage.value = ""
    }

    // Called by platform layer when partial speech results arrive.
    fun onPartialResult(text: String) {
        _partialText.value = text
        resetSilenceTimer()
    }

    // Called by platform layer when final speech result is available.
    fun onFinalResult(text: String) {
        val trimmed = text.trim()
        if (trimmed.isEmpty()) {
            if (continuousMode && !isPaused) {
                startListening()
            } else {
                _state.value = SessionState.IDLE
            }
            return
        }
        processTranscription(trimmed)
    }

    // Called when TTS completes.
    fun onSpeechComplete() {
        if (continuousMode && !isPaused) {
            startListening()
        } else {
            _state.value = SessionState.IDLE
        }
    }

    // Called on speech recognition error.
    fun onRecognitionError(errorCode: Int) {
        _state.value = SessionState.ERROR
        _errorMessage.value = "Speech recognition error: $errorCode"
    }

    // MARK: - Internal

    private fun startWakeWordListening() {
        _state.value = SessionState.AWAITING_WAKE_WORD
        wakeWordDetector.startListening()
        scope.launch {
            wakeWordDetector.events.collect { event ->
                when (event) {
                    is WakeWordEvent.Detected -> {
                        wakeWordDetector.stopListening()
                        startListening()
                    }
                    is WakeWordEvent.Error -> {
                        _state.value = SessionState.ERROR
                        _errorMessage.value = event.message
                    }
                }
            }
        }
    }

    private fun startListening() {
        _state.value = SessionState.LISTENING
        _partialText.value = ""
        recognizer.startListening()
        startSilenceTimer()
    }

    private fun processTranscription(text: String) {
        _state.value = SessionState.PROCESSING
        recognizer.stopListening()
        silenceTimerJob?.cancel()

        _conversationHistory.value = _conversationHistory.value + ConversationTurn(ConversationTurn.Role.USER, text)

        scope.launch {
            try {
                val response = onTranscriptionReady(text)
                val trimmed = response.trim()
                if (trimmed.isEmpty()) {
                    if (continuousMode) startListening() else _state.value = SessionState.IDLE
                    return@launch
                }
                _conversationHistory.value = _conversationHistory.value + ConversationTurn(ConversationTurn.Role.ASSISTANT, trimmed)
                _state.value = SessionState.SPEAKING
                synthesizer.speak(trimmed)
            } catch (e: Exception) {
                _state.value = SessionState.ERROR
                _errorMessage.value = e.message ?: "Unknown error"
            }
        }
    }

    private fun startSilenceTimer() {
        silenceTimerJob?.cancel()
        if (silenceTimeoutMs <= 0) return
        silenceTimerJob = scope.launch {
            delay(silenceTimeoutMs)
            stopSession()
        }
    }

    private fun resetSilenceTimer() {
        startSilenceTimer()
    }

    fun destroy() {
        scope.cancel()
    }
}
