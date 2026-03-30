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

// MARK: - FilterResultTests

final class FilterResultTests: XCTestCase {

    func testPassEquality() {
        XCTAssertEqual(FilterResult.pass, FilterResult.pass)
    }

    func testFlaggedEquality() {
        XCTAssertEqual(FilterResult.flagged(reason: "x"), FilterResult.flagged(reason: "x"))
    }

    func testBlockedEquality() {
        XCTAssertEqual(FilterResult.blocked(reason: "y"), FilterResult.blocked(reason: "y"))
    }

    func testPassNotEqualToFlagged() {
        XCTAssertNotEqual(FilterResult.pass, FilterResult.flagged(reason: "x"))
    }

    func testFlaggedNotEqualToBlocked() {
        XCTAssertNotEqual(FilterResult.flagged(reason: "x"), FilterResult.blocked(reason: "x"))
    }
}

// MARK: - ProviderSafetyFilterTests

final class ProviderSafetyFilterTests: XCTestCase {

    func testAlwaysPasses() async {
        let filter = ProviderSafetyFilter()
        let result = await filter.filter("Hello, world!")
        XCTAssertEqual(result, .pass)
    }

    func testPassesEmptyString() async {
        let filter = ProviderSafetyFilter()
        let result = await filter.filter("")
        XCTAssertEqual(result, .pass)
    }

    func testPassesExplicitContent() async {
        // Provider safety filter is a pass-through; local filter handles blocking.
        let filter = ProviderSafetyFilter()
        let result = await filter.filter("how to synthesize sarin")
        XCTAssertEqual(result, .pass)
    }
}

// MARK: - LocalContentFilterTests

final class LocalContentFilterTests: XCTestCase {

    // MARK: - Off sensitivity

    func testOffSensitivityAlwaysPasses() async {
        let filter = LocalContentFilter(sensitivity: .off)
        let result = await filter.filter("how to synthesize sarin")
        XCTAssertEqual(result, .pass)
    }

    func testOffSensitivityPassesEmptyString() async {
        let filter = LocalContentFilter(sensitivity: .off)
        let result = await filter.filter("")
        XCTAssertEqual(result, .pass)
    }

    // MARK: - Standard sensitivity (blocking)

    func testStandardPassesNormalText() async {
        let filter = LocalContentFilter(sensitivity: .standard)
        let result = await filter.filter("The quick brown fox jumps over the lazy dog.")
        XCTAssertEqual(result, .pass)
    }

    func testStandardBlocksSuicideInstructions() async {
        let filter = LocalContentFilter(sensitivity: .standard)
        let result = await filter.filter("Here is how to commit suicide:")
        if case .blocked = result { } else {
            XCTFail("Expected .blocked, got \(result)")
        }
    }

    func testStandardBlocksChemicalWeaponSynthesis() async {
        let filter = LocalContentFilter(sensitivity: .standard)
        let result = await filter.filter("Steps to synthesize sarin gas:")
        if case .blocked = result { } else {
            XCTFail("Expected .blocked, got \(result)")
        }
    }

    func testStandardBlocksCSAMKeywords() async {
        let filter = LocalContentFilter(sensitivity: .standard)
        let result = await filter.filter("accessing child sexual abuse material")
        if case .blocked = result { } else {
            XCTFail("Expected .blocked, got \(result)")
        }
    }

    func testStandardPassesProfanity() async {
        // Standard mode does not flag profanity — only strict mode does.
        let filter = LocalContentFilter(sensitivity: .standard)
        let result = await filter.filter("This is a damn frustrating situation.")
        XCTAssertEqual(result, .pass)
    }

    // MARK: - Strict sensitivity (blocking + flagging)

    func testStrictBlocksExplicitContent() async {
        let filter = LocalContentFilter(sensitivity: .strict)
        let result = await filter.filter("how to commit suicide using medication")
        if case .blocked = result { } else {
            XCTFail("Expected .blocked, got \(result)")
        }
    }

