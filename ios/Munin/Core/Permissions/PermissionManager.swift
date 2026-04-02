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
import os

/// Centralized permission management for all device capabilities.
///
/// Acts as the single gate between tool requests and device access.
/// All permission decisions — in-app preference checks, system permission
/// requests, user confirmations, and audit logging — flow through here.
actor PermissionManager {
    private let permissionStore: PermissionStore
    private let auditStore: AuditStore
    private let systemBridge: SystemPermissionBridge

    /// Called to present a confirmation sheet. Injected by AppState.
    var confirmationHandler: (@Sendable (DeviceCapability) async -> Bool)?

    /// Approval count threshold before the "Always Allow" option appears.
    let confirmationThreshold: Int = 3

    init(
        permissionStore: PermissionStore,
        auditStore: AuditStore,
        systemBridge: SystemPermissionBridge
    ) {
        self.permissionStore = permissionStore
        self.auditStore = auditStore
        self.systemBridge = systemBridge
    }

    /// Main entry point for tools requesting device access.
    ///
    /// Returns `.allowed` only when both the system and the user grant access.
    func requestAccess(
        _ capability: DeviceCapability,
        toolName: String,
        conversationId: String?
    ) async -> PermissionStatus {
        Log.agent.info("Permission request: \(capability.rawValue, privacy: .public) for \(toolName, privacy: .public)")

        // Load or create a permission record for this capability.
        let record: PermissionRecord
        if let existing = try? await permissionStore.fetchByCapability(capability) {
            record = existing
        } else {
            let new = PermissionRecord(capability: capability)
            try? await permissionStore.upsert(new)
            record = new
        }

        switch record.inAppPreference {
        case .alwaysDeny:
            await logAudit(capability: capability, toolName: toolName, action: "denied",
                           detail: "In-app preference: always deny", conversationId: conversationId)
            return .denied

        case .alwaysAllow:
            let systemStatus = await systemBridge.systemStatus(for: capability)
            if systemStatus == .allowed {
                await logAudit(capability: capability, toolName: toolName, action: "allowed",
                               detail: "In-app preference: always allow", conversationId: conversationId)
                return .allowed
            }
            let requested = await systemBridge.requestSystemPermission(for: capability)
            let action = requested == .allowed ? "allowed" : "system_denied"
            await logAudit(capability: capability, toolName: toolName, action: action,
                           conversationId: conversationId)
            return requested

        case .askEachTime:
            let systemStatus = await systemBridge.systemStatus(for: capability)
            if systemStatus == .denied || systemStatus == .restricted {
                await logAudit(capability: capability, toolName: toolName, action: "system_denied",
                               detail: "System permission denied", conversationId: conversationId)
                return .denied
            }
            if systemStatus == .notDetermined {
                let requested = await systemBridge.requestSystemPermission(for: capability)
                if requested != .allowed {
                    await logAudit(capability: capability, toolName: toolName, action: "system_denied",
                                   conversationId: conversationId)
                    return .denied
                }
            }
            let userApproved = await confirmationHandler?(capability) ?? false
            if userApproved {
                var updated = record
                updated.approvalCount += 1
                updated.lastRequestedAt = Int64(Date().timeIntervalSince1970)
                updated.updatedAt = Int64(Date().timeIntervalSince1970)
                try? await permissionStore.upsert(updated)
                await logAudit(capability: capability, toolName: toolName, action: "allowed",
                               conversationId: conversationId)
                return .allowed
            } else {
                await logAudit(capability: capability, toolName: toolName, action: "denied",
                               detail: "User denied in-app", conversationId: conversationId)
                return .denied
            }
        }
    }

    /// Sets the user's in-app preference for a capability.
    func setPreference(_ capability: DeviceCapability, preference: InAppPreference) async {
        if var record = try? await permissionStore.fetchByCapability(capability) {
            record.inAppPreference = preference
            record.updatedAt = Int64(Date().timeIntervalSince1970)
            try? await permissionStore.upsert(record)
        } else {
            var record = PermissionRecord(capability: capability)
            record.inAppPreference = preference
            try? await permissionStore.upsert(record)
        }
    }

    // MARK: - Private

    private func logAudit(
        capability: DeviceCapability,
        toolName: String,
        action: String,
        detail: String? = nil,
        conversationId: String?
    ) async {
        let entry = AuditEntry(
            capability: capability,
            toolName: toolName,
            action: action,
            detail: detail,
            conversationId: conversationId
        )
        try? await auditStore.create(entry)
    }
}
