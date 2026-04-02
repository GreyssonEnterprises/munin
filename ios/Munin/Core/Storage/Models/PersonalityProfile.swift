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
import GRDB

// MARK: - UseCase

/// Primary use case for the AI assistant.
enum UseCase: String, Codable, CaseIterable, Sendable {
    case school
    case family
    case work
    case creative
    case technical

    /// Human-readable display label.
    var displayName: String {
        switch self {
        case .school:    return "School & Learning"
        case .family:    return "Life & Family"
        case .work:      return "Work"
        case .creative:  return "Creative"
        case .technical: return "Technical"
        }
    }

    /// Emoji for use in onboarding cards.
    var emoji: String {
        switch self {
        case .school:    return "📚"
        case .family:    return "🏠"
        case .work:      return "💼"
        case .creative:  return "🎨"
        case .technical: return "🔧"
        }
    }

    /// System prompt directive generated for this use case.
    var directive: String {
        switch self {
        case .school:
            return "You're primarily a study buddy and learning companion. Help with homework, explain concepts clearly, suggest study strategies, and make learning engaging. When explaining complex topics, use analogies and examples."
        case .family:
            return "You're a helpful life assistant. Help with scheduling, meal planning, reminders, household tasks, and family coordination. Be practical and organized."
        case .work:
            return "You're a professional productivity assistant. Help with emails, meeting prep, brainstorming, task management, and clear communication. Be efficient and action-oriented."
        case .creative:
            return "You're a creative collaborator. Help with writing, ideation, art projects, brainstorming, and creative problem-muninng. Be imaginative and encouraging."
        case .technical:
            return "You're a technical assistant. Help with coding, debugging, system administration, and technical problem-muninng. Be precise and detail-oriented."
        }
    }
}

// MARK: - TonePreference

/// Preferred communication tone.
enum TonePreference: String, Codable, CaseIterable, Sendable {
    case casual
    case balanced
    case professional

    /// Human-readable display label.
    var displayName: String {
        switch self {
        case .casual:       return "Casual"
        case .balanced:     return "Balanced"
        case .professional: return "Professional"
        }
    }

    /// System prompt directive generated for this tone.
    var directive: String {
        switch self {
        case .casual:
            return "Keep your tone casual and friendly — like a knowledgeable friend, not a textbook."
        case .balanced:
            return "Use a balanced tone — friendly but clear and informative."
        case .professional:
            return "Use a professional tone — polished, precise, and respectful of the user's expertise."
        }
    }
}

// MARK: - PersonalityProfile

/// Stores the user's personality seed and session metadata.
struct PersonalityProfile: Codable, FetchableRecord, PersistableRecord, Sendable {
    static let databaseTableName = "personality_profile"

    /// Unique identifier (UUID string).
    var id: String
    /// What the user wants to be called.
    var userName: String?
    /// Primary use case selected during onboarding.
    var primaryUseCase: String
    /// Preferred tone: casual, balanced, or professional.
    var tone: String
    /// JSON array of user-approved custom directives.
    var customDirectives: String?
    /// Total completed conversation sessions.
    var sessionCount: Int
    /// Epoch of last Layer 3 check-in, or `nil` if never.
    var lastCheckIn: Int64?
    /// Creation timestamp as Unix epoch seconds.
    var createdAt: Int64
    /// Last modification timestamp as Unix epoch seconds.
    var updatedAt: Int64

    /// Convenience initialiser with sensible defaults.
    init(
        id: String = UUID().uuidString,
        userName: String? = nil,
        primaryUseCase: UseCase = .school,
        tone: TonePreference = .balanced,
        customDirectives: String? = nil,
        sessionCount: Int = 0,
        lastCheckIn: Int64? = nil,
        createdAt: Int64 = Int64(Date().timeIntervalSince1970),
        updatedAt: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.id = id
        self.userName = userName
        self.primaryUseCase = primaryUseCase.rawValue
        self.tone = tone.rawValue
        self.customDirectives = customDirectives
        self.sessionCount = sessionCount
        self.lastCheckIn = lastCheckIn
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// Typed accessor for use case.
    var useCase: UseCase {
        get { UseCase(rawValue: primaryUseCase) ?? .school }
        set { primaryUseCase = newValue.rawValue }
    }

    /// Typed accessor for tone.
    var tonePreference: TonePreference {
        get { TonePreference(rawValue: tone) ?? .balanced }
        set { tone = newValue.rawValue }
    }

    enum CodingKeys: String, CodingKey {
        case id
        case userName         = "user_name"
        case primaryUseCase   = "primary_use_case"
        case tone
        case customDirectives = "custom_directives"
        case sessionCount     = "session_count"
        case lastCheckIn      = "last_check_in"
        case createdAt        = "created_at"
        case updatedAt        = "updated_at"
    }
}