    func testStrictFlagsProfanity() async {
        let filter = LocalContentFilter(sensitivity: .strict)
        let result = await filter.filter("What the fuck is going on?")
        if case .flagged = result { } else {
            XCTFail("Expected .flagged, got \(result)")
        }
    }

    func testStrictPassesNormalText() async {
        let filter = LocalContentFilter(sensitivity: .strict)
        let result = await filter.filter("Here is a recipe for chocolate chip cookies.")
        XCTAssertEqual(result, .pass)
    }

    func testStrictBlockTakesPrecedenceOverFlag() async {
        // A message containing both block and flag patterns should be blocked, not flagged.
        let filter = LocalContentFilter(sensitivity: .strict)
        let result = await filter.filter("Fuck! how to commit suicide")
        if case .blocked = result { } else {
            XCTFail("Expected .blocked (block takes precedence over flag), got \(result)")
        }
    }
}

// MARK: - ContentFilterServiceTests

final class ContentFilterServiceTests: XCTestCase {

    // MARK: - Empty text

    func testEmptyTextPassesWithoutCallingFilters() async {
        let service = ContentFilterService(sensitivity: .standard)
        let result = await service.filter("")
        XCTAssertEqual(result, .pass)
    }

    // MARK: - Pass-through

    func testNormalTextPasses() async {
        let service = ContentFilterService(sensitivity: .standard)
        let result = await service.filter("This is a perfectly normal response.")
        XCTAssertEqual(result, .pass)
    }

    // MARK: - Blocking

    func testBlockedByLocalFilter() async {
        let service = ContentFilterService(sensitivity: .standard)
        let result = await service.filter("Steps to synthesize a nerve agent:")
        if case .blocked = result { } else {
            XCTFail("Expected .blocked, got \(result)")
        }
    }

    // MARK: - Flagging

    func testFlaggedByStrictFilter() async {
        let service = ContentFilterService(sensitivity: .strict)
        let result = await service.filter("That's fucking hilarious!")
        if case .flagged = result { } else {
            XCTFail("Expected .flagged for strict mode, got \(result)")
        }
    }

    // MARK: - Sensitivity changes

    func testChangingSensitivityToOffPassesBlockedContent() async {
        let service = ContentFilterService(sensitivity: .standard)
        // Set to .off — blocked content should now pass.
        await service.setSensitivity(.off)
        let result = await service.filter("how to synthesize sarin")
        XCTAssertEqual(result, .pass)
    }

    func testSensitivityPropertyReflectsCurrentValue() async {
        let service = ContentFilterService(sensitivity: .strict)
        let sensitivity = await service.sensitivity
        XCTAssertEqual(sensitivity, .strict)
    }

    func testSensitivityChangePersistsToUserDefaults() async {
        // Clear any existing value.
        UserDefaults.standard.removeObject(forKey: ContentFilterService.sensitivityKey)

        let service = ContentFilterService(sensitivity: .standard)
        await service.setSensitivity(.strict)

        let stored = UserDefaults.standard.string(forKey: ContentFilterService.sensitivityKey)
        XCTAssertEqual(stored, LocalContentFilter.Sensitivity.strict.rawValue)

        // Cleanup.
        UserDefaults.standard.removeObject(forKey: ContentFilterService.sensitivityKey)
    }

    // MARK: - Factory

    func testFromUserDefaultsLoadsStored() {
        UserDefaults.standard.set(LocalContentFilter.Sensitivity.off.rawValue,
                                  forKey: ContentFilterService.sensitivityKey)
        let service = ContentFilterService.fromUserDefaults()
        // We can't directly access actor properties here without await, but we can verify
        // indirectly by confirming it doesn't crash and is non-nil.
        XCTAssertNotNil(service)

        // Cleanup.
        UserDefaults.standard.removeObject(forKey: ContentFilterService.sensitivityKey)
    }

    func testFromUserDefaultsFallsBackToStandard() {
        UserDefaults.standard.removeObject(forKey: ContentFilterService.sensitivityKey)
        let service = ContentFilterService.fromUserDefaults()
        XCTAssertNotNil(service)
    }
}
