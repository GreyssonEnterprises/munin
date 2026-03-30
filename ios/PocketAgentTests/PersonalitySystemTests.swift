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

// MARK: - PersonalityProfileStoreTests

final class PersonalityProfileStoreTests: XCTestCase {

    private var dbQueue: DatabaseQueue!
    private var store: PersonalityProfileStore!

    override func setUp() async throws {
        try await super.setUp()
        dbQueue = try TestHelpers.makeDatabase()
        store = PersonalityProfileStore(dbQueue: dbQueue)
    }

    override func tearDown() async throws {
        store = nil
        dbQueue = nil
        try await super.tearDown()
    }

    // MARK: - CRUD

    func testFetchReturnsNilWhenEmpty() async throws {
        let profile = try await store.fetch()
        XCTAssertNil(profile)
    }

    func testUpsertAndFetch() async throws {
        let profile = PersonalityProfile(
            userName: "Alice",
            primaryUseCase: .work,
            tone: .professional
        )
        try await store.upsert(profile)

        let fetched = try await store.fetch()
        let f = try XCTUnwrap(fetched)
        XCTAssertEqual(f.id, profile.id)
        XCTAssertEqual(f.userName, "Alice")
        XCTAssertEqual(f.useCase, .work)
        XCTAssertEqual(f.tonePreference, .professional)
    }

    func testFetchById() async throws {
        let profile = PersonalityProfile(userName: "Bob", primaryUseCase: .school, tone: .casual)
        try await store.upsert(profile)

        let fetched = try await store.fetch(id: profile.id)
        XCTAssertNotNil(fetched)
        XCTAssertEqual(fetched?.id, profile.id)
    }

    func testFetchByIdReturnsNilForUnknownId() async throws {
        let fetched = try await store.fetch(id: "nonexistent-id")
        XCTAssertNil(fetched)
    }

    func testUpdate() async throws {
        var profile = PersonalityProfile(userName: "Carol", primaryUseCase: .creative, tone: .balanced)
        try await store.upsert(profile)

        profile.userName = "Caroline"
        profile.primaryUseCase = UseCase.technical.rawValue
        try await store.update(profile)

        let fetched = try await store.fetch()
        XCTAssertEqual(fetched?.userName, "Caroline")
        XCTAssertEqual(fetched?.primaryUseCase, UseCase.technical.rawValue)
    }

    func testIncrementSessionCount() async throws {
        let profile = PersonalityProfile(primaryUseCase: .school, tone: .balanced)
        try await store.upsert(profile)

        try await store.incrementSessionCount(profile.id)
        try await store.incrementSessionCount(profile.id)

        let fetched = try await store.fetch()
        XCTAssertEqual(fetched?.sessionCount, 2)
    }

    func testRecordCheckIn() async throws {
        let profile = PersonalityProfile(primaryUseCase: .school, tone: .balanced)
        try await store.upsert(profile)
        XCTAssertNil(profile.lastCheckIn)

        try await store.recordCheckIn(profile.id)

        let fetched = try await store.fetch()
        XCTAssertNotNil(fetched?.lastCheckIn)
    }

    func testDelete() async throws {
        let profile = PersonalityProfile(primaryUseCase: .work, tone: .professional)
        try await store.upsert(profile)

        let deleted = try await store.delete(profile.id)
        XCTAssertTrue(deleted)

        let fetched = try await store.fetch()
        XCTAssertNil(fetched)
    }

    func testDeleteAll() async throws {
        try await store.upsert(PersonalityProfile(primaryUseCase: .school, tone: .casual))
        try await store.deleteAll()

        let fetched = try await store.fetch()
        XCTAssertNil(fetched)
    }

    func testDefaultUseCase() {
        let profile = PersonalityProfile()
        XCTAssertEqual(profile.useCase, .school)
    }

    func testDefaultTone() {
        let profile = PersonalityProfile()
        XCTAssertEqual(profile.tonePreference, .balanced)
    }

    func testUseCaseRoundTrip() {
        for uc in UseCase.allCases {
            var profile = PersonalityProfile()
            profile.useCase = uc
            XCTAssertEqual(profile.useCase, uc)
        }
    }

    func testToneRoundTrip() {
        for tone in TonePreference.allCases {
            var profile = PersonalityProfile()
            profile.tonePreference = tone
            XCTAssertEqual(profile.tonePreference, tone)
        }
    }
}

// MARK: - PersonalityPromptBuilderTests

final class PersonalityPromptBuilderTests: XCTestCase {

