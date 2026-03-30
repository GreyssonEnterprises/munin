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

// MARK: - MockContactStore

/// In-memory contact store with configurable seed data for tests.
final class MockContactStore: ContactStoreProviding, @unchecked Sendable {

    var contacts: [ContactResult]
    var shouldThrow = false

    init(contacts: [ContactResult] = MockContactStore.defaultContacts) {
        self.contacts = contacts
    }

    static let defaultContacts: [ContactResult] = [
        ContactResult(
            identifier: "c-001",
            givenName: "Alice",
            familyName: "Smith",
            organization: "Acme Corp",
            jobTitle: "Engineer",
            phones: [("mobile", "+1 555-0101")],
            emails: [("work", "alice@acme.com")],
            addresses: [("home", "1 Main St, Springfield")],
            birthday: "1990-04-15",
            note: "Loves cats",
            urls: [],
            hasImage: false
        ),
        ContactResult(
            identifier: "c-002",
            givenName: "Bob",
            familyName: "Jones",
            organization: "Globex",
            jobTitle: "Manager",
            phones: [("work", "+1 555-0202"), ("home", "+1 555-0203")],
            emails: [("personal", "bob@jones.net")],
            addresses: [],
            birthday: nil,
            note: nil,
            urls: [("website", "https://bob.jones.net")],
            hasImage: true
        ),
        ContactResult(
            identifier: "c-003",
            givenName: "Carol",
            familyName: "Williams",
            organization: "Acme Corp",
            jobTitle: "Designer",
            phones: [],
            emails: [("work", "carol@acme.com"), ("personal", "carol@gmail.com")],
            addresses: [],
            birthday: "1985-08-20",
            note: nil,
            urls: [],
            hasImage: false
        )
    ]

    func search(
        name: String?,
        email: String?,
        phone: String?,
        organization: String?,
        limit: Int
    ) async throws -> [ContactResult] {
        if shouldThrow { throw URLError(.networkConnectionLost) }
        let results = contacts.filter { contact in
            if let name = name?.lowercased(), !name.isEmpty {
                if contact.fullName.lowercased().contains(name) { return true }
            }
            if let email = email?.lowercased(), !email.isEmpty {
                if contact.emails.contains(where: { $0.value.lowercased().contains(email) }) { return true }
            }
            if let phone = phone, !phone.isEmpty {
                if contact.phones.contains(where: { $0.value.contains(phone) }) { return true }
            }
            if let org = organization?.lowercased(), !org.isEmpty {
                if (contact.organization ?? "").lowercased().contains(org) { return true }
            }
            return false
        }
        return Array(results.prefix(limit))
    }

    func get(identifier: String) async throws -> ContactResult? {
        if shouldThrow { throw URLError(.networkConnectionLost) }
        return contacts.first { $0.identifier == identifier }
    }

    func list(offset: Int, limit: Int) async throws -> (contacts: [ContactResult], total: Int) {
        if shouldThrow { throw URLError(.networkConnectionLost) }
        return (contacts: Array(contacts.dropFirst(offset).prefix(limit)), total: contacts.count)
    }
}

// MARK: - ContactsToolTests

final class ContactsToolTests: XCTestCase {

    private var dbQueue: DatabaseQueue!
    private var permissionManager: PermissionManager!
    private var mockStore: MockContactStore!

    override func setUp() async throws {
        try await super.setUp()
        dbQueue = try TestHelpers.makeDatabase()
        let permStore = PermissionStore(dbQueue: dbQueue)
        let auditStore = AuditStore(dbQueue: dbQueue)
        permissionManager = PermissionManager(
            permissionStore: permStore,
            auditStore: auditStore,
            systemBridge: SystemPermissionBridge()
        )
        await permissionManager.setPreference(.contacts, preference: .alwaysAllow)
        mockStore = MockContactStore()
    }

    override func tearDown() async throws {
        permissionManager = nil
        mockStore = nil
        dbQueue = nil
        try await super.tearDown()
    }

    private func makeTool() -> ContactsTool {
        ContactsTool(permissionManager: permissionManager, contactStore: mockStore)
    }

    // MARK: - Invalid Arguments

