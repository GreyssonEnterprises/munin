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

// MARK: - ContactResult

/// A flat, Sendable representation of a contact suitable for tool output.
struct ContactResult: Sendable {
    let identifier: String
    let givenName: String
    let familyName: String
    let organization: String?
    let jobTitle: String?
    let phones: [(label: String, value: String)]
    let emails: [(label: String, value: String)]
    let addresses: [(label: String, value: String)]
    let birthday: String?
    let note: String?
    let urls: [(label: String, value: String)]
    let hasImage: Bool

    var fullName: String {
        let parts = [givenName, familyName].filter { !$0.isEmpty }
        if parts.isEmpty { return organization ?? identifier }
        return parts.joined(separator: " ")
    }
}

// MARK: - ContactStoreProviding Protocol

/// Abstraction over CNContactStore for testability.
///
/// The real implementation uses CNContactStore + CNContact fetch requests.
/// Tests inject `MockContactStore` with canned data.
protocol ContactStoreProviding: Sendable {
    /// Searches contacts matching any of the provided criteria (OR logic).
    func search(
        name: String?,
        email: String?,
        phone: String?,
        organization: String?,
        limit: Int
    ) async throws -> [ContactResult]

    /// Fetches a single contact by its CNContact identifier.
    func get(identifier: String) async throws -> ContactResult?

    /// Returns a paginated list of all contacts.
    func list(offset: Int, limit: Int) async throws -> (contacts: [ContactResult], total: Int)
}

// MARK: - StubContactStore

/// Stub contact store with three sample contacts for simulator testing.
///
/// Replace with a real CNContactStore-backed implementation for production.
final class StubContactStore: ContactStoreProviding, @unchecked Sendable {

    private let sampleContacts: [ContactResult] = [
        ContactResult(
            identifier: "stub-001",
            givenName: "Tim",
            familyName: "Cook",
            organization: "Apple Inc.",
            jobTitle: "CEO",
            phones: [("mobile", "+1 (408) 555-0100")],
            emails: [("work", "tcook@apple.com")],
            addresses: [("work", "One Apple Park Way, Cupertino, CA 95014")],
            birthday: "1960-11-01",
            note: nil,
            urls: [("homepage", "https://www.apple.com")],
            hasImage: false
        ),
        ContactResult(
            identifier: "stub-002",
            givenName: "Craig",
            familyName: "Federighi",
            organization: "Apple Inc.",
            jobTitle: "SVP Software Engineering",
            phones: [("mobile", "+1 (408) 555-0101")],
            emails: [("work", "craig@apple.com")],
            addresses: [],
            birthday: nil,
            note: "Hair Force One",
            urls: [],
            hasImage: false
        ),
        ContactResult(
            identifier: "stub-003",
            givenName: "Jony",
            familyName: "Ive",
            organization: "LoveFrom",
            jobTitle: "Founder",
            phones: [],
            emails: [("work", "jony@lovefrom.com")],
            addresses: [],
            birthday: nil,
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
        let results = sampleContacts.filter { contact in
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
        sampleContacts.first { $0.identifier == identifier }
    }

    func list(offset: Int, limit: Int) async throws -> (contacts: [ContactResult], total: Int) {
        let total = sampleContacts.count
        let slice = Array(sampleContacts.dropFirst(offset).prefix(limit))
        return (contacts: slice, total: total)
    }
}
