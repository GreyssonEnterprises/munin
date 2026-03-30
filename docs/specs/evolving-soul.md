# Evolving Soul — Adaptive Personality System

**Status:** Approved  
**Created:** 2026-03-21  
**Author:** Bob (with Grimm + Zakk input)

## Overview

A three-layer system that lets non-technical users customize their AI agent's personality organically, without ever touching a text box or filling out a form. The agent starts minimal, observes usage patterns, and periodically asks natural questions to refine its understanding.

## Design Principles

1. **Zero friction onboarding** — under 30 seconds of personality setup
2. **Show, don't ask** — infer preferences from behavior, not self-reporting
3. **Confirm, don't interrogate** — when asking, propose specific adjustments based on observations
4. **Incremental growth** — personality deepens over time, never demands a big upfront investment
5. **Full user control** — users can view, edit, and delete any personality trait at any time

---

## Layer 1: Seed (Onboarding)

### User Flow

After API key setup in the onboarding wizard, add one new page:

**Page: "Let's get to know each other"**

1. **Name field** — "What should I call you?" (text input, optional)
2. **Use case selection** — "What will you mainly use me for?" (tap to select ONE primary, can multi-select)
   - 📚 **School & Learning** — homework, studying, research, exam prep
   - 🏠 **Life & Family** — scheduling, meals, reminders, household
   - 💼 **Work** — emails, meetings, brainstorming, productivity
   - 🎨 **Creative** — writing, ideas, art projects, brainstorming
   - 🔧 **Technical** — coding, debugging, system administration

3. **Tone slider** (optional, can skip) — "How should I talk?"
   - Casual ←→ Professional (3-point: Casual / Balanced / Professional)

### System Prompt Generation

```
You are Munin, a helpful AI assistant on {userName}'s phone.
{useCaseDirective}
{toneDirective}
Be concise and helpful. Respect the user's time.
```

Example for "School & Learning" + "Casual":
```
You are Munin, a helpful AI assistant on Maya's phone.
You're primarily a study buddy and learning companion. Help with homework, explain concepts clearly, suggest study strategies, and make learning engaging. When explaining complex topics, use analogies and examples.
Keep your tone casual and friendly — like a knowledgeable friend, not a textbook.
Be concise and helpful. Respect the user's time.
```

### Storage

New table: `personality_profile`

| Column | Type | Description |
|--------|------|-------------|
| id | TEXT PK | UUID |
| user_name | TEXT? | What to call the user |
| primary_use_case | TEXT | Enum: school, family, work, creative, technical |
| tone | TEXT | Enum: casual, balanced, professional |
| custom_directives | TEXT? | JSON array of user-approved directives |
| session_count | INT | Total completed sessions |
| last_check_in | INT64? | Epoch of last Layer 3 check-in |
| created_at | INT64 | Creation timestamp |
| updated_at | INT64 | Last modification |

---

## Layer 2: Organic Discovery (Passive)

### PersonalityLearner

A new actor/service that runs after each conversation ends (not during — no latency impact). It analyzes the conversation for personality-relevant signals.

#### Trait Categories

| Category | Example Observations | System Prompt Impact |
|----------|---------------------|---------------------|
| **Topics** | "Asks about recipes 40% of sessions" | "The user is interested in cooking and meal planning." |
| **People** | "Mentions 'kids', 'Emma', 'Jake' frequently" | "The user is a parent. Their children are Emma and Jake." |
| **Style** | "Always asks for bullet points" | "Format responses as bullet points when listing information." |
| **Expertise** | "Uses technical jargon confidently" | "The user is technically proficient — don't over-explain basics." |
| **Schedule** | "Uses app most at 6am and 9pm" | "The user is an early riser. Morning = planning time, evening = wind-down." |
| **Preferences** | "Rejected verbose answers 3 times" | "Keep responses brief. The user prefers concise answers." |

#### Implementation

