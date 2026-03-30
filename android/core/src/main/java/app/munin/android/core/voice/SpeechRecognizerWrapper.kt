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

import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow

/// Wrapper around Android SpeechRecognizer for voice input.
/// Mirrors iOS SpeechRecognizer.
class SpeechRecognizerWrapper {
    private val _isListening = MutableStateFlow(false)
    val isListening = _isListening.asStateFlow()

    private val _partialResult = MutableStateFlow("")
    val partialResult = _partialResult.asStateFlow()

    private val _finalResult = MutableStateFlow("")
    val finalResult = _finalResult.asStateFlow()

    /// Start listening for speech. Requires RECORD_AUDIO permission.
    fun startListening() {
        _isListening.value = true
        _partialResult.value = ""
        _finalResult.value = ""
        // Actual Android SpeechRecognizer integration deferred to platform wiring
    }

    /// Stop listening.
    fun stopListening() {
        _isListening.value = false
    }

    /// Called by the platform layer when partial results arrive.
    fun onPartialResult(text: String) {
        _partialResult.value = text
    }

    /// Called by the platform layer when final result is available.
    fun onFinalResult(text: String) {
        _finalResult.value = text
        _isListening.value = false
    }

    /// Called on error.
    fun onError(errorCode: Int) {
        _isListening.value = false
    }
}
