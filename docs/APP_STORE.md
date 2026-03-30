# App Store Metadata — Munin

## App Information

**App Name**: Munin
**Subtitle**: Your AI Assistant, On Device
**Bundle ID**: com.pocketagent.ios  *(confirm in project settings)*
**SKU**: POCKETAGENT-IOS-001
**Primary Language**: English (US)

---

## Category

- **Primary Category**: Productivity
- **Secondary Category**: Utilities

---

## Age Rating

- **Rating**: 17+
- **Rationale**: Unrestricted internet access via AI chat — the app relays user messages to external LLM providers (OpenAI, Anthropic) with no content filtering. Users can request and receive any content the LLM produces, including mature or sensitive topics.

### IARC Questionnaire Answers (leading to 17+ rating)

| Question | Answer |
|----------|--------|
| Does your app allow users to interact with or contact other people? | No |
| Does your app contain user-generated content or social features? | No |
| Does your app use AI/generative AI features? | Yes |
| Can users receive unrestricted AI-generated responses? | Yes — BYOK, no content filter applied |
| Is content filtered or moderated? | No — content filtering is the LLM provider's responsibility |

Apple's automated IARC rating assigns **17+** when an app provides unrestricted generative AI chat without an app-level content filter. This is correct for Munin. Do **not** lower to 4+ — App Review will flag it during review.

### App Store Connect — Content Descriptions to mark "Frequent/Intense"

- Unrestricted Web Access: **Yes** (AI can search the web and relay results)

All other content categories (violence, sexual content, gambling, horror, etc.) remain **None** — the app does not generate this content itself; it reflects whatever the connected LLM produces.

---

## Description (App Store — 4000 char max)

```
Munin brings a real AI assistant to your phone — not a chat wrapper, a genuine agent that can use your phone's tools to get things done.

WHAT MAKES POCKET AGENT DIFFERENT

Most AI apps are thin clients that relay your messages to a server. Munin runs a full agent loop on your device, giving the AI access to your phone's native capabilities: camera, contacts, calendar, reminders, location, and voice. The AI doesn't just answer questions — it takes action.

YOUR KEYS, YOUR DATA

Munin requires no account. Bring your own API key from any major LLM provider (OpenAI, Anthropic, Google, and more). Your key is stored securely in the iOS Keychain — never transmitted to us, never stored on our servers. We don't have servers.

TOOLS THAT ACTUALLY WORK

• Camera & Photos — Ask the AI to read a receipt, identify a plant, or describe what it sees
• Contacts — Let the AI look up people by name or relationship
• Calendar — Schedule events, check availability, and get a summary of your week
• Reminders — Create and manage reminders by voice or text
• Location — Get location-aware answers without sharing your location with us
• Web Search — Ask questions that require current information
• Voice Input — Dictate messages hands-free with speech-to-text
• Scheduled Tasks — Set recurring AI tasks that run automatically

PRIVACY BY DESIGN

No account required. No telemetry. No analytics. Your conversations stay on your device. The only data that leaves your phone is what you send to your chosen LLM provider — and that relationship is entirely between you and them.

PERSISTENT MEMORY

Munin remembers context across conversations. It builds a knowledge graph about your preferences, ongoing projects, and important details — all stored locally on your device, encrypted at rest.

VOICE-FIRST INTERFACE

Use Munin hands-free with full voice support. Dictate messages, hear responses read aloud, and navigate entirely by voice. Full VoiceOver and Dynamic Type accessibility support.

SUPPORTED LLM PROVIDERS

• OpenAI (GPT-4o, GPT-4o mini, and more)
• Anthropic (Claude 3.5 Sonnet, Claude 3 Haiku, and more)
• Any OpenAI-compatible endpoint (local models, custom deployments)

WHAT YOU NEED

• An API key from your preferred LLM provider
• iOS 17 or later
• iPhone (iPad support coming)

Munin is open source. Source code available on GitHub.
```

**Character count**: ~1,980 / 4,000 *(room to expand with Phase 5 features)*

---

## Keywords (100 char max, comma-separated)

```
AI assistant,agent,productivity,BYOK,privacy,voice,tools,GPT,Claude,local,offline,automation
```

**Character count**: 92 / 100

---

## Support URL

*To be configured — GitHub Issues or dedicated support page*

## Marketing URL

*Optional — project website or GitHub repo*

## Privacy Policy URL

**Required** — must point to a hosted version of PRIVACY.md content before submission

---

## Screenshots Required

### iPhone 6.7" (iPhone 15 Pro Max / 16 Plus) — Required
1. **Onboarding** — Welcome/setup screen showing BYOK model
2. **Chat** — Active conversation with an agent response using tools
3. **Tool Use** — ToolStatusCard showing a tool being executed (e.g. calendar lookup)
4. **Settings** — Provider setup screen showing supported LLM providers
5. **Voice** — HandsFreeView / VoiceInputIndicator active
6. **Memory** — MemoryListView showing persistent knowledge

### iPhone 6.1" (iPhone 15 / 16) — Required
*(Same screenshots, different device frame)*

### iPhone 5.5" (iPhone 8 Plus) — Required if supporting older devices
*(Same content)*

### iPad 12.9" — Required only if Universal app
*(Skip for initial iPhone-only submission)*

---

## App Preview Videos (Optional but Recommended)

- 15–30 second demo showing: wake → voice input → tool use → result
- Capture on physical device or high-fidelity simulator recording
- Must not contain placeholder UI

---

## What's New (Version 1.0)

```
Initial release.

Munin is a privacy-first AI assistant with native iOS tools — camera, contacts, calendar, reminders, location, and voice. Bring your own API key. No account required. All data stays on your device.
```

---

## Review Notes (for App Store reviewers)

```
Munin requires an API key from an external LLM provider (e.g. OpenAI, Anthropic) to function.
This is by design — the app is a BYOK (Bring Your Own Key) agent runtime with no backend.

For review, you may use a test API key. The app will work with any valid OpenAI-compatible key.
A demo key will be provided via the reviewer notes field at submission time if needed.

All device permissions (camera, microphone, contacts, calendar, reminders, location) are optional
and only requested when the corresponding tool is first invoked by the user. The app is fully
functional without granting any permissions (only chat + web search tools work without them).
```

---

## Pricing

- **Price**: Free
- **In-App Purchases**: None planned for v1.0
- **Subscriptions**: None

---

## Distribution

- **Availability**: All territories (suggest starting with US, CA, GB, AU, IN for initial launch)
- **Pre-order**: Not required

---

## Compliance

- [ ] Export compliance: Uses standard HTTPS encryption only — no proprietary encryption
- [ ] Content rights: No third-party content requiring rights clearance
- [ ] Advertising identifier (IDFA): Not used
- [ ] Made for Kids: No

---

## Checklist Before Submission

- [ ] Privacy Policy URL is live and accessible
- [ ] Support URL is live and accessible
- [ ] All screenshots captured on correct device sizes
- [ ] App icon provided in all required sizes (1024×1024 for App Store)
- [ ] CFBundleShortVersionString = "1.0.0"
- [ ] CFBundleVersion = "1"
- [ ] All NSUsageDescription strings are descriptive (not generic)
- [ ] No placeholder UI in screenshots
- [ ] Reviewer notes include test API key instructions
- [ ] App tested on oldest supported device (iPhone running iOS 17)
- [ ] VoiceOver tested end-to-end
- [ ] Dynamic Type tested at largest accessibility text size
- [ ] No TestFlight beta APIs or debug logging in release build
