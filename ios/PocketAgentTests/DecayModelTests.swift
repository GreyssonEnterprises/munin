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

// MARK: - DecayModelTests

final class DecayModelTests: XCTestCase {

    // MARK: - DecayConfig Defaults

    func testDecayConfigDefaultLambdaIsThreeHundredths() {
        XCTAssertEqual(DecayConfig.default.lambda, 0.03, accuracy: 0.0001)
    }

    func testDecayConfigDefaultTypeWeightsContainAllTypes() {
        let weights = DecayConfig.default.typeWeights
        for type in MemoryType.allCases {
            XCTAssertNotNil(weights[type], "Missing weight for type: \(type.rawValue)")
        }
    }

    func testDecayConfigDefaultPreferenceWeightIs1Point2() {
        XCTAssertEqual(DecayConfig.default.typeWeights[.preference] ?? 0, 1.2, accuracy: 0.001)
    }

    func testDecayConfigDefaultRelationshipWeightIs1Point1() {
        XCTAssertEqual(DecayConfig.default.typeWeights[.relationship] ?? 0, 1.1, accuracy: 0.001)
    }

    func testDecayConfigDefaultCommitmentWeightIs1Point1() {
        XCTAssertEqual(DecayConfig.default.typeWeights[.commitment] ?? 0, 1.1, accuracy: 0.001)
    }

    func testDecayConfigDefaultGeneralWeightIs1Point0() {
        XCTAssertEqual(DecayConfig.default.typeWeights[.general] ?? 0, 1.0, accuracy: 0.001)
    }

    func testDecayConfigDefaultPersonalWeightIs1Point0() {
        XCTAssertEqual(DecayConfig.default.typeWeights[.personal] ?? 0, 1.0, accuracy: 0.001)
    }

    func testDecayConfigDefaultTechnicalWeightIs1Point0() {
        XCTAssertEqual(DecayConfig.default.typeWeights[.technical] ?? 0, 1.0, accuracy: 0.001)
    }

    // MARK: - DecayConfig Custom

    func testDecayConfigCustomLambdaIsStored() {
        let config = DecayConfig(lambda: 0.1)
        XCTAssertEqual(config.lambda, 0.1, accuracy: 0.0001)
    }

    func testDecayConfigCustomTypeWeightsMergeWithDefaults() {
        // Override only preference; all others should keep default values.
        let config = DecayConfig(typeWeights: [.preference: 2.0])
        XCTAssertEqual(config.typeWeights[.preference] ?? 0, 2.0, accuracy: 0.001)
        // Unchanged types should retain default values.
        XCTAssertEqual(config.typeWeights[.general] ?? 0, 1.0, accuracy: 0.001)
        XCTAssertEqual(config.typeWeights[.technical] ?? 0, 1.0, accuracy: 0.001)
    }

    func testDecayConfigEmptyTypeWeightsUsesAllDefaults() {
        let config = DecayConfig(lambda: 0.05, typeWeights: [:])
        // When no overrides provided, all default weights must be present.
        XCTAssertEqual(config.typeWeights.count, MemoryType.allCases.count)
    }

    // MARK: - Vault Bypass

    func testVaultMemoryBypassesDecayReturnsRawImportance() {
        let memory = Memory(
            content:     "Critical fact",
            accessCount: 1,
            importance:  0.75,
            isVault:     true
        )
        // Vault memories must return raw importance regardless of age or count.
        XCTAssertEqual(memory.effectiveRelevance(), 0.75, accuracy: 0.001)
    }

    func testVaultMemoryWithZeroAccessCountStillBypassesDecay() {
        let memory = Memory(
            content:     "Vaulted zero access",
            accessCount: 0,
            importance:  0.5,
            isVault:     true
        )
        // Decay formula with accessCount=0 would yield 0, but vault bypasses entirely.
        XCTAssertEqual(memory.effectiveRelevance(), 0.5, accuracy: 0.001)
    }

    func testVaultMemoryWithOldLastAccessedStillBypassesDecay() {
        let veryOld = Int64(Date().timeIntervalSince1970) - (365 * 86400) // 1 year ago
        let memory = Memory(
            content:      "Very old vault memory",
            lastAccessed: veryOld,
            accessCount:  1,
            importance:   1.0,
            isVault:      true
        )
        XCTAssertEqual(memory.effectiveRelevance(), 1.0, accuracy: 0.001)
    }

