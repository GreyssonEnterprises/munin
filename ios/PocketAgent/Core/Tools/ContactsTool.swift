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

// MARK: - ContactsTool

/// Agent tool for searching and reading the device contacts database.
///
/// All access is gated through `PermissionManager`. Output is formatted
/// with emoji labels for easy LLM reading. Never throws — errors are
/// returned as descriptive strings.
struct ContactsTool: AgentTool {
    let name = "contacts"
    let description = "Search and read device contacts. Operations: search (by name/email/phone/org), get (by id), list (paginated)."
    let parametersSchema = """
    {
      "type": "object",
      "properties": {
        "operation": {
          "type": "string",
          "enum": ["search", "get", "list"],
          "description": "The contacts operation to perform"
        },
        "name": {
          "type": "string",
          "description": "Name to search for (search operation)"
        },
        "email": {
          "type": "string",
          "description": "Email address to search for (search operation)"
        },
        "phone": {
          "type": "string",
          "description": "Phone number to search for (search operation)"
        },
        "organization": {
          "type": "string",
          "description": "Organization name to search for (search operation)"
        },
        "max": {
          "type": "integer",
          "description": "Maximum results to return for search (1-50, default 10)"
        },
        "contact_id": {
          "type": "string",
          "description": "Contact identifier for get operation"
        },
        "offset": {
          "type": "integer",
          "description": "Pagination offset for list operation (default 0)"
        },
        "limit": {
          "type": "integer",
          "description": "Page size for list operation (1-50, default 20)"
        }
      },
      "required": ["operation"]
    }
    """

    private let permissionManager: PermissionManager
    private let contactStore: any ContactStoreProviding

    init(
        permissionManager: PermissionManager,
        contactStore: any ContactStoreProviding = StubContactStore()
    ) {
        self.permissionManager = permissionManager
        self.contactStore = contactStore
    }

    // MARK: - Execute

    func execute(arguments: String) async throws -> String {
        guard let data = arguments.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return "Error: Invalid JSON arguments."
        }

        guard let operation = json["operation"] as? String else {
            return "Error: Missing required 'operation' parameter. Use 'search', 'get', or 'list'."
        }

        let status = await permissionManager.requestAccess(.contacts, toolName: name, conversationId: nil)
        guard status == .allowed else {
            return "Contacts access denied. Please enable in Settings > Privacy & Security > Contacts."
        }

        Log.tools.info("ContactsTool: executing operation '\(operation, privacy: .public)'")

        switch operation {
        case "search":
            return await handleSearch(json)
        case "get":
            return await handleGet(json)
        case "list":
            return await handleList(json)
        default:
            return "Error: Unknown operation '\(operation)'. Use 'search', 'get', or 'list'."
        }
    }

    // MARK: - Operations

    private func handleSearch(_ json: [String: Any]) async -> String {
        let name = json["name"] as? String
        let email = json["email"] as? String
        let phone = json["phone"] as? String
        let organization = json["organization"] as? String

        // Require at least one search criterion
        let hasCriteria = [name, email, phone, organization].contains { ($0 ?? "").trimmingCharacters(in: .whitespaces).isEmpty == false }
        guard hasCriteria else {
            return "Error: 'search' requires at least one of: name, email, phone, organization."
        }

        let rawMax = json["max"] as? Int ?? 10
        let max = min(max(1, rawMax), 50)

        do {
            let results = try await contactStore.search(
                name: name,
                email: email,
                phone: phone,
                organization: organization,
                limit: max
            )

            if results.isEmpty {
                return "No contacts found matching your search criteria."
            }

            let header = "Found \(results.count) contact\(results.count == 1 ? "" : "s"):"
            let formatted = results.map { formatContactSummary($0) }.joined(separator: "\n\n")
            return "\(header)\n\n\(formatted)"
        } catch {
            Log.tools.error("ContactsTool: search failed: \(error.localizedDescription, privacy: .public)")
            return "Error: Contact search failed — \(error.localizedDescription)"
        }
    }

    private func handleGet(_ json: [String: Any]) async -> String {
        guard let contactId = json["contact_id"] as? String, !contactId.isEmpty else {
            return "Error: 'get' requires a non-empty 'contact_id' string."
        }

        do {
            guard let contact = try await contactStore.get(identifier: contactId) else {
                return "No contact found with id '\(contactId)'."
            }
            return formatContactDetail(contact)
        } catch {
            Log.tools.error("ContactsTool: get failed: \(error.localizedDescription, privacy: .public)")
            return "Error: Could not fetch contact — \(error.localizedDescription)"
        }
    }

    private func handleList(_ json: [String: Any]) async -> String {
        let rawOffset = json["offset"] as? Int ?? 0
        let rawLimit = json["limit"] as? Int ?? 20
        let offset = max(0, rawOffset)
        let limit = min(max(1, rawLimit), 50)

        do {
            let (contacts, total) = try await contactStore.list(offset: offset, limit: limit)

            if contacts.isEmpty {
                return offset == 0 ? "No contacts found on this device." : "No more contacts (offset \(offset) exceeds total \(total))."
            }

            let end = offset + contacts.count
            let header = "Contacts \(offset + 1)–\(end) of \(total):"
            let formatted = contacts.map { formatContactSummary($0) }.joined(separator: "\n\n")
            return "\(header)\n\n\(formatted)"
        } catch {
            Log.tools.error("ContactsTool: list failed: \(error.localizedDescription, privacy: .public)")
            return "Error: Could not list contacts — \(error.localizedDescription)"
        }
    }

    // MARK: - Formatting

    private func formatContactSummary(_ c: ContactResult) -> String {
        var lines: [String] = ["👤 \(c.fullName)"]
        if let org = c.organization, !org.isEmpty {
            lines.append("🏢 \(org)")
        }
        if let phone = c.phones.first {
            lines.append("📱 \(phone.value)")
        }
        if let email = c.emails.first {
            lines.append("✉️ \(email.value)")
        }
        lines.append("🆔 \(c.identifier)")
        return lines.joined(separator: "\n")
    }

    private func formatContactDetail(_ c: ContactResult) -> String {
        var lines: [String] = ["👤 \(c.fullName)"]

        if let org = c.organization, !org.isEmpty { lines.append("🏢 \(org)") }
        if let title = c.jobTitle, !title.isEmpty { lines.append("💼 \(title)") }

        for phone in c.phones {
            lines.append("📱 [\(phone.label)] \(phone.value)")
        }
        for email in c.emails {
            lines.append("✉️ [\(email.label)] \(email.value)")
        }
        for address in c.addresses {
            lines.append("🏠 [\(address.label)] \(address.value)")
        }
        for url in c.urls {
            lines.append("🌐 [\(url.label)] \(url.value)")
        }
        if let birthday = c.birthday { lines.append("🎂 \(birthday)") }
        if let note = c.note, !note.isEmpty { lines.append("📝 \(note)") }
        if c.hasImage { lines.append("🖼️ Has photo") }
        lines.append("🆔 \(c.identifier)")

        return lines.joined(separator: "\n")
    }
}