    private var dbQueue: DatabaseQueue!
    private var profileStore: PersonalityProfileStore!
    private var memoryStore: MemoryStore!

    override func setUp() async throws {
        try await super.setUp()
        dbQueue = try TestHelpers.makeDatabase()
        profileStore = PersonalityProfileStore(dbQueue: dbQueue)
        memoryStore = MemoryStore(dbQueue: dbQueue)
    }

    override func tearDown() async throws {
        profileStore = nil
        memoryStore = nil
        dbQueue = nil
        try await super.tearDown()
    }

    private func makeBuilder() -> PersonalityPromptBuilder {
        PersonalityPromptBuilder(profileStore: profileStore, memoryStore: memoryStore)
    }

    // MARK: - Base Prompt

    func testBuildReturnsDefaultWhenNoProfile() async throws {
        let builder = makeBuilder()
        let prompt = await builder.build()
        XCTAssertTrue(prompt.contains("Munin"))
    }

    func testBasePromptIncludesUserName() {
        let profile = PersonalityProfile(
            userName: "Dave",
            primaryUseCase: .work,
            tone: .professional
        )
        let builder = makeBuilder()
        let prompt = builder.buildBasePrompt(profile: profile)
        XCTAssertTrue(prompt.contains("Dave"))
    }

    func testBasePromptIncludesUseCaseDirective() {
        let profile = PersonalityProfile(primaryUseCase: .technical, tone: .balanced)
        let builder = makeBuilder()
        let prompt = builder.buildBasePrompt(profile: profile)
        XCTAssertTrue(prompt.contains("technical"))
    }

    func testBasePromptIncludesToneDirective() {
        let profile = PersonalityProfile(primaryUseCase: .school, tone: .casual)
        let builder = makeBuilder()
        let prompt = builder.buildBasePrompt(profile: profile)
        XCTAssertTrue(prompt.lowercased().contains("casual"))
    }

    func testBuildWithProfileAndNoTraits() async throws {
        let profile = PersonalityProfile(userName: "Eve", primaryUseCase: .creative, tone: .balanced)
        try await profileStore.upsert(profile)

        let builder = makeBuilder()
        let prompt = await builder.build()
        XCTAssertTrue(prompt.contains("Eve"))
        XCTAssertFalse(prompt.contains("Personality Context"))
    }

    func testBuildWithProfileAndTraitsIncludesContext() async throws {
        let profile = PersonalityProfile(userName: "Frank", primaryUseCase: .work, tone: .professional)
        try await profileStore.upsert(profile)

        let memory = Memory(
            type: .personality,
            content: "Prefers bullet-point summaries",
            importance: 0.7
        )
        try await memoryStore.create(memory)

        let builder = makeBuilder()
        let prompt = await builder.build()
        XCTAssertTrue(prompt.contains("Personality Context"))
        XCTAssertTrue(prompt.contains("Prefers bullet-point summaries"))
    }

    func testBuildIncludesConfirmedTraitsFirst() async throws {
        let profile = PersonalityProfile(primaryUseCase: .school, tone: .balanced)
        try await profileStore.upsert(profile)

        let vaultMemory = Memory(type: .personality, content: "Confirmed trait", importance: 0.9, isVault: true)
        let observedMemory = Memory(type: .personality, content: "Observed trait", importance: 0.5)
        try await memoryStore.create(vaultMemory)
        try await memoryStore.create(observedMemory)

        let builder = makeBuilder()
        let prompt = await builder.build()
        let confirmedRange = prompt.range(of: "confirmed")
        let observedRange = prompt.range(of: "Observed trait")
        XCTAssertNotNil(confirmedRange)
        XCTAssertNotNil(observedRange)
        // Vault trait should appear before observed trait.
        if let cr = confirmedRange, let or = observedRange {
            XCTAssertLessThan(cr.lowerBound, or.lowerBound)
        }
    }

    // MARK: - Use Case Directives

    func testAllUseCasesHaveNonEmptyDirectives() {
        for uc in UseCase.allCases {
            XCTAssertFalse(uc.directive.isEmpty, "\(uc.rawValue) directive is empty")
        }
    }

    func testAllUseCasesHaveDisplayNames() {
        for uc in UseCase.allCases {
            XCTAssertFalse(uc.displayName.isEmpty, "\(uc.rawValue) displayName is empty")
        }
    }

    func testAllUseCasesHaveEmoji() {
        for uc in UseCase.allCases {
            XCTAssertFalse(uc.emoji.isEmpty, "\(uc.rawValue) emoji is empty")
        }
    }