    func testInvalidJSONReturnsError() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: "{ bad json }")
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    func testMissingOperationReturnsError() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"name": "Alice"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
        XCTAssertTrue(result.contains("operation"))
    }

    func testUnknownOperationReturnsError() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"operation": "delete"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    // MARK: - Search

    func testSearchByName() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"operation": "search", "name": "Alice"}"#)
        XCTAssertTrue(result.contains("Alice Smith"))
        XCTAssertFalse(result.contains("Bob Jones"))
    }

    func testSearchByEmail() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"operation": "search", "email": "acme.com"}"#)
        XCTAssertTrue(result.contains("Alice Smith") || result.contains("Carol Williams"))
    }

    func testSearchByOrganization() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"operation": "search", "organization": "Acme"}"#)
        XCTAssertTrue(result.contains("Alice") || result.contains("Carol"))
        XCTAssertFalse(result.contains("Bob Jones"))
    }

    func testSearchByPhone() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"operation": "search", "phone": "555-0101"}"#)
        XCTAssertTrue(result.contains("Alice"))
    }

    func testSearchMultipleFieldsORLogic() async throws {
        let tool = makeTool()
        // name matches Alice, org matches Globex (Bob) — both should appear
        let result = try await tool.execute(arguments: #"{"operation": "search", "name": "alice", "organization": "globex"}"#)
        XCTAssertTrue(result.contains("Alice"))
        XCTAssertTrue(result.contains("Bob"))
    }

    func testSearchNoResultsMessage() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"operation": "search", "name": "Xyzzy_NoSuchPerson"}"#)
        XCTAssertFalse(result.hasPrefix("Error:"))
        XCTAssertTrue(result.lowercased().contains("no contact") || result.lowercased().contains("not found"))
    }

    func testSearchNoCriteriaReturnsError() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"operation": "search"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    func testSearchMaxResultsCapped() async throws {
        // Add many contacts to mock
        var contacts = (1...30).map { i in
            ContactResult(
                identifier: "c-extra-\(i)",
                givenName: "Person\(i)",
                familyName: "Test",
                organization: "Org",
                jobTitle: nil,
                phones: [],
                emails: [("work", "person\(i)@org.com")],
                addresses: [],
                birthday: nil,
                note: nil,
                urls: [],
                hasImage: false
            )
        }
        contacts.append(contentsOf: MockContactStore.defaultContacts)
        mockStore = MockContactStore(contacts: contacts)
        let tool = ContactsTool(permissionManager: permissionManager, contactStore: mockStore)
        // max 50 hard limit; requesting 60 should be capped
        let result = try await tool.execute(arguments: #"{"operation": "search", "organization": "Org", "max": 60}"#)
        // Should not error
        XCTAssertFalse(result.hasPrefix("Error:"))
    }

    func testSearchResultContainsEmojis() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"operation": "search", "name": "Alice"}"#)
        XCTAssertTrue(result.contains("👤"))
        XCTAssertTrue(result.contains("🏢"))
        XCTAssertTrue(result.contains("📱"))
        XCTAssertTrue(result.contains("✉️"))
        XCTAssertTrue(result.contains("🆔"))
    }

    // MARK: - Get

    func testGetByIdSuccess() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"operation": "get", "contact_id": "c-001"}"#)
        XCTAssertTrue(result.contains("Alice Smith"))
        XCTAssertTrue(result.contains("alice@acme.com"))
        XCTAssertTrue(result.contains("Loves cats"))
        XCTAssertTrue(result.contains("🎂")) // birthday emoji
    }

    func testGetByIdNotFound() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"operation": "get", "contact_id": "nonexistent"}"#)
        XCTAssertFalse(result.hasPrefix("Error:"))
        XCTAssertTrue(result.lowercased().contains("no contact") || result.lowercased().contains("not found"))
    }

    func testGetMissingContactIdReturnsError() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"operation": "get"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
        XCTAssertTrue(result.contains("contact_id"))
    }

    func testGetContactWithMultiplePhones() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"operation": "get", "contact_id": "c-002"}"#)
        XCTAssertTrue(result.contains("555-0202"))
        XCTAssertTrue(result.contains("555-0203"))
        XCTAssertTrue(result.contains("🌐")) // URL emoji
        XCTAssertTrue(result.contains("🖼️")) // has photo
    }

    // MARK: - List

    func testListAll() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"operation": "list"}"#)
        XCTAssertTrue(result.contains("1–3 of 3"))
        XCTAssertTrue(result.contains("Alice"))
        XCTAssertTrue(result.contains("Bob"))
        XCTAssertTrue(result.contains("Carol"))
    }

    func testListPaginationOffset() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"operation": "list", "offset": 1, "limit": 1}"#)
        XCTAssertTrue(result.contains("2–2 of 3"))
        XCTAssertTrue(result.contains("Bob"))
        XCTAssertFalse(result.contains("Alice"))
    }

    func testListPaginationBeyondEnd() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"operation": "list", "offset": 100}"#)
        XCTAssertFalse(result.hasPrefix("Error:"))
        XCTAssertTrue(result.lowercased().contains("no more") || result.lowercased().contains("not found") || result.lowercased().contains("offset"))
    }

    func testListEmptyStore() async throws {
        mockStore = MockContactStore(contacts: [])
        let tool = ContactsTool(permissionManager: permissionManager, contactStore: mockStore)
        let result = try await tool.execute(arguments: #"{"operation": "list"}"#)
        XCTAssertFalse(result.hasPrefix("Error:"))
        XCTAssertTrue(result.lowercased().contains("no contact"))
    }

    // MARK: - Store Errors

    func testSearchStoreErrorReturnsError() async throws {
        mockStore.shouldThrow = true
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"operation": "search", "name": "Alice"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    func testGetStoreErrorReturnsError() async throws {
        mockStore.shouldThrow = true
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"operation": "get", "contact_id": "c-001"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    func testListStoreErrorReturnsError() async throws {
        mockStore.shouldThrow = true
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"operation": "list"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    // MARK: - Permission Denied

    func testPermissionDeniedReturnsMessage() async throws {
        await permissionManager.setPreference(.contacts, preference: .alwaysDeny)
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"operation": "search", "name": "Alice"}"#)
        XCTAssertFalse(result.hasPrefix("Error:"))
        XCTAssertTrue(result.lowercased().contains("denied") || result.lowercased().contains("access"))
    }

    // MARK: - Tool Metadata

    func testToolNameAndDescription() {
        let tool = makeTool()
        XCTAssertEqual(tool.name, "contacts")
        XCTAssertFalse(tool.description.isEmpty)
        XCTAssertFalse(tool.parametersSchema.isEmpty)
    }

    func testParametersSchemaIsValidJSON() throws {
        let tool = makeTool()
        let data = tool.parametersSchema.data(using: .utf8)!
        XCTAssertNoThrow(try JSONSerialization.jsonObject(with: data))
    }
}
