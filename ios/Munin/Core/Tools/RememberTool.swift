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

// MARK: - RememberTool

/// A tool that allows the LLM to explicitly save a memory to long-term storage.
///
/// The agent should invoke this when the user explicitly asks it to remember
/// something, or when it learns critical information that warrants persistence.
struct RememberTool: AgentTool {
    let name = "remember"
    let description = "Save an important fact about the user to long-term memory. Use this when the user explicitly asks you to remember something, or when you learn critical information."
    let parametersSchema = """
    {
        "type": "object",
        "properties": {
            "content": {
                "type": "string",
                "description": "The fact to remember, stated clearly and concisely"
            },
            "type": {
                "type": "string",
                "enum": ["personal", "preference", "relationship", "event", "procedure", "commitment", "technical", "general"],
                "description": "The category of this memory"
            },
            "importance": {
                "type": "number",
                "description": "How important this is to remember (0.0 to 1.0)",
                "minimum": 0.0,
                "maximum": 1.0
            },
            "vault": {
                "type": "boolean",
                "description": "Set to true for critical health, safety, or security information that should never be forgotten"
            }
        },
        "required": ["content"]
    }
    """

    private let memoryStore: MemoryStore

    init(memoryStore: MemoryStore) {
        self.memoryStore = memoryStore
    }

    // MARK: - AgentTool

    func execute(arguments: String) async throws -> String {
        guard
            let data = arguments.data(using: .utf8),
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let content = json["content"] as? String,
            !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            return #"{"error": "Missing required 'content' parameter"}"#
        }

        let typeString = json["type"] as? String ?? "general"
        let memoryType = MemoryType(rawValue: typeString) ?? .general
        let importance = (json["importance"] as? Double).map { max(0.0, min(1.0, $0)) } ?? 0.5
        let isVault = json["vault"] as? Bool ?? false

        // Vault memories are treated as high-importance by definition.
        let finalImportance = isVault ? max(importance, 0.9) : importance

        let memory = Memory(
            type: memoryType,
            content: content,
            importance: finalImportance,
            isVault: isVault
        )

        do {
            try await memoryStore.create(memory)
            Log.memory.info("RememberTool: saved memory \(memory.id, privacy: .public)")

            if isVault {
                return """
                {"status": "saved", "id": "\(memory.id)", "type": "\(memoryType.rawValue)", "importance": \(finalImportance), "vault": true}
                """
            } else {
                return """
                {"status": "saved", "id": "\(memory.id)", "type": "\(memoryType.rawValue)", "importance": \(finalImportance)}
                """
            }
        } catch {
            Log.memory.error("RememberTool: failed to save: \(error)")
            return "{\"error\": \"Failed to save memory: \(error.localizedDescription)\"}"
        }
    }
}
