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
import Foundation
@testable import PocketAgent

// MARK: - MemoryModelTests

final class MemoryModelTests: XCTestCase {

    // MARK: - MemoryType

    func testMemoryTypeAllCasesHasEightTypes() {
        XCTAssertEqual(MemoryType.allCases.count, 9)
    }

    func testMemoryTypeAllCasesContainsExpectedValues() {
        let expected: Set<MemoryType> = [
            .personal, .preference, .relationship, .event,
            .procedure, .commitment, .technical, .general, .personality
        ]
        XCTAssertEqual(Set(MemoryType.allCases), expected)
    }

    func testMemoryTypeRawValues() {
        XCTAssertEqual(MemoryType.personal.rawValue,     "personal")
        XCTAssertEqual(MemoryType.preference.rawValue,   "preference")
        XCTAssertEqual(MemoryType.relationship.rawValue, "relationship")
        XCTAssertEqual(MemoryType.event.rawValue,        "event")
        XCTAssertEqual(MemoryType.procedure.rawValue,    "procedure")
        XCTAssertEqual(MemoryType.commitment.rawValue,   "commitment")
        XCTAssertEqual(MemoryType.technical.rawValue,    "technical")
        XCTAssertEqual(MemoryType.general.rawValue,      "general")
    }

    func testMemoryTypeRoundTripsRawValue() {
        for type in MemoryType.allCases {
            XCTAssertEqual(MemoryType(rawValue: type.rawValue), type,
                           "Round-trip failed for \(type.rawValue)")
        }
    }

    func testMemoryTypeIscodableViaJSON() throws {
        let encoded = try JSONEncoder().encode(MemoryType.preference)
        let decoded = try JSONDecoder().decode(MemoryType.self, from: encoded)
        XCTAssertEqual(decoded, .preference)
    }

    // MARK: - Memory Initialisation

    func testMemoryInitWithDefaultsUsesGeneralType() {
        let memory = Memory(content: "Test fact")
        XCTAssertEqual(memory.type, .general)
    }

    func testMemoryInitWithDefaultsImportanceIsHalf() {
        let memory = Memory(content: "Test fact")
        XCTAssertEqual(memory.importance, 0.5)
    }

    func testMemoryInitWithDefaultsIsVaultIsFalse() {
        let memory = Memory(content: "Test fact")
        XCTAssertFalse(memory.isVault)
    }

    func testMemoryInitWithDefaultsAccessCountIsZero() {
        let memory = Memory(content: "Test fact")
        XCTAssertEqual(memory.accessCount, 0)
    }

    func testMemoryInitWithDefaultsEmbeddingBlobIsNil() {
        let memory = Memory(content: "Test fact")
        XCTAssertNil(memory.embeddingBlob)
    }

    func testMemoryInitWithDefaultsMetadataIsNil() {
        let memory = Memory(content: "Test fact")
        XCTAssertNil(memory.metadata)
    }

    func testMemoryInitWithDefaultsSourceConversationIdIsNil() {
        let memory = Memory(content: "Test fact")
        XCTAssertNil(memory.sourceConversationId)
    }

    func testMemoryInitWithDefaultsSourceMessageIdIsNil() {
        let memory = Memory(content: "Test fact")
        XCTAssertNil(memory.sourceMessageId)
    }

    func testMemoryInitWithDefaultsGeneratesUUID() {
        let a = Memory(content: "A")
        let b = Memory(content: "B")
        XCTAssertNotEqual(a.id, b.id)
    }

    func testMemoryInitWithAllFields() {
        let fixedId   = "test-uuid-123"
        let fixedTime = Int64(1_700_000_000)
        let blob      = Data([0x01, 0x02, 0x03])

        let memory = Memory(
            id:                     fixedId,
            type:                   .preference,
            content:                "User prefers dark mode",
            sourceConversationId:   "conv-1",
            sourceMessageId:        "msg-1",
            createdAt:              fixedTime,
            lastAccessed:           fixedTime + 100,
            accessCount:            5,
            importance:             0.9,
            isVault:                true,
            embeddingBlob:          blob,
            metadata:               "{\"key\":\"value\"}"
        )

        XCTAssertEqual(memory.id,                   fixedId)
        XCTAssertEqual(memory.type,                 .preference)
        XCTAssertEqual(memory.content,              "User prefers dark mode")
        XCTAssertEqual(memory.sourceConversationId, "conv-1")
        XCTAssertEqual(memory.sourceMessageId,      "msg-1")
        XCTAssertEqual(memory.createdAt,            fixedTime)
        XCTAssertEqual(memory.lastAccessed,         fixedTime + 100)
        XCTAssertEqual(memory.accessCount,          5)
        XCTAssertEqual(memory.importance,           0.9)
        XCTAssertTrue(memory.isVault)
        XCTAssertEqual(memory.embeddingBlob,        blob)
        XCTAssertEqual(memory.metadata,             "{\"key\":\"value\"}")
    }

