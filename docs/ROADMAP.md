# Munin - Project Roadmap

## 🗺️ High-Level Timeline

```
Phase 0: Foundation          ██████░░░░░░░░░░░░░░░░░░  Weeks 1-2
Phase 1: Core Agent          ░░░░░░██████░░░░░░░░░░░░  Weeks 3-4
Phase 2: Phone Native        ░░░░░░░░░░░░██████░░░░░░  Weeks 5-6
Phase 3: Memory & Intel      ░░░░░░░░░░░░░░░░░░████░░  Weeks 7-8
Phase 4: Voice & a11y        ░░░░░░░░░░░░░░░░░░░░██░░  Weeks 9-10
Phase 5: Polish & Safety     ░░░░░░░░░░░░░░░░░░░░░░██  Weeks 11-12
Phase 6: Android             ░░░░░░░░░░░░░░░░░░░░░░░░  Weeks 13-18
Phase 7: Premium/Marketplace ░░░░░░░░░░░░░░░░░░░░░░░░  Weeks 19-24
```

## Milestones

### M1: "It Talks" (End of Phase 0)
- App sends messages to an LLM and displays streaming responses
- Conversations persist locally
- **Validation**: Demo video of basic conversation

### M2: "It Does Things" (End of Phase 1)
- Agent can use tools (web search, calculator)
- Tool execution visible in UI
- Multiple providers supported
- Scheduled Tasks tab - create, view, edit one-off and recurring agent tasks
- **Validation**: Demo of agent searching the web and summarizing results; demo of a scheduled task firing

### M3: "It Knows My Phone" (End of Phase 2)
- Agent can read calendar, take photos, access contacts
- Permission flow works smoothly
- **Validation**: Demo of "What's on my calendar today?" and "Scan this receipt"

### M4: "It Remembers" (End of Phase 3)
- Agent extracts and recalls facts across conversations
- Memory browseable and editable
- **Validation**: Agent remembers user's preferences from previous conversations

### M5: "It Listens" (End of Phase 4)
- Full voice interaction (input + output)
- Hands-free mode
- Accessibility complete
- **Validation**: Hands-free demo, VoiceOver walkthrough

### M6: "Ship It" (End of Phase 5)
- Polished onboarding
- Security audit complete
- App Store ready
- **Validation**: TestFlight beta with 50+ testers

### M7: "Both Platforms" (End of Phase 6)
- Android version at feature parity with iOS
- **Validation**: Play Store beta

### M8: "Sustainable" (End of Phase 7)
- Premium tier live with managed API access
- Cloud sync working
- Regional pricing active
- **Validation**: Revenue > hosting costs

## Competitive Differentiation

| Feature | Claude App | ChatGPT | Munin |
|---------|-----------|---------|--------------| 
| Agent loop with tools | ❌ (Cowork = desktop only) | Limited | ✅ |
| Scheduled agent tasks | ❌ (desktop only) | ❌ | ✅ One-off + recurring, on-device |
| Phone-native tools | ❌ | ❌ | ✅ Camera, Calendar, Contacts, Location, Health |
| Multi-provider | ❌ (Anthropic only) | ❌ (OpenAI only) | ✅ Any provider |
| Local memory | ❌ | ❌ | ✅ On-device, private |
| Custom tools | ❌ | GPTs (cloud-only) | ✅ Local + marketplace |
| BYOK | ❌ | ❌ | ✅ |
| Open source | ❌ | ❌ | ✅ |
| Offline capable | ❌ | ❌ | ✅ (memory, cached tools) |
| Free (genuinely) | ❌ ($20/mo) | ❌ ($20/mo) | ✅ (BYOK = free forever) |