    // MARK: - Fresh Memory

    func testFreshMemoryWithAccessCountOneHasHighRelevance() {
        // Memory accessed right now with importance 1.0 and accessCount 1.
        // Formula: 1.0 × e^(-0.03×0) × log2(2) × 1.0 = 1.0 × 1.0 × 1.0 × 1.0 = 1.0
        let now = Int64(Date().timeIntervalSince1970)
        let memory = Memory(
            content:      "Just accessed",
            lastAccessed: now,
            accessCount:  1,
            importance:   1.0,
            isVault:      false
        )
        XCTAssertEqual(memory.effectiveRelevance(), 1.0, accuracy: 0.1)
    }

    func testFreshMemoryRelevanceScalesWithImportance() {
        let now = Int64(Date().timeIntervalSince1970)
        let high = Memory(content: "High", lastAccessed: now, accessCount: 1, importance: 1.0)
        let low  = Memory(content: "Low",  lastAccessed: now, accessCount: 1, importance: 0.5)

        XCTAssertGreaterThan(high.effectiveRelevance(), low.effectiveRelevance())
    }

    // MARK: - Decay Over Time

    func testDecayOverTwentyThreeDaysApproximatesHalfLife() {
        // At λ=0.03, half-life ≈ ln(2)/0.03 ≈ 23.1 days.
        // Formula: 1.0 × e^(-0.03 × 23) × log2(2) × 1.0
        //        = e^(-0.69) ≈ 0.502
        let twentyThreeDaysAgo = Int64(Date().timeIntervalSince1970) - (23 * 86_400)
        let memory = Memory(
            content:      "23-day-old fact",
            lastAccessed: twentyThreeDaysAgo,
            accessCount:  1,
            importance:   1.0,
            isVault:      false
        )
        let relevance = memory.effectiveRelevance()
        XCTAssertEqual(relevance, 0.502, accuracy: 0.05)
    }

    func testDecayAtSeventySevenDaysHeavyDecay() {
        // At λ=0.03, 77 days: e^(-0.03×77) ≈ e^(-2.31) ≈ 0.099 — ~90% decay.
        let seventySevenDaysAgo = Int64(Date().timeIntervalSince1970) - (77 * 86_400)
        let memory = Memory(
            content:      "77-day-old fact",
            lastAccessed: seventySevenDaysAgo,
            accessCount:  1,
            importance:   1.0,
            isVault:      false
        )
        let relevance = memory.effectiveRelevance()
        XCTAssertLessThan(relevance, 0.15)
        XCTAssertGreaterThan(relevance, 0.05)
    }

    func testOlderMemoryHasLowerRelevanceThanNewerMemory() {
        let now         = Int64(Date().timeIntervalSince1970)
        let tenDaysAgo  = now - (10  * 86_400)
        let thirtyDaysAgo = now - (30 * 86_400)

        let newer = Memory(content: "Newer", lastAccessed: tenDaysAgo,   accessCount: 1, importance: 1.0)
        let older = Memory(content: "Older", lastAccessed: thirtyDaysAgo, accessCount: 1, importance: 1.0)

        XCTAssertGreaterThan(newer.effectiveRelevance(), older.effectiveRelevance())
    }

    // MARK: - Access Count Boost

    func testHigherAccessCountGivesHigherScore() {
        let now = Int64(Date().timeIntervalSince1970)
        let low  = Memory(content: "Low access",  lastAccessed: now, accessCount: 1,  importance: 1.0)
        let high = Memory(content: "High access", lastAccessed: now, accessCount: 10, importance: 1.0)

        XCTAssertGreaterThan(high.effectiveRelevance(), low.effectiveRelevance())
    }

    func testAccessCountBoostUsesLog2() {
        // log2(accessCount + 1) is the boost factor.
        // accessCount=3 → log2(4) = 2.0
        // accessCount=1 → log2(2) = 1.0
        // At day 0, ratio should be 2.0
        let now = Int64(Date().timeIntervalSince1970)
        let count3 = Memory(content: "x", lastAccessed: now, accessCount: 3, importance: 1.0)
        let count1 = Memory(content: "x", lastAccessed: now, accessCount: 1, importance: 1.0)

        let ratio = count3.effectiveRelevance() / count1.effectiveRelevance()
        XCTAssertEqual(ratio, 2.0, accuracy: 0.1)
    }

    // MARK: - Zero Access Count