    // MARK: - Computed Date Properties

    func testCreatedDateMatchesTimestamp() {
        let timestamp = Int64(1_700_000_000)
        let memory = Memory(content: "Test", createdAt: timestamp)
        XCTAssertEqual(memory.createdDate.timeIntervalSince1970, Double(timestamp), accuracy: 1.0)
    }

    func testLastAccessedDateMatchesTimestamp() {
        let timestamp = Int64(1_700_000_000)
        let memory = Memory(content: "Test", lastAccessed: timestamp)
        XCTAssertEqual(memory.lastAccessedDate.timeIntervalSince1970, Double(timestamp), accuracy: 1.0)
    }

    // MARK: - CodingKeys (JSON round-trip)

    func testMemoryCodingKeysUseSnakeCaseForDatabaseColumns() throws {
        let memory = Memory(
            id:                     "id-1",
            type:                   .technical,
            content:                "Swift 6 concurrency",
            sourceConversationId:   "conv-42",
            sourceMessageId:        "msg-99",
            createdAt:              1_700_000_000,
            lastAccessed:           1_700_001_000,
            accessCount:            3,
            importance:             0.7,
            isVault:                false,
            embeddingBlob:          Data?.none,
            metadata:               String?.none
        )

        let data = try JSONEncoder().encode(memory)
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])

        // Verify snake_case keys are present
        XCTAssertNotNil(json["source_conversation_id"], "source_conversation_id key missing")
        XCTAssertNotNil(json["source_message_id"],      "source_message_id key missing")
        XCTAssertNotNil(json["created_at"],             "created_at key missing")
        XCTAssertNotNil(json["last_accessed"],          "last_accessed key missing")
        XCTAssertNotNil(json["access_count"],           "access_count key missing")
        XCTAssertNotNil(json["is_vault"],               "is_vault key missing")

        // Verify camelCase keys are NOT present
        XCTAssertNil(json["sourceConversationId"], "camelCase key should not appear")
        XCTAssertNil(json["sourceMessageId"],      "camelCase key should not appear")
        XCTAssertNil(json["createdAt"],            "camelCase key should not appear")
        XCTAssertNil(json["lastAccessed"],         "camelCase key should not appear")
        XCTAssertNil(json["accessCount"],          "camelCase key should not appear")
        XCTAssertNil(json["isVault"],              "camelCase key should not appear")
    }

    func testMemoryJSONRoundTrip() throws {
        let original = Memory(
            id:           "round-trip-id",
            type:         .commitment,
            content:      "Ship Phase 3 by Q4",
            accessCount:  7,
            importance:   0.95,
            isVault:      true
        )

        let data    = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(Memory.self, from: data)

        XCTAssertEqual(decoded.id,          original.id)
        XCTAssertEqual(decoded.type,        original.type)
        XCTAssertEqual(decoded.content,     original.content)
        XCTAssertEqual(decoded.accessCount, original.accessCount)
        XCTAssertEqual(decoded.importance,  original.importance)
        XCTAssertEqual(decoded.isVault,     original.isVault)
    }

    // MARK: - Sendable (structural check)

    func testMemoryIsSendable() {
        // Sendable conformance is implicit on Struct with Sendable-conforming stored properties.
        // This test passes a Memory across a task boundary to confirm the compiler accepts it.
        let memory = Memory(content: "Sendable test")
        let exp = expectation(description: "task completes")
        Task {
            let _ = memory.content // access from a different task context
            exp.fulfill()
        }
        wait(for: [exp], timeout: 1.0)
    }
}
