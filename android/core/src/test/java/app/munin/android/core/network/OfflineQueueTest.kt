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

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class OfflineQueueTest {

    private lateinit var queue: OfflineQueue

    @Before
    fun setup() {
        queue = OfflineQueue()
    }

    @Test
    fun `starts empty`() {
        assertTrue(queue.isEmpty)
        assertEquals(0, queue.size)
    }

    @Test
    fun `enqueue adds message`() {
        queue.enqueue("conv1", "Hello")
        assertEquals(1, queue.size)
    }

    @Test
    fun `dequeue returns first message`() {
        queue.enqueue("conv1", "Hello")
        queue.enqueue("conv2", "World")

        val msg = queue.dequeue()
        assertNotNull(msg)
        assertEquals("conv1", msg!!.conversationId)
        assertEquals("Hello", msg.content)
        assertEquals(1, queue.size)
    }

    @Test
    fun `dequeue returns null when empty`() {
        assertNull(queue.dequeue())
    }

    @Test
    fun `pending returns all without removing`() {
        queue.enqueue("conv1", "A")
        queue.enqueue("conv2", "B")

        val pending = queue.pending()
        assertEquals(2, pending.size)
        assertEquals(2, queue.size) // Still in queue
    }

    @Test
    fun `clear removes all messages`() {
        queue.enqueue("conv1", "A")
        queue.enqueue("conv2", "B")
        queue.clear()
        assertTrue(queue.isEmpty)
    }

    @Test
    fun `FIFO ordering preserved`() {
        queue.enqueue("conv1", "First")
        queue.enqueue("conv2", "Second")
        queue.enqueue("conv3", "Third")

        assertEquals("First", queue.dequeue()?.content)
        assertEquals("Second", queue.dequeue()?.content)
        assertEquals("Third", queue.dequeue()?.content)
    }
}