    func testZeroAccessCountGivesZeroRelevance() {
        // log2(0 + 1) = log2(1) = 0 → relevance = 0
        let now = Int64(Date().timeIntervalSince1970)
        let memory = Memory(
            content:      "Never accessed",
            lastAccessed: now,
            accessCount:  0,
            importance:   1.0,
            isVault:      false
        )
        XCTAssertEqual(memory.effectiveRelevance(), 0.0, accuracy: 0.001)
    }

    // MARK: - Type Weights

    func testPreferenceTypeScoreshigherThanGeneralTypeAllElseEqual() {
        let now = Int64(Date().timeIntervalSince1970)
        let general    = Memory(type: .general,    content: "G", lastAccessed: now, accessCount: 1, importance: 1.0)
        let preference = Memory(type: .preference, content: "P", lastAccessed: now, accessCount: 1, importance: 1.0)

        XCTAssertGreaterThan(preference.effectiveRelevance(), general.effectiveRelevance())
    }

    func testRelationshipTypeScoreshigherThanGeneralTypeAllElseEqual() {
        let now = Int64(Date().timeIntervalSince1970)
        let general      = Memory(type: .general,      content: "G", lastAccessed: now, accessCount: 1, importance: 1.0)
        let relationship = Memory(type: .relationship, content: "R", lastAccessed: now, accessCount: 1, importance: 1.0)

        XCTAssertGreaterThan(relationship.effectiveRelevance(), general.effectiveRelevance())
    }

    func testTypeWeightRatioMatchesConfig() {
        // preference weight = 1.2, general weight = 1.0 → ratio must be 1.2
        let now = Int64(Date().timeIntervalSince1970)
        let general    = Memory(type: .general,    content: "G", lastAccessed: now, accessCount: 1, importance: 1.0)
        let preference = Memory(type: .preference, content: "P", lastAccessed: now, accessCount: 1, importance: 1.0)

        let ratio = preference.effectiveRelevance() / general.effectiveRelevance()
        XCTAssertEqual(ratio, 1.2, accuracy: 0.01)
    }

    // MARK: - Custom Lambda

    func testFasterDecayLambdaReducesRelevanceMoreQuickly() {
        let tenDaysAgo = Int64(Date().timeIntervalSince1970) - (10 * 86_400)
        let memory = Memory(
            content:      "Test lambda",
            lastAccessed: tenDaysAgo,
            accessCount:  1,
            importance:   1.0
        )

        let slowDecay = DecayConfig(lambda: 0.01)
        let fastDecay = DecayConfig(lambda: 0.1)

        XCTAssertGreaterThan(
            memory.effectiveRelevance(config: slowDecay),
            memory.effectiveRelevance(config: fastDecay)
        )
    }

    func testZeroLambdaNoDecayOverTime() {
        // λ=0 means e^0 = 1.0 regardless of age.
        let hundredDaysAgo = Int64(Date().timeIntervalSince1970) - (100 * 86_400)
        let memory = Memory(
            content:      "No decay",
            lastAccessed: hundredDaysAgo,
            accessCount:  1,
            importance:   1.0
        )
        let noDecayConfig = DecayConfig(lambda: 0.0)
        // typeWeight=1.0, log2(2)=1.0, e^0=1.0 → relevance == importance
        XCTAssertEqual(memory.effectiveRelevance(config: noDecayConfig), 1.0, accuracy: 0.001)
    }

    // MARK: - Edge Cases

    func testImportanceZeroAlwaysGivesZeroRelevance() {
        let now = Int64(Date().timeIntervalSince1970)
        let memory = Memory(
            content:      "Zero importance",
            lastAccessed: now,
            accessCount:  100,
            importance:   0.0
        )
        XCTAssertEqual(memory.effectiveRelevance(), 0.0, accuracy: 0.001)
    }

    func testMaxImportanceWithHighAccessCountGivesHighScore() {
        let now = Int64(Date().timeIntervalSince1970)
        let memory = Memory(
            type:         .preference,   // weight = 1.2
            content:      "High value memory",
            lastAccessed: now,
            accessCount:  15,   // log2(16) = 4.0
            importance:   1.0
        )
        // 1.0 × e^0 × 4.0 × 1.2 = 4.8
        let relevance = memory.effectiveRelevance()
        XCTAssertEqual(relevance, 4.8, accuracy: 0.1)
    }
}
