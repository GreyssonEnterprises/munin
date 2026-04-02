// Copyright 2026 Munin Contributors
// SPDX-License-Identifier: Apache-2.0
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import Foundation
import GRDB

// MARK: - UsageRecord

/// A single API call's token usage and estimated cost.
///
/// Persisted in the `usage_records` table (migration v8).
/// One record is written after each completed streaming turn.
struct UsageRecord: Codable, FetchableRecord, PersistableRecord, Sendable {
    static let databaseTableName = "usage_records"

    /// Unique identifier (UUID string).
    var id: String
    /// The conversation this usage belongs to.
    var conversationId: String
    /// The model that was called (e.g. "gpt-4o", "claude-sonnet-4-20250514").
    var modelId: String
    /// Number of prompt/input tokens consumed.
    var tokensIn: Int
    /// Number of completion/output tokens generated.
    var tokensOut: Int
    /// Estimated cost in USD based on ``ModelPricing``.
    var estimatedCost: Double
    /// Unix epoch seconds when this record was created.
    var createdAt: Int64

    init(
        id: String = UUID().uuidString,
        conversationId: String,
        modelId: String,
        tokensIn: Int,
        tokensOut: Int,
        estimatedCost: Double,
        createdAt: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.id = id
        self.conversationId = conversationId
        self.modelId = modelId
        self.tokensIn = tokensIn
        self.tokensOut = tokensOut
        self.estimatedCost = estimatedCost
        self.createdAt = createdAt
    }

    enum CodingKeys: String, CodingKey {
        case id
        case conversationId = "conversation_id"
        case modelId        = "model_id"
        case tokensIn       = "tokens_in"
        case tokensOut      = "tokens_out"
        case estimatedCost  = "estimated_cost"
        case createdAt      = "created_at"
    }
}
