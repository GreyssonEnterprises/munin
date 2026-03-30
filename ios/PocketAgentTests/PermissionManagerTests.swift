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

import XCTest
import GRDB
@testable import PocketAgent

// MARK: - Configurable test bridge

/// A test double for SystemPermissionBridge with configurable status and request responses.
struct MockSystemPermissionBridge: Sendable {
    let statusResponse: PermissionStatus
    let requestResponse: PermissionStatus

    init(status: PermissionStatus = .allowed, request: PermissionStatus = .allowed) {
        self.statusResponse = status
        self.requestResponse = request
    }

    func systemStatus(for capability: DeviceCapability) -> PermissionStatus {
        statusResponse
    }

    func requestSystemPermission(for capability: DeviceCapability) async -> PermissionStatus {
        requestResponse
    }
}

// MARK: - Tests

final class PermissionManagerTests: XCTestCase {

    private var dbQueue: DatabaseQueue!
    private var permissionStore: PermissionStore!
    private var auditStore: AuditStore!

    override func setUp() async throws {
        try await super.setUp()
        dbQueue = try TestHelpers.makeDatabase()
        permissionStore = PermissionStore(dbQueue: dbQueue)
        auditStore = AuditStore(dbQueue: dbQueue)
    }

    override func tearDown() async throws {
        permissionStore = nil
        auditStore = nil
        dbQueue = nil
        try await super.tearDown()
    }

    // MARK: - Helpers

    private func makeManager(
        systemStatus: PermissionStatus = .allowed,
        systemRequest: PermissionStatus = .allowed,
        confirmationAnswer: Bool = true
    ) -> PermissionManager {
        // PermissionManager takes SystemPermissionBridge directly, so we build a real one
        // configured via its default (stubbed) behaviour. For fine-grained control we use
        // the closure-based helper below.
        let manager = PermissionManager(
            permissionStore: permissionStore,
            auditStore: auditStore,
            systemBridge: SystemPermissionBridge()
        )
        // Wire in a synchronous confirmation handler.
        Task { await manager.setConfirmationHandler { _ in confirmationAnswer } }
        return manager
    }

    // MARK: - Always Allow

    func testAlwaysAllowGrantsAccessWithSystemPermission() async throws {
        let manager = PermissionManager(
            permissionStore: permissionStore,
            auditStore: auditStore,
            systemBridge: SystemPermissionBridge()
        )
        await manager.setPreference(.calendar, preference: .alwaysAllow)

        let status = await manager.requestAccess(.calendar, toolName: "CalTool", conversationId: nil)
        XCTAssertEqual(status, .allowed)
    }

    // MARK: - Always Deny

    func testAlwaysDenyDeniesAccess() async throws {
        let manager = PermissionManager(
            permissionStore: permissionStore,
            auditStore: auditStore,
            systemBridge: SystemPermissionBridge()
        )
        await manager.setPreference(.contacts, preference: .alwaysDeny)

        let status = await manager.requestAccess(.contacts, toolName: "ContactTool", conversationId: nil)
        XCTAssertEqual(status, .denied)
    }

    func testAlwaysDenyLogsAuditEntry() async throws {
        let manager = PermissionManager(
            permissionStore: permissionStore,
            auditStore: auditStore,
            systemBridge: SystemPermissionBridge()
        )
        await manager.setPreference(.camera, preference: .alwaysDeny)
        _ = await manager.requestAccess(.camera, toolName: "CamTool", conversationId: "conv-1")

        let now = Int64(Date().timeIntervalSince1970)
        let entries = try await auditStore.fetchRange(from: now - 60, to: now + 60)
        // Filter to camera entries from this request
        let camEntries = entries.filter { $0.capability == DeviceCapability.camera.rawValue && $0.action == "denied" }
        XCTAssertFalse(camEntries.isEmpty)
    }

    // MARK: - Ask Each Time

    func testAskEachTimeCallsConfirmationHandlerAndAllows() async throws {
        let manager = PermissionManager(
            permissionStore: permissionStore,
            auditStore: auditStore,
            systemBridge: SystemPermissionBridge()
        )
        await manager.setConfirmationHandler { _ in true }

        let status = await manager.requestAccess(.location, toolName: "LocTool", conversationId: nil)
        XCTAssertEqual(status, .allowed)
    }

