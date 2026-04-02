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

// MARK: - ModelPricing

/// Static per-model pricing table for estimating API costs.
///
/// Prices are in USD per 1,000 tokens and sourced from published provider rate cards.
/// Unknown models fall back to a conservative estimate (GPT-4o pricing).
///
/// Custom prices can be overridden via `UserDefaults` using the key
/// `"modelPricing_<modelId>"` with a JSON object `{"in": 0.005, "out": 0.015}`.
struct ModelPricing: Sendable {

    // MARK: - Price Table

    /// Known pricing entries keyed by model ID.
    private static let builtIn: [String: (inputPer1K: Double, outputPer1K: Double)] = [
        // OpenAI
        "gpt-4o":                      (0.0025, 0.01),
        "gpt-4o-mini":                 (0.00015, 0.0006),
        "gpt-4-turbo":                 (0.01,   0.03),
        "gpt-3.5-turbo":               (0.0005, 0.0015),
        // Anthropic
        "claude-opus-4-20250514":      (0.015,  0.075),
        "claude-sonnet-4-20250514":    (0.003,  0.015),
        "claude-haiku-3-5-20241022":   (0.0008, 0.004),
        "claude-3-opus-20240229":      (0.015,  0.075),
        "claude-3-sonnet-20240229":    (0.003,  0.015),
        "claude-3-haiku-20240307":     (0.00025, 0.00125),
        // Google Gemini
        "gemini-3.1-pro":              (0.00125, 0.005),
        "gemini-3.1-flash":            (0.00015, 0.0006),
        "gemini-2.5-pro":              (0.00125, 0.005),
        "gemini-2.5-flash":            (0.00015, 0.0006),
    ]

    /// Conservative fallback when the model is not in the built-in table.
    private static let fallback: (inputPer1K: Double, outputPer1K: Double) = (0.005, 0.015) // ~$5/$15 per M

    // MARK: - UserDefaults override key

    static func userDefaultsKey(for modelId: String) -> String {
        "modelPricing_\(modelId)"
    }

    // MARK: - Public API

    /// Returns the input price per 1,000 tokens for the given model.
    static func inputCostPer1K(modelId: String) -> Double {
        if let custom = customPricing(for: modelId) { return custom.inputPer1K }
        return builtIn[modelId]?.inputPer1K ?? fallback.inputPer1K
    }

    /// Returns the output price per 1,000 tokens for the given model.
    static func outputCostPer1K(modelId: String) -> Double {
        if let custom = customPricing(for: modelId) { return custom.outputPer1K }
        return builtIn[modelId]?.outputPer1K ?? fallback.outputPer1K
    }

    /// Estimates the total cost in USD for a given number of input and output tokens.
    static func estimateCost(modelId: String, tokensIn: Int, tokensOut: Int) -> Double {
        let inputCost  = (Double(tokensIn)  / 1000.0) * inputCostPer1K(modelId: modelId)
        let outputCost = (Double(tokensOut) / 1000.0) * outputCostPer1K(modelId: modelId)
        return inputCost + outputCost
    }

    /// Returns `true` if the model ID has an entry in the built-in pricing table.
    static func isKnownModel(_ modelId: String) -> Bool {
        builtIn[modelId] != nil
    }

    /// All known model IDs from the built-in table.
    static var knownModels: [String] { Array(builtIn.keys).sorted() }

    // MARK: - Internal

    private static func customPricing(for modelId: String) -> (inputPer1K: Double, outputPer1K: Double)? {
        let key = userDefaultsKey(for: modelId)
        guard let data = UserDefaults.standard.data(forKey: key),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Double],
              let inPrice = dict["in"], let outPrice = dict["out"]
        else { return nil }
        return (inPrice, outPrice)
    }
}
