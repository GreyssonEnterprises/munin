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

package app.munin.android.core.routing

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class QueryClassifierTest {

    private lateinit var classifier: QueryClassifier

    @Before
    fun setUp() {
        classifier = QueryClassifier()
    }

    // --- Simple queries ---

    @Test
    fun `simple query - remind me`() {
        val result = classifier.classify("Remind me to call Mom at 5")
        assertEquals(QueryComplexity.SIMPLE, result)
    }

    @Test
    fun `simple query - calendar check`() {
        val result = classifier.classify("What's on my calendar?")
        assertEquals(QueryComplexity.SIMPLE, result)
    }

    @Test
    fun `simple query - location`() {
        val result = classifier.classify("Find coffee nearby")
        assertEquals(QueryComplexity.SIMPLE, result)
    }

    // --- Standard queries ---

    @Test
    fun `standard query - scan receipt`() {
        val result = classifier.classify("Scan this receipt and categorize it")
        assertEquals(QueryComplexity.STANDARD, result)
    }

    @Test
    fun `standard query - summarize`() {
        val result = classifier.classify("Summarize my day")
        assertEquals(QueryComplexity.STANDARD, result)
    }

    // --- Complex queries ---

    @Test
    fun `complex query - analyze spending`() {
        val result = classifier.classify("Analyze my spending this month and find patterns")
        assertEquals(QueryComplexity.COMPLEX, result)
    }

    @Test
    fun `complex query - draft email`() {
        val result = classifier.classify("Draft a professional email responding to this thread")
        assertEquals(QueryComplexity.COMPLEX, result)
    }

    // --- Advanced queries ---

    @Test
    fun `advanced query - research`() {
        val result = classifier.classify(
            "Research the best insurance plan for my situation and explain the tradeoffs"
        )
        assertEquals(QueryComplexity.ADVANCED, result)
    }

    // --- Attachment signal ---

    @Test
    fun `attachment bumps to at least standard`() {
        val result = classifier.classify("", conversationMessageCount = 0, hasAttachment = true)
        assertNotEquals(QueryComplexity.SIMPLE, result)
        assertTrue(
            result == QueryComplexity.STANDARD ||
            result == QueryComplexity.COMPLEX ||
            result == QueryComplexity.ADVANCED
        )
    }

    // --- Conversation depth signal ---

    @Test
    fun `deep conversation biases higher`() {
        val shallow = classifier.classify("hi", conversationMessageCount = 0)
        val deep = classifier.classify("hi", conversationMessageCount = 10)
        assertTrue(
            "Deep conversation should bias toward higher complexity",
            deep.ordinal >= shallow.ordinal
        )
    }

    // --- Edge cases ---

    @Test
    fun `empty query returns simple`() {
        val result = classifier.classify("")
        assertEquals(QueryComplexity.SIMPLE, result)
    }

    @Test
    fun `short query defaults simple`() {
        val result = classifier.classify("hi")
        assertEquals(QueryComplexity.SIMPLE, result)
    }
}