    func testAskEachTimeCallsConfirmationHandlerAndDenies() async throws {
        let manager = PermissionManager(
            permissionStore: permissionStore,
            auditStore: auditStore,
            systemBridge: SystemPermissionBridge()
        )
        await manager.setConfirmationHandler { _ in false }

        let status = await manager.requestAccess(.notifications, toolName: "NotifTool", conversationId: nil)
        XCTAssertEqual(status, .denied)
    }

    // MARK: - Approval Count

    func testApprovalCountIncrements() async throws {
        let manager = PermissionManager(
            permissionStore: permissionStore,
            auditStore: auditStore,
            systemBridge: SystemPermissionBridge()
        )
        await manager.setConfirmationHandler { _ in true }

        _ = await manager.requestAccess(.reminders, toolName: "ReminderTool", conversationId: nil)
        _ = await manager.requestAccess(.reminders, toolName: "ReminderTool", conversationId: nil)
        _ = await manager.requestAccess(.reminders, toolName: "ReminderTool", conversationId: nil)

        let record = try await permissionStore.fetchByCapability(.reminders)
        XCTAssertEqual(record?.approvalCount, 3)
    }

    func testApprovalCountDoesNotIncrementOnDeny() async throws {
        let manager = PermissionManager(
            permissionStore: permissionStore,
            auditStore: auditStore,
            systemBridge: SystemPermissionBridge()
        )
        await manager.setConfirmationHandler { _ in false }

        _ = await manager.requestAccess(.photos, toolName: "PhotoTool", conversationId: nil)
        _ = await manager.requestAccess(.photos, toolName: "PhotoTool", conversationId: nil)

        let record = try await permissionStore.fetchByCapability(.photos)
        XCTAssertEqual(record?.approvalCount ?? 0, 0)
    }

    // MARK: - Audit Entry

    func testAuditEntryCreatedOnAllow() async throws {
        let manager = PermissionManager(
            permissionStore: permissionStore,
            auditStore: auditStore,
            systemBridge: SystemPermissionBridge()
        )
        await manager.setConfirmationHandler { _ in true }

        _ = await manager.requestAccess(.calendar, toolName: "CalTool", conversationId: "conv-42")

        let now = Int64(Date().timeIntervalSince1970)
        let entries = try await auditStore.fetchRange(from: now - 60, to: now + 60)
        let match = entries.first { $0.capability == DeviceCapability.calendar.rawValue && $0.action == "allowed" }
        XCTAssertNotNil(match)
        XCTAssertEqual(match?.toolName, "CalTool")
        XCTAssertEqual(match?.conversationId, "conv-42")
    }

    func testAuditEntryCreatedOnDeny() async throws {
        let manager = PermissionManager(
            permissionStore: permissionStore,
            auditStore: auditStore,
            systemBridge: SystemPermissionBridge()
        )
        await manager.setConfirmationHandler { _ in false }

        _ = await manager.requestAccess(.contacts, toolName: "ContactTool", conversationId: nil)

        let now = Int64(Date().timeIntervalSince1970)
        let entries = try await auditStore.fetchRange(from: now - 60, to: now + 60)
        let match = entries.first { $0.capability == DeviceCapability.contacts.rawValue && $0.action == "denied" }
        XCTAssertNotNil(match)
    }

    // MARK: - setPreference

    func testSetPreferenceCreatesRecordWhenMissing() async throws {
        let manager = PermissionManager(
            permissionStore: permissionStore,
            auditStore: auditStore,
            systemBridge: SystemPermissionBridge()
        )
        await manager.setPreference(.camera, preference: .alwaysDeny)

        let record = try await permissionStore.fetchByCapability(.camera)
        XCTAssertEqual(record?.inAppPreference, .alwaysDeny)
    }

    func testSetPreferenceUpdatesExistingRecord() async throws {
        let manager = PermissionManager(
            permissionStore: permissionStore,
            auditStore: auditStore,
            systemBridge: SystemPermissionBridge()
        )
        await manager.setPreference(.location, preference: .askEachTime)
        await manager.setPreference(.location, preference: .alwaysAllow)

        let record = try await permissionStore.fetchByCapability(.location)
        XCTAssertEqual(record?.inAppPreference, .alwaysAllow)
    }
}

// MARK: - PermissionManager actor extension for tests

extension PermissionManager {
    /// Helper to set the confirmation handler from async test context.
    func setConfirmationHandler(_ handler: @escaping @Sendable (DeviceCapability) async -> Bool) {
        confirmationHandler = handler
    }
}
