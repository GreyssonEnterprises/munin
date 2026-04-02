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

/// A single entry in the permission audit log.
struct AuditEntry: Codable, FetchableRecord, PersistableRecord, Sendable {
    static let databaseTableName = "audit_log"

    var id: String
    var capability: String
    var toolName: String
    var action: String  // "allowed", "denied", "system_denied"
    var detail: String?
    var conversationId: String?
    var createdAt: Int64

    init(
        id: String = UUID().uuidString,
        capability: DeviceCapability,
        toolName: String,
        action: String,
        detail: String? = nil,
        conversationId: String? = nil,
        createdAt: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.id = id
        self.capability = capability.rawValue
        self.toolName = toolName
        self.action = action
        self.detail = detail
        self.conversationId = conversationId
        self.createdAt = createdAt
    }

    enum CodingKeys: String, CodingKey {
        case id, capability, action, detail
        case toolName = "tool_name"
        case conversationId = "conversation_id"
        case createdAt = "created_at"
    }
}
