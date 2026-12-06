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
import Observation

// MARK: - OnboardingPage

/// Ordered pages shown during first-launch onboarding.
enum OnboardingPage: Int, CaseIterable, Sendable {
    case welcome
    case providerPicker
    case apiKeyEntry
    case personality
    case firstPrompt
}

// MARK: - OnboardingViewModel

/// Drives the first-launch onboarding flow: provider selection, API key entry,
/// optional personality setup, and completion.
@MainActor
@Observable
final class OnboardingViewModel {
    static let onboardingKey = "hasCompletedOnboarding"

    private let providerStore: ProviderStore
    private let personalityProfileStore: PersonalityProfileStore?
    private let onComplete: @MainActor () -> Void

    private(set) var currentPage: OnboardingPage = .welcome
    var selectedProvider: ProviderType = .openai
    var apiKey: String = ""
    var testResult: Bool?

    init(
        providerStore: ProviderStore,
        personalityProfileStore: PersonalityProfileStore? = nil,
        onComplete: @escaping @MainActor () -> Void
    ) {
        self.providerStore = providerStore
        self.personalityProfileStore = personalityProfileStore
        self.onComplete = onComplete
    }

    var isFirstPage: Bool { currentPage == .welcome }
    var isLastPage: Bool { currentPage == .firstPrompt }

    var progress: Double {
        let pages = OnboardingPage.allCases
        guard let index = pages.firstIndex(of: currentPage), pages.count > 1 else { return 0 }
        return Double(index) / Double(pages.count - 1)
    }

    var canAdvance: Bool {
        switch currentPage {
        case .apiKeyEntry:
            return !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        default:
            return true
        }
    }

    func advance() {
        guard canAdvance else { return }
        let pages = OnboardingPage.allCases
        guard let index = pages.firstIndex(of: currentPage), index + 1 < pages.count else { return }
        currentPage = pages[index + 1]
    }

    func skip() {
        Task { await markComplete() }
    }

    func saveAndComplete() {
        Task { await markComplete() }
    }

    func markComplete() async {
        // providerStore / personalityProfileStore are retained for future
        // persistence of the chosen provider when API-key save is wired up.
        _ = providerStore
        _ = personalityProfileStore
        UserDefaults.standard.set(true, forKey: Self.onboardingKey)
        onComplete()
    }
}