    func testAllTonePreferencesHaveDirectives() {
        for tone in TonePreference.allCases {
            XCTAssertFalse(tone.directive.isEmpty, "\(tone.rawValue) directive is empty")
        }
    }
}

// MARK: - CheckInSchedulerTests

final class CheckInSchedulerTests: XCTestCase {

    private var dbQueue: DatabaseQueue!
    private var profileStore: PersonalityProfileStore!
    private var memoryStore: MemoryStore!
    private var scheduler: CheckInScheduler!

    override func setUp() async throws {
        try await super.setUp()
        dbQueue = try TestHelpers.makeDatabase()
        profileStore = PersonalityProfileStore(dbQueue: dbQueue)
        memoryStore = MemoryStore(dbQueue: dbQueue)
        scheduler = CheckInScheduler(profileStore: profileStore, memoryStore: memoryStore)
    }

    override func tearDown() async throws {
        scheduler = nil
        profileStore = nil
        memoryStore = nil
        dbQueue = nil
        try await super.tearDown()
    }

    func testShouldNotCheckInWithNoProfile() async {
        let result = await scheduler.shouldCheckIn()
        XCTAssertFalse(result)
    }

    func testShouldNotCheckInBeforeSession5() async throws {
        var profile = PersonalityProfile(primaryUseCase: .school, tone: .balanced)
        profile.sessionCount = 3
        try await profileStore.upsert(profile)

        let result = await scheduler.shouldCheckIn()
        XCTAssertFalse(result)
    }

    func testShouldCheckInAtSession5WithNoLastCheckIn() async throws {
        var profile = PersonalityProfile(primaryUseCase: .school, tone: .balanced)
        profile.sessionCount = 5
        // lastCheckIn remains nil
        try await profileStore.upsert(profile)

        let result = await scheduler.shouldCheckIn()
        XCTAssertTrue(result)
    }

    func testShouldNotCheckInAtSession5WhenAlreadyCheckedIn() async throws {
        var profile = PersonalityProfile(primaryUseCase: .school, tone: .balanced)
        profile.sessionCount = 5
        profile.lastCheckIn = Int64(Date().timeIntervalSince1970)
        try await profileStore.upsert(profile)

        let result = await scheduler.shouldCheckIn()
        // periodicInterval is 20, 5 % 20 != 0 and lastCheckIn is set.
        XCTAssertFalse(result)
    }

    func testShouldCheckInAtPeriodicInterval() async throws {
        var profile = PersonalityProfile(primaryUseCase: .school, tone: .balanced)
        profile.sessionCount = 40 // 40 % 20 == 0
        profile.lastCheckIn = Int64(Date().timeIntervalSince1970)
        try await profileStore.upsert(profile)

        let result = await scheduler.shouldCheckIn()
        XCTAssertTrue(result)
    }

    func testShouldCheckInWithEnoughNewTraits() async throws {
        var profile = PersonalityProfile(primaryUseCase: .school, tone: .balanced)
        profile.sessionCount = 2
        profile.lastCheckIn = nil
        try await profileStore.upsert(profile)

        // Create 3 unconfirmed personality memories.
        for i in 1...3 {
            let mem = Memory(type: .personality, content: "Trait \(i)", importance: 0.7)
            try await memoryStore.create(mem)
        }

        let result = await scheduler.shouldCheckIn()
        XCTAssertTrue(result)
    }

    func testShouldNotCheckInWithFewTraits() async throws {
        var profile = PersonalityProfile(primaryUseCase: .school, tone: .balanced)
        profile.sessionCount = 2
        try await profileStore.upsert(profile)

        // Create only 2 traits (below threshold of 3).
        for i in 1...2 {
            let mem = Memory(type: .personality, content: "Trait \(i)", importance: 0.7)
            try await memoryStore.create(mem)
        }

        let result = await scheduler.shouldCheckIn()
        XCTAssertFalse(result)
    }

    func testBuildCheckInMessageReturnsNilWithNoProfile() async {
        let message = await scheduler.buildCheckInMessage()
        XCTAssertNil(message)
    }

    func testBuildCheckInMessageReturnsNilWithNoTraits() async throws {
        let profile = PersonalityProfile(userName: "Gina", primaryUseCase: .work, tone: .professional)
        try await profileStore.upsert(profile)

        let message = await scheduler.buildCheckInMessage()
        XCTAssertNil(message)
    }

