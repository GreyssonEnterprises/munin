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
@testable import PocketAgent

// MARK: - CrystallizationEngineTests

final class CrystallizationEngineTests: XCTestCase {

    // MARK: - CrystalizedTopic Model Tests

    func testCrystalizedTopicCodable() throws {
        let topic = CrystalizedTopic(
            id: "test-id",
            title: "Work Life",
            content: "User works at Red Hat.",
            version: 2,
            lastSynthesized: 1700000000,
            relatedMemoryIds: ["m1", "m2"],
            relatedEntityIds: ["e1"],
            metadata: ["model": "gpt-4"]
        )

        let data = try JSONEncoder().encode(topic)
        let decoded = try JSONDecoder().decode(CrystalizedTopic.self, from: data)

        XCTAssertEqual(decoded.id, topic.id)
        XCTAssertEqual(decoded.title, topic.title)
        XCTAssertEqual(decoded.content, topic.content)
        XCTAssertEqual(decoded.version, topic.version)
        XCTAssertEqual(decoded.lastSynthesized, topic.lastSynthesized)
        XCTAssertEqual(decoded.relatedMemoryIds, topic.relatedMemoryIds)
        XCTAssertEqual(decoded.relatedEntityIds, topic.relatedEntityIds)
        XCTAssertEqual(decoded.metadata, topic.metadata)
    }

    func testVersionStartsAtOne() {
        let topic = CrystalizedTopic(title: "Test", content: "Content")
        XCTAssertEqual(topic.version, 1)
    }

    func testLastSynthesizedDate() {
        let epoch: Int64 = 1700000000
        let topic = CrystalizedTopic(
            title: "Test",
            content: "Content",
            lastSynthesized: epoch
        )
        XCTAssertEqual(
            topic.lastSynthesizedDate,
            Date(timeIntervalSince1970: TimeInterval(epoch))
        )
    }

    func testDefaultIdIsUUID() {
        let topic = CrystalizedTopic(title: "T", content: "C")
        XCTAssertFalse(topic.id.isEmpty)
        XCTAssertNotNil(UUID(uuidString: topic.id))
    }

    // MARK: - CrystallizationConfig Tests

    func testConfigDefaults() {
        let config = CrystallizationConfig()
        XCTAssertFalse(config.isEnabled)
        XCTAssertEqual(config.autoThreshold, 20)
        XCTAssertEqual(config.minClusterSize, 2)
        XCTAssertEqual(config.titleMatchThreshold, 0.75)
    }

    func testConfigPersistence() {
        var config = CrystallizationConfig()
        config.isEnabled = true
        config.autoThreshold = 10
        config.save()

        let loaded = CrystallizationConfig.load()
        XCTAssertTrue(loaded.isEnabled)
        XCTAssertEqual(loaded.autoThreshold, 10)

        // Clean up.
        var reset = CrystallizationConfig()
        reset.save()
    }

    // MARK: - Title Matching Tests

    func testTitleSimilarityMatching() {
        // Use the service's levenshtein similarity indirectly through MockCrystallizationEngine.
        // Direct test of similarity function — replicate the algorithm for validation.
        let similarity = computeSimilarity("Work Life", "Work Context")
        XCTAssertGreaterThan(similarity, 0.5)

        let highSimilarity = computeSimilarity("Work Life", "Work Life")
        XCTAssertEqual(highSimilarity, 1.0)

        let lowSimilarity = computeSimilarity("Work Life", "Health Habits")
        XCTAssertLessThan(lowSimilarity, 0.75)
    }

    // MARK: - Helpers

    private func computeSimilarity(_ s1: String, _ s2: String) -> Double {
        let a = Array(s1.lowercased())
        let b = Array(s2.lowercased())
        let n = a.count
        let m = b.count
        guard n > 0 || m > 0 else { return 1.0 }
        guard n > 0 && m > 0 else { return 0.0 }

        var prev = [Int](0...m)
        var curr = [Int](repeating: 0, count: m + 1)

        for i in 1...n {
            curr[0] = i
            for j in 1...m {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                curr[j] = Swift.min(curr[j - 1] + 1, prev[j] + 1, prev[j - 1] + cost)
            }
            swap(&prev, &curr)
        }
        return 1.0 - (Double(prev[m]) / Double(max(n, m)))
    }
}