```swift
// iOS
actor PersonalityLearner {
    private let memoryStore: MemoryStore
    private let profileStore: PersonalityProfileStore
    private let provider: LLMProvider  // Uses same provider for analysis
    
    /// Called after a conversation session ends.
    /// Analyzes the conversation for personality-relevant patterns.
    func analyzeSession(conversationId: String, messages: [Message]) async throws {
        // 1. Build analysis prompt with recent messages
        // 2. Ask LLM to extract personality-relevant observations
        // 3. Deduplicate against existing personality memories
        // 4. Store new observations as personality-type memories
        // 5. Update session count in profile
    }
}
```

#### Analysis Prompt

The learner sends a lightweight LLM call (can use a cheaper/faster model) with:

```
Analyze this conversation for personality-relevant observations about the user.
Extract ONLY clear, confident observations — not guesses.

Categories to look for:
- Topics they care about
- People they mention (names, relationships)
- Communication style preferences (length, format, formality)
- Expertise level in different domains
- Schedule/timing patterns
- Things they explicitly like or dislike

Current known traits:
{existingTraits}

Respond as JSON array:
[{"category": "topic", "observation": "Interested in meal planning", "confidence": 0.8}]

Only include observations with confidence >= 0.6.
Return empty array [] if nothing notable.
```

#### Storage

Personality observations are stored as regular Memory records with `type = .personality`:

```swift
// Extends existing MemoryType enum
case personality  // New case
```

The `metadata` JSON field stores structured trait data:
```json
{
    "category": "topic",
    "confidence": 0.85,
    "observation_count": 3,
    "first_seen": 1774149285,
    "last_seen": 1774149285
}
```

#### Rate Limiting

- Only analyze sessions with ≥ 4 user messages (skip quick Q&A)
- Maximum 1 analysis per session (not per message)
- Use the cheapest available model for analysis calls
- Budget: count personality analysis calls against the spending guard

---

## Layer 3: Conversational Check-ins

### CheckInScheduler

Determines when to open a conversation with a personality check-in.

#### Schedule

| Milestone | Action |
|-----------|--------|
| Session 5 | First check-in: "Hey, I've been learning how you like to work..." |
| Every 20 sessions | Periodic check-in with new observations |
| After 3+ new traits discovered | Early check-in if lots of new observations |
| User says "change how you talk" | On-demand personality review |

#### Check-in Format

The check-in is injected as the agent's opening message when a new conversation starts (not interrupting an existing one).

```
Hey {userName}! Quick check-in — I've picked up a few things about how you like to work:

• I noticed you ask about {topic} a lot. Want me to proactively bring up related ideas?
• Your messages tend to be {short/detailed} — should I match that style?
• You mention {person} often — should I remember they're your {inferred_relationship}?

Any of that sound right? Feel free to say "yeah, all good" or correct anything.
```

#### User Response Handling

The agent processes the user's natural language response:
- **Confirmation** ("yeah", "sounds good") → mark traits as confirmed, boost confidence
- **Correction** ("no, Emma is my coworker not my kid") → update trait, mark as confirmed
- **Rejection** ("don't track that") → delete trait, add to exclusion list
- **Expansion** ("also, I'm vegetarian") → create new confirmed trait

Confirmed traits get `isVault = true` (exempt from memory decay).

---

## System Prompt Assembly

The existing `AgentLoop` already prepends memory context to the system prompt. The personality system hooks into this:

```
[Base system prompt from Layer 1 seed]

[Personality Context — auto-generated]
About the user:
- Name: Maya
- Parent of Emma (8) and Jake (12)
- Interested in: meal planning, school schedules, hiking
- Prefers: bullet-point format, concise answers
- Tone: casual and friendly
- Technically proficient — doesn't need hand-holding on tech topics

[Memory Context — from existing memory retrieval]
...
```

### Priority Order
1. Vault/confirmed personality traits (highest priority)
2. High-confidence observed traits (≥0.8)
3. Medium-confidence observed traits (≥0.6)
4. Seed profile defaults (lowest priority, used as fallback)

---

## UI: Settings → Personality

New settings screen accessible from Settings → Personality (or "About Me"):

### Sections

1. **Profile** — Edit name, primary use case, tone preference (Layer 1 values)
2. **What I Know About You** — List of all personality traits with:
   - ✅ Confirmed (user-approved, green)
   - 🔍 Observed (auto-detected, blue)
   - Toggle to confirm/reject each
   - Swipe to delete