    func testBuildCheckInMessageContainsUserName() async throws {
        let profile = PersonalityProfile(userName: "Harry", primaryUseCase: .work, tone: .professional)
        try await profileStore.upsert(profile)

        let mem = Memory(type: .personality, content: "Likes concise answers", importance: 0.8)
        try await memoryStore.create(mem)

        let message = await scheduler.buildCheckInMessage()
        let msg = try XCTUnwrap(message)
        XCTAssertTrue(msg.contains("Harry"))
    }

    func testBuildCheckInMessageContainsTrait() async throws {
        let profile = PersonalityProfile(primaryUseCase: .school, tone: .balanced)
        try await profileStore.upsert(profile)

        let mem = Memory(type: .personality, content: "Prefers step-by-step explanations", importance: 0.9)
        try await memoryStore.create(mem)

        let message = await scheduler.buildCheckInMessage()
        let msg = try XCTUnwrap(message)
        XCTAssertTrue(msg.contains("Prefers step-by-step explanations"))
    }

    func testRecordCheckInSetsLastCheckIn() async throws {
        let profile = PersonalityProfile(primaryUseCase: .school, tone: .balanced)
        try await profileStore.upsert(profile)
        XCTAssertNil(profile.lastCheckIn)

        await scheduler.recordCheckIn()

        let fetched = try await profileStore.fetch()
        XCTAssertNotNil(fetched?.lastCheckIn)
    }
}

// MARK: - PersonalityLearnerTests

final class PersonalityLearnerTests: XCTestCase {

    private var dbQueue: DatabaseQueue!
    private var memoryStore: MemoryStore!
    private var profileStore: PersonalityProfileStore!
    private var learner: PersonalityLearner!

    override func setUp() async throws {
        try await super.setUp()
        dbQueue = try TestHelpers.makeDatabase()
        memoryStore = MemoryStore(dbQueue: dbQueue)
        profileStore = PersonalityProfileStore(dbQueue: dbQueue)
        learner = PersonalityLearner(memoryStore: memoryStore, profileStore: profileStore)
    }

    override func tearDown() async throws {
        learner = nil
        profileStore = nil
        memoryStore = nil
        dbQueue = nil
        try await super.tearDown()
    }

    func testLevenshteinSimilarityIdenticalStrings() async {
        let similarity = await learner.levenshteinSimilarity("hello", "hello")
        XCTAssertEqual(similarity, 1.0, accuracy: 0.001)
    }

    func testLevenshteinSimilarityCompletelyDifferent() async {
        let similarity = await learner.levenshteinSimilarity("abc", "xyz")
        XCTAssertLessThan(similarity, 0.5)
    }

    func testLevenshteinSimilarityEmptyStrings() async {
        let similarity = await learner.levenshteinSimilarity("", "")
        XCTAssertEqual(similarity, 1.0, accuracy: 0.001)
    }

    func testLevenshteinSimilarityOneEmptyString() async {
        let similarity = await learner.levenshteinSimilarity("hello", "")
        XCTAssertEqual(similarity, 0.0, accuracy: 0.001)
    }

    func testLevenshteinSimilarityClosePhrases() async {
        let s1 = "Likes coffee in the morning"
        let s2 = "Likes coffee in the mornings"
        let similarity = await learner.levenshteinSimilarity(s1, s2)
        XCTAssertGreaterThan(similarity, 0.8)
    }

    func testSkipsAnalysisForFewMessages() async throws {
        let profile = PersonalityProfile(primaryUseCase: .work, tone: .professional)
        try await profileStore.upsert(profile)

        // Only 2 user messages — below the minimum of 4.
        let conversationId = "test-conv-\(UUID().uuidString)"
        let messages = [
            Message(conversationId: conversationId, role: .user, content: "Hello"),
            Message(conversationId: conversationId, role: .assistant, content: "Hi there"),
            Message(conversationId: conversationId, role: .user, content: "Bye"),
        ]

        let mockProvider = MockLLMProvider()
        let config = LLMRequestConfig(model: "test", systemPrompt: nil)
        await learner.analyzeSession(
            conversationId: conversationId,
            messages: messages,
            provider: mockProvider,
            config: config
        )

        // No personality memories should have been created.
        let traits = try await memoryStore.fetchByType(.personality)
        XCTAssertTrue(traits.isEmpty)
        // MockLLMProvider should not have been called.
        XCTAssertEqual(mockProvider.callCount, 0)
    }
}

// MockLLMProvider is defined in AgentLoopTests.swift and shared across test files.
