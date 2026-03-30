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

package app.munin.android.ui.chat

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import app.munin.android.core.agent.AgentEvent
import app.munin.android.core.agent.AgentLoop
import app.munin.android.core.network.NetworkMonitor
import app.munin.android.core.storage.dao.MessageDao
import app.munin.android.core.storage.entity.MessageEntity
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import javax.inject.Inject

/// ViewModel for the chat screen. Manages message state and agent interaction.
@HiltViewModel
class ChatViewModel @Inject constructor(
    private val messageDao: MessageDao,
    private val agentLoopProvider: AgentLoopProvider,
    private val networkMonitor: NetworkMonitor,
) : ViewModel() {

    private val _messages = MutableStateFlow<List<MessageEntity>>(emptyList())
    val messages: StateFlow<List<MessageEntity>> = _messages.asStateFlow()

    private val _streamingText = MutableStateFlow("")
    val streamingText: StateFlow<String> = _streamingText.asStateFlow()

    private val _isProcessing = MutableStateFlow(false)
    val isProcessing: StateFlow<Boolean> = _isProcessing.asStateFlow()

    private val _activeToolName = MutableStateFlow<String?>(null)
    val activeToolName: StateFlow<String?> = _activeToolName.asStateFlow()

    private val _isOffline = MutableStateFlow(false)
    val isOffline: StateFlow<Boolean> = _isOffline.asStateFlow()

    private val _errorMessage = MutableStateFlow<String?>(null)
    val errorMessage: StateFlow<String?> = _errorMessage.asStateFlow()

    private var conversationId: String = ""
    private var currentJob: Job? = null

    init {
        viewModelScope.launch {
            networkMonitor.isConnected.collectLatest { connected ->
                _isOffline.value = !connected
            }
        }
    }

    fun loadConversation(id: String) {
        conversationId = id
        viewModelScope.launch {
            messageDao.observeByConversation(id).collectLatest { msgs ->
                _messages.value = msgs
            }
        }
    }

    fun sendMessage(text: String) {
        if (conversationId.isBlank() || text.isBlank()) return

        currentJob?.cancel()
        _isProcessing.value = true
        _streamingText.value = ""
        _activeToolName.value = null

        currentJob = viewModelScope.launch {
            try {
                val agentLoop = agentLoopProvider.get()
                agentLoop.processInput(conversationId, text).collect { event ->
                    when (event) {
                        is AgentEvent.TextDelta -> {
                            _streamingText.value += event.content
                        }
                        is AgentEvent.ToolExecuting -> {
                            _activeToolName.value = event.toolName
                        }
                        is AgentEvent.ToolResult -> {
                            _activeToolName.value = null
                        }
                        is AgentEvent.Completed -> {
                            _streamingText.value = ""
                            _isProcessing.value = false
                        }
                        is AgentEvent.Error -> {
                            _errorMessage.value = event.throwable.message ?: "An error occurred"
                            _streamingText.value = ""
                            _isProcessing.value = false
                        }
                        else -> {}
                    }
                }
            } catch (e: Exception) {
                if (e is CancellationException) throw e
                _errorMessage.value = e.message ?: "An error occurred"
                _streamingText.value = ""
                _isProcessing.value = false
            }
        }
    }

    fun dismissError() {
        _errorMessage.value = null
    }

    /// Report AI-generated content (long-press action).
    fun reportContent(content: String, reason: String) {
        // Content reports are stored locally for user review.
        // In a production app this would persist via a ContentReportDao.
        android.util.Log.i("Munin", "Content report submitted: reason=$reason, contentLength=${content.length}")
    }

    override fun onCleared() {
        currentJob?.cancel()
        super.onCleared()
    }
}

/// Provider interface for AgentLoop — allows DI without circular dependency.
interface AgentLoopProvider {
    suspend fun get(): AgentLoop
}
