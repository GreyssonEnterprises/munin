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

final class ModelPricingTests: XCTestCase {

    // MARK: - Known models

    func testOpenAIGPT4oPricing() {
        XCTAssertEqual(ModelPricing.inputCostPer1K(modelId: "gpt-4o"),  0.005,  accuracy: 0.00001)
        XCTAssertEqual(ModelPricing.outputCostPer1K(modelId: "gpt-4o"), 0.015,  accuracy: 0.00001)
    }

    func testOpenAIGPT4oMiniPricing() {
        XCTAssertEqual(ModelPricing.inputCostPer1K(modelId: "gpt-4o-mini"),  0.00015, accuracy: 0.000001)
        XCTAssertEqual(ModelPricing.outputCostPer1K(modelId: "gpt-4o-mini"), 0.0006,  accuracy: 0.000001)
    }

    func testAnthropicClaudeSonnetPricing() {
        let modelId = "claude-sonnet-4-20250514"
        XCTAssertEqual(ModelPricing.inputCostPer1K(modelId: modelId),  0.003,  accuracy: 0.00001)
        XCTAssertEqual(ModelPricing.outputCostPer1K(modelId: modelId), 0.015,  accuracy: 0.00001)
    }

    func testAnthropicClaudeHaikuPricing() {
        let modelId = "claude-haiku-3-5-20241022"
        XCTAssertEqual(ModelPricing.inputCostPer1K(modelId: modelId),  0.0008,  accuracy: 0.00001)
        XCTAssertEqual(ModelPricing.outputCostPer1K(modelId: modelId), 0.004,   accuracy: 0.00001)
    }

    // MARK: - Fallback for unknown models

    func testUnknownModelFallsBackToGPT4oPricing() {
        let modelId = "some-future-model-xyz"
        XCTAssertEqual(ModelPricing.inputCostPer1K(modelId: modelId),  0.005,  accuracy: 0.00001)
        XCTAssertEqual(ModelPricing.outputCostPer1K(modelId: modelId), 0.015,  accuracy: 0.00001)
    }

    // MARK: - isKnownModel

    func testIsKnownModelTrueForGPT4o() {
        XCTAssertTrue(ModelPricing.isKnownModel("gpt-4o"))
    }

    func testIsKnownModelFalseForUnknown() {
        XCTAssertFalse(ModelPricing.isKnownModel("unknown-model-xyz"))
    }

    // MARK: - estimateCost

    func testEstimateCostZeroTokens() {
        let cost = ModelPricing.estimateCost(modelId: "gpt-4o", tokensIn: 0, tokensOut: 0)
        XCTAssertEqual(cost, 0.0, accuracy: 0.000001)
    }

    func testEstimateCost1KTokensEach() {
        // gpt-4o: $0.005/1K in, $0.015/1K out
        let cost = ModelPricing.estimateCost(modelId: "gpt-4o", tokensIn: 1000, tokensOut: 1000)
        XCTAssertEqual(cost, 0.005 + 0.015, accuracy: 0.000001)
    }

    func testEstimateCostSmallTokenCount() {
        // 100 tokens in + 50 tokens out with gpt-4o
        let cost = ModelPricing.estimateCost(modelId: "gpt-4o", tokensIn: 100, tokensOut: 50)
        let expected = (100.0 / 1000.0) * 0.005 + (50.0 / 1000.0) * 0.015
        XCTAssertEqual(cost, expected, accuracy: 0.000001)
    }

    func testEstimateCostMiniModelCheaper() {
        let costGPT4o = ModelPricing.estimateCost(modelId: "gpt-4o", tokensIn: 1000, tokensOut: 1000)
        let costMini  = ModelPricing.estimateCost(modelId: "gpt-4o-mini", tokensIn: 1000, tokensOut: 1000)
        XCTAssertLessThan(costMini, costGPT4o)
    }

    func testEstimateCostHaikuCheaperThanOpus() {
        let tokensIn = 5000
        let tokensOut = 2000
        let haiku = ModelPricing.estimateCost(modelId: "claude-haiku-3-5-20241022", tokensIn: tokensIn, tokensOut: tokensOut)
        let opus  = ModelPricing.estimateCost(modelId: "claude-opus-4-20250514",    tokensIn: tokensIn, tokensOut: tokensOut)
        XCTAssertLessThan(haiku, opus)
    }

    // MARK: - knownModels

    func testKnownModelsIsNonEmpty() {
        XCTAssertFalse(ModelPricing.knownModels.isEmpty)
    }

    func testKnownModelsContainsGPT4o() {
        XCTAssertTrue(ModelPricing.knownModels.contains("gpt-4o"))
    }

    func testKnownModelsContainsClaudeSonnet() {
        XCTAssertTrue(ModelPricing.knownModels.contains("claude-sonnet-4-20250514"))
    }

    // MARK: - UserDefaults override

    func testUserDefaultsOverrideApplied() throws {
        let modelId = "test-override-model"
        let key = ModelPricing.userDefaultsKey(for: modelId)
        defer { UserDefaults.standard.removeObject(forKey: key) }

        let overrideData = try JSONSerialization.data(withJSONObject: ["in": 0.001, "out": 0.002])
        UserDefaults.standard.set(overrideData, forKey: key)

        XCTAssertEqual(ModelPricing.inputCostPer1K(modelId: modelId),  0.001, accuracy: 0.0000001)
        XCTAssertEqual(ModelPricing.outputCostPer1K(modelId: modelId), 0.002, accuracy: 0.0000001)
    }

    func testUserDefaultsOverrideDoesNotAffectOtherModels() throws {
        let key = ModelPricing.userDefaultsKey(for: "custom-override")
        defer { UserDefaults.standard.removeObject(forKey: key) }
        let overrideData = try JSONSerialization.data(withJSONObject: ["in": 0.001, "out": 0.002])
        UserDefaults.standard.set(overrideData, forKey: key)

        // gpt-4o should still use its built-in pricing
        XCTAssertEqual(ModelPricing.inputCostPer1K(modelId: "gpt-4o"), 0.005, accuracy: 0.00001)
    }
}
