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

/// Persisted in-app permission preference for a device capability.
struct PermissionRecord: Codable, FetchableRecord, PersistableRecord, Sendable {
    static let databaseTableName = "permissions"

    var id: String
    var capability: String
    var inAppPreference: InAppPreference
    var approvalCount: Int
    var lastRequestedAt: Int64
    var createdAt: Int64
    var updatedAt: Int64

    init(
        id: String = UUID().uuidString,
        capability: DeviceCapability,
        inAppPreference: InAppPreference = .askEachTime,
        approvalCount: Int = 0,
        lastRequestedAt: Int64 = Int64(Date().timeIntervalSince1970),
        createdAt: Int64 = Int64(Date().timeIntervalSince1970),
        updatedAt: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.id = id
        self.capability = capability.rawValue
        self.inAppPreference = inAppPreference
        self.approvalCount = approvalCount
        self.lastRequestedAt = lastRequestedAt
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, capability
        case inAppPreference = "in_app_preference"
        case approvalCount = "approval_count"
        case lastRequestedAt = "last_requested_at"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}
