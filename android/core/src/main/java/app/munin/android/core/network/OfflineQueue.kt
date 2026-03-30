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

package app.munin.android.core.network

import java.util.concurrent.ConcurrentLinkedQueue

/// Queues messages for retry when offline. Mirrors iOS OfflineQueue.
class OfflineQueue {
    data class QueuedMessage(
        val conversationId: String,
        val content: String,
        val enqueuedAt: Long = System.currentTimeMillis(),
    )

    private val queue = ConcurrentLinkedQueue<QueuedMessage>()

    /// Enqueue a message for later retry.
    fun enqueue(conversationId: String, content: String) {
        queue.add(QueuedMessage(conversationId, content))
    }

    /// Dequeue the next message.
    fun dequeue(): QueuedMessage? = queue.poll()

    /// Peek at all queued messages without removing.
    fun pending(): List<QueuedMessage> = queue.toList()

    /// Number of queued messages.
    val size: Int get() = queue.size

    /// Whether the queue is empty.
    val isEmpty: Boolean get() = queue.isEmpty()

    /// Clear all queued messages.
    fun clear() = queue.clear()
}