3. **Custom Instructions** — Free-text field for power users who want to add specific directives (hidden behind "Advanced" disclosure)
4. **Reset** — "Start fresh" button that clears all personality data

---

## File Plan

### iOS (Swift)

| File | Location | Purpose |
|------|----------|---------|
| `PersonalityProfile.swift` | Core/Storage/Models/ | Profile model + use case/tone enums |
| `PersonalityProfileStore.swift` | Core/Storage/ | GRDB CRUD for personality_profile table |
| `PersonalityLearner.swift` | Core/Agent/ | Post-session trait extraction actor |
| `CheckInScheduler.swift` | Core/Agent/ | Determines when to show check-ins |
| `PersonalityPromptBuilder.swift` | Core/Agent/ | Assembles personality section of system prompt |
| `PersonalitySettingsView.swift` | UI/Settings/ | Settings → Personality screen |
| `PersonalityOnboardingPage.swift` | UI/Onboarding/ | New onboarding page for seed selection |
| `PersonalityTraitRow.swift` | UI/Settings/ | Individual trait row component |
| `PersonalitySettingsViewModel.swift` | UI/Settings/ | (if needed) ViewModel for settings |
| Tests: `PersonalityLearnerTests.swift` | Tests/ | Unit tests for learner |
| Tests: `CheckInSchedulerTests.swift` | Tests/ | Unit tests for scheduler |
| Tests: `PersonalityPromptBuilderTests.swift` | Tests/ | Unit tests for prompt assembly |

### Android (Kotlin)

| File | Location | Purpose |
|------|----------|---------|
| `PersonalityProfile.kt` | core/storage/entity/ | Room entity for personality_profile |
| `PersonalityProfileDao.kt` | core/storage/dao/ | Room DAO |
| `PersonalityLearner.kt` | core/agent/personality/ | Post-session trait extraction |
| `CheckInScheduler.kt` | core/agent/personality/ | Check-in timing logic |
| `PersonalityPromptBuilder.kt` | core/agent/personality/ | System prompt assembly |
| `PersonalitySettingsScreen.kt` | app/ui/settings/ | Compose settings screen |
| `PersonalitySettingsViewModel.kt` | app/ui/settings/ | ViewModel |
| `PersonalityOnboardingPage.kt` | app/ui/onboarding/ | Onboarding page |
| `PersonalityTraitCard.kt` | app/ui/settings/ | Trait display component |
| Tests: `PersonalityLearnerTest.kt` | core/test/ | Unit tests |
| Tests: `CheckInSchedulerTest.kt` | core/test/ | Unit tests |
| Tests: `PersonalityPromptBuilderTest.kt` | core/test/ | Unit tests |

### Shared Test Specs

| File | Location | Purpose |
|------|----------|---------|
| `personality_learner_spec.yaml` | tests/specs/ | Cross-platform behavior spec |
| `check_in_scheduler_spec.yaml` | tests/specs/ | Cross-platform behavior spec |
| `prompt_builder_spec.yaml` | tests/specs/ | Cross-platform behavior spec |

---

## Database Migration

### iOS (GRDB)
Add migration to create `personality_profile` table and add `personality` case to MemoryType enum.

### Android (Room)
Add Room migration to create `personality_profile` table. Update MemoryEntity type field to accept "personality" value.

---

## Integration Points

1. **OnboardingViewModel** — Add personality page to onboarding flow
2. **AgentLoop** — Call `PersonalityLearner.analyzeSession()` after conversation ends
3. **AgentLoop** — Call `CheckInScheduler.shouldCheckIn()` when starting new conversation
4. **AgentLoop** — Call `PersonalityPromptBuilder.build()` to assemble system prompt
5. **SettingsView** — Add navigation link to new PersonalitySettingsView
6. **AppState/DI** — Wire up new stores and services

---

## Success Criteria

- [ ] Onboarding personality page takes < 30 seconds
- [ ] First personality observation appears after session 2-3
- [ ] First check-in fires after session 5
- [ ] Check-in feels natural, not robotic
- [ ] User can view/edit/delete all traits in Settings
- [ ] System prompt dynamically reflects personality data
- [ ] All features have unit tests
- [ ] Both platforms maintain feature parity
