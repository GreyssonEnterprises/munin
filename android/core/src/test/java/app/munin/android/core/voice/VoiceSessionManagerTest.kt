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

import app.munin.android.core.voice.VoiceSessionManager.SessionState
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test

class VoiceSessionManagerTest {

    private lateinit var manager: VoiceSessionManager

    @Before
    fun setup() {
        manager = VoiceSessionManager()
    }

    @Test
    fun `initial state is IDLE`() {
        assertEquals(SessionState.IDLE, manager.state.value)
    }

    @Test
    fun `startSession transitions to LISTENING`() {
        manager.startSession()
        assertEquals(SessionState.LISTENING, manager.state.value)
    }

    @Test
    fun `onInputReceived transitions to PROCESSING`() {
        manager.startSession()
        manager.onInputReceived()
        assertEquals(SessionState.PROCESSING, manager.state.value)
    }

    @Test
    fun `speakResponse transitions to SPEAKING`() {
        manager.speakResponse("Hello")
        assertEquals(SessionState.SPEAKING, manager.state.value)
    }

    @Test
    fun `endSession transitions to IDLE`() {
        manager.startSession()
        manager.endSession()
        assertEquals(SessionState.IDLE, manager.state.value)
    }

    @Test
    fun `onSpeechComplete returns to IDLE by default`() {
        manager.speakResponse("Hello")
        manager.onSpeechComplete()
        assertEquals(SessionState.IDLE, manager.state.value)
    }

    @Test
    fun `onSpeechComplete with continuous mode returns to LISTENING`() {
        manager.speakResponse("Hello")
        manager.onSpeechComplete(continuousMode = true)
        assertEquals(SessionState.LISTENING, manager.state.value)
    }

    @Test
    fun `full session flow IDLE to LISTENING to PROCESSING to SPEAKING to IDLE`() {
        assertEquals(SessionState.IDLE, manager.state.value)
        manager.startSession()
        assertEquals(SessionState.LISTENING, manager.state.value)
        manager.onInputReceived()
        assertEquals(SessionState.PROCESSING, manager.state.value)
        manager.speakResponse("Response")
        assertEquals(SessionState.SPEAKING, manager.state.value)
        manager.onSpeechComplete()
        assertEquals(SessionState.IDLE, manager.state.value)
    }
}
