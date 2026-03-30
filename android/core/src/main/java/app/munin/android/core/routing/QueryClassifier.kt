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

/// Rule-based query classifier using weighted signals to determine complexity.
class QueryClassifier {

    /// Classify a query into a complexity level based on weighted heuristics.
    fun classify(
        query: String,
        conversationMessageCount: Int = 0,
        hasAttachment: Boolean = false,
    ): QueryComplexity {
        val scores = mutableMapOf(
            QueryComplexity.SIMPLE to 0.0,
            QueryComplexity.STANDARD to 0.0,
            QueryComplexity.COMPLEX to 0.0,
            QueryComplexity.ADVANCED to 0.0,
        )

        val lowerQuery = query.lowercase()

        // Signal 1: Intent keywords (weight 0.35)
        applyIntentSignal(lowerQuery, scores, weight = 0.35)

        // Signal 2: Query length (weight 0.15)
        applyLengthSignal(query, scores, weight = 0.15)

        // Signal 3: Conversation depth (weight 0.10)
        applyConversationDepthSignal(conversationMessageCount, scores, weight = 0.10)

        // Signal 4: Attachment presence (weight 0.10)
        applyAttachmentSignal(hasAttachment, scores, weight = 0.10)

        // Signal 5: Tool count estimation (weight 0.30)
        applyToolCountSignal(lowerQuery, scores, weight = 0.30)

        // Pick highest-scoring level
        var result = scores.maxByOrNull { it.value }?.key ?: QueryComplexity.STANDARD

        // Floor: attachments never classify as SIMPLE
        if (hasAttachment && result == QueryComplexity.SIMPLE) {
            result = QueryComplexity.STANDARD
        }

        return result
    }

    // -- Private signal methods --

    private fun applyIntentSignal(
        lowerQuery: String,
        scores: MutableMap<QueryComplexity, Double>,
        weight: Double,
    ) {
        val simpleKeywords = listOf(
            "remind", "calendar", "weather", "time", "find", "nearby",
            "what's", "set", "timer", "alarm", "when", "where",
            "what time", "how far", "open", "close", "turn on", "turn off",
        )
        val standardKeywords = listOf(
            "scan", "summarize", "text", "message", "send", "check",
            "show", "list", "read", "look up", "schedule", "book",
            "order", "translate", "convert",
        )
        val complexKeywords = listOf(
            "analyze", "compare", "draft", "write", "explain", "suggest",
            "recommend", "review", "create", "design", "edit", "improve",
            "optimize",
        )
        val advancedKeywords = listOf(
            "research", "evaluate", "tradeoffs", "tradeoff", "strategy",
            "plan", "deep dive", "pros and cons", "investigate",
            "synthesize", "comprehensive",
        )

        var simpleHits = 0
        var standardHits = 0
        var complexHits = 0
        var advancedHits = 0

        for (kw in simpleKeywords) { if (lowerQuery.contains(kw)) simpleHits++ }
        for (kw in standardKeywords) { if (lowerQuery.contains(kw)) standardHits++ }
        for (kw in complexKeywords) { if (lowerQuery.contains(kw)) complexHits++ }
        for (kw in advancedKeywords) { if (lowerQuery.contains(kw)) advancedHits++ }

        val total = (simpleHits + standardHits + complexHits + advancedHits).coerceAtLeast(1)
        scores[QueryComplexity.SIMPLE] = scores.getValue(QueryComplexity.SIMPLE) + (simpleHits.toDouble() / total) * weight
        scores[QueryComplexity.STANDARD] = scores.getValue(QueryComplexity.STANDARD) + (standardHits.toDouble() / total) * weight
        scores[QueryComplexity.COMPLEX] = scores.getValue(QueryComplexity.COMPLEX) + (complexHits.toDouble() / total) * weight
        scores[QueryComplexity.ADVANCED] = scores.getValue(QueryComplexity.ADVANCED) + (advancedHits.toDouble() / total) * weight
    }

    private fun applyLengthSignal(
        query: String,
        scores: MutableMap<QueryComplexity, Double>,
        weight: Double,
    ) {
        val wordCount = query.trim().split("\\s+".toRegex()).size
        when {
            wordCount < 5 -> scores[QueryComplexity.SIMPLE] = scores.getValue(QueryComplexity.SIMPLE) + weight
            wordCount < 15 -> scores[QueryComplexity.STANDARD] = scores.getValue(QueryComplexity.STANDARD) + weight
            wordCount < 40 -> scores[QueryComplexity.COMPLEX] = scores.getValue(QueryComplexity.COMPLEX) + weight
            else -> scores[QueryComplexity.ADVANCED] = scores.getValue(QueryComplexity.ADVANCED) + weight
        }
    }

    private fun applyConversationDepthSignal(
        messageCount: Int,
        scores: MutableMap<QueryComplexity, Double>,
        weight: Double,
    ) {
        when {
            messageCount <= 2 -> scores[QueryComplexity.SIMPLE] = scores.getValue(QueryComplexity.SIMPLE) + weight
            messageCount <= 5 -> scores[QueryComplexity.STANDARD] = scores.getValue(QueryComplexity.STANDARD) + weight
            else -> scores[QueryComplexity.COMPLEX] = scores.getValue(QueryComplexity.COMPLEX) + weight
        }
    }

    private fun applyAttachmentSignal(
        hasAttachment: Boolean,
        scores: MutableMap<QueryComplexity, Double>,
        weight: Double,
    ) {
        if (hasAttachment) {
            scores[QueryComplexity.STANDARD] = scores.getValue(QueryComplexity.STANDARD) + weight
        } else {
            scores[QueryComplexity.SIMPLE] = scores.getValue(QueryComplexity.SIMPLE) + weight
        }
    }

    private fun applyToolCountSignal(
        lowerQuery: String,
        scores: MutableMap<QueryComplexity, Double>,
        weight: Double,
    ) {
        val singleToolKeywords = listOf(
            "calendar", "reminder", "location", "weather", "timer", "alarm",
        )
        val multiActionKeywords = listOf(
            "and then", "also", "after that", "next", "followed by",
            "schedule", "send", "check", "book",
        )
        val researchKeywords = listOf(
            "research", "analyze", "investigate", "compare", "evaluate",
            "comprehensive", "deep dive", "synthesize",
        )

        var singleToolHits = 0
        var multiActionHits = 0
        var researchHits = 0

        for (kw in singleToolKeywords) { if (lowerQuery.contains(kw)) singleToolHits++ }
        for (kw in multiActionKeywords) { if (lowerQuery.contains(kw)) multiActionHits++ }
        for (kw in researchKeywords) { if (lowerQuery.contains(kw)) researchHits++ }

        when {
            researchHits >= 2 -> scores[QueryComplexity.ADVANCED] = scores.getValue(QueryComplexity.ADVANCED) + weight
            researchHits == 1 || multiActionHits >= 2 -> scores[QueryComplexity.COMPLEX] = scores.getValue(QueryComplexity.COMPLEX) + weight
            multiActionHits == 1 || singleToolHits >= 2 -> scores[QueryComplexity.STANDARD] = scores.getValue(QueryComplexity.STANDARD) + weight
            singleToolHits == 1 -> scores[QueryComplexity.SIMPLE] = scores.getValue(QueryComplexity.SIMPLE) + weight
            else -> scores[QueryComplexity.STANDARD] = scores.getValue(QueryComplexity.STANDARD) + weight
        }
    }
}
