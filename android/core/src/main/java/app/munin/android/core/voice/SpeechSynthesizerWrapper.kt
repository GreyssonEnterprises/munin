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

/// Wrapper around Android TextToSpeech for voice output.
/// Mirrors iOS SpeechSynthesizer.
class SpeechSynthesizerWrapper {
    private val _isSpeaking = MutableStateFlow(false)
    val isSpeaking = _isSpeaking.asStateFlow()

    /// Speak the given text aloud.
    fun speak(text: String) {
        _isSpeaking.value = true
        // Actual Android TTS integration deferred to platform wiring
    }

    /// Stop speaking.
    fun stop() {
        _isSpeaking.value = false
    }

    /// Called when utterance completes.
    fun onDone() {
        _isSpeaking.value = false
    }
}
