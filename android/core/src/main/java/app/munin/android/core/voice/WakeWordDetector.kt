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
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.asSharedFlow

/// Event emitted by the wake word detector.
sealed class WakeWordEvent {
    data class Detected(val confidence: Float) : WakeWordEvent()
    data class Error(val message: String) : WakeWordEvent()
}

/// Detects "Hey Munin" using Android SpeechRecognizer with keyword filtering.
///
/// Uses on-device speech recognition where available, with fuzzy matching
/// against the wake phrase. Mirrors iOS LiveWakeWordDetector behavior.
class WakeWordDetector(
    private val recognizer: SpeechRecognizerWrapper = SpeechRecognizerWrapper(),
) {
    private val wakePhrase = "hey munin"
    private val maxEditDistance = 2

    private val _events = MutableSharedFlow<WakeWordEvent>(extraBufferCapacity = 8)
    val events: Flow<WakeWordEvent> = _events.asSharedFlow()

    private var _isListening = false
    val isListening: Boolean get() = _isListening

    /// Start listening for the wake phrase.
    fun startListening() {
        _isListening = true
        recognizer.startListening()
    }

    /// Stop listening.
    fun stopListening() {
        _isListening = false
        recognizer.stopListening()
    }

    /// Called by platform layer when partial results arrive from SpeechRecognizer.
    fun onPartialResult(text: String) {
        if (containsWakePhrase(text.lowercase())) {
            _events.tryEmit(WakeWordEvent.Detected(confidence = 0.9f))
            // Reset to avoid repeated triggers.
            recognizer.stopListening()
        }
    }

    /// Called on recognition error.
    fun onError(errorCode: Int) {
        _events.tryEmit(WakeWordEvent.Error("Speech recognition error: $errorCode"))
        _isListening = false
    }

    private fun containsWakePhrase(text: String): Boolean {
        // Exact substring check first.
        if (text.contains(wakePhrase)) return true

        // Fuzzy match: slide a window of wake-phrase length over the text.
        val words = text.split(" ")
        val phraseWords = wakePhrase.split(" ")
        if (words.size < phraseWords.size) return false

        for (i in 0..(words.size - phraseWords.size)) {
            val window = words.subList(i, i + phraseWords.size).joinToString(" ")
            if (levenshteinDistance(window, wakePhrase) <= maxEditDistance) return true
        }
        return false
    }

    private fun levenshteinDistance(a: String, b: String): Int {
        val m = a.length
        val n = b.length
        if (m == 0) return n
        if (n == 0) return m

        var prev = IntArray(n + 1) { it }
        val curr = IntArray(n + 1)

        for (i in 1..m) {
            curr[0] = i
            for (j in 1..n) {
                val cost = if (a[i - 1] == b[j - 1]) 0 else 1
                curr[j] = minOf(
                    prev[j] + 1,      // deletion
                    curr[j - 1] + 1,  // insertion
                    prev[j - 1] + cost // substitution
                )
            }
            prev = curr.copyOf()
        }
        return prev[n]
    }
}
