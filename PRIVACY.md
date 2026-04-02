# Privacy Policy — Munin

**Last updated**: March 21, 2026
**Version**: 1.0

---

## Summary

Munin is designed with privacy as a foundational requirement, not an afterthought.

**The short version**: We collect nothing. We have no servers. Your data stays on your device. The only external communication is directly from your device to the LLM provider you choose — and that's entirely your relationship, not ours.

---

## Who We Are

Munin is an open-source iOS application. The source code is publicly available on GitHub. There is no company operating a backend service, no user accounts, and no data collection infrastructure.

---

## Data We Do NOT Collect

We do not collect, store, transmit, or have access to:

- Your identity or any personally identifying information
- Your conversations with the AI
- Your API keys or credentials
- Your device's location
- Your contacts
- Your calendar events or reminders
- Photos or images you use with the app
- Your voice recordings or transcripts
- Crash reports or analytics
- Usage patterns or behavioral data
- Any device identifiers

---

## Data That Stays On Your Device

The following data is created by Munin and stored **only on your device**:

| Data | Storage | Encrypted |
|------|---------|-----------|
| Conversation history | SQLite (on-device) | Yes (via iOS Data Protection) |
| Agent memory / knowledge graph | SQLite (on-device) | Yes (via iOS Data Protection) |
| API keys | iOS Keychain | Yes (Keychain encryption) |
| App settings and preferences | UserDefaults | No (non-sensitive) |
| Scheduled task configurations | SQLite (on-device) | Yes (via iOS Data Protection) |

**iOS Data Protection**: The app's SQLite database uses iOS Data Protection class `NSFileProtectionComplete`, meaning it is encrypted when the device is locked.

**Keychain storage**: API keys are stored in the iOS Keychain with `kSecAttrAccessibleWhenUnlocked` accessibility, meaning they cannot be extracted without unlocking the device.

---

## Data Sent to Third Parties

When you use Munin to chat with an AI, your conversation content is sent to the LLM provider you have configured. **This is the only external data transmission the app performs.**

### What is sent
- Your message text (and any images you attach, if using multimodal models)
- Recent conversation history (for context, as configured by the provider's context window)
- System prompt (non-personal, describes the agent's role)

### Who receives it
- The LLM provider you have chosen and whose API key you have entered (e.g., OpenAI, Anthropic)
- **Not us** — Munin does not sit in the middle of this communication

### Their privacy policies
You should review the privacy policy of your chosen provider:
- OpenAI: https://openai.com/privacy
- Anthropic: https://www.anthropic.com/privacy
- Other providers: consult their documentation

### How to minimize data sent
- Use a provider with a zero-data-retention policy (OpenAI offers this via API)
- Keep conversations short or start fresh conversations frequently
- Do not include sensitive personal information in messages unless necessary

---

## Device Permissions

Munin requests device permissions only when you invoke a tool that requires them. All permissions are optional.

| Permission | Tool | What it accesses | Sent externally? |
|-----------|------|-----------------|-----------------|
| Camera | Camera tool | Camera feed for photos | Only the image you explicitly send in a message |
| Photo Library | Camera tool | Photo picker | Only the photo you explicitly select |
| Contacts | Contacts tool | Contact names, phone numbers, emails | Only data included in your message to the AI |
| Calendar | Calendar tool | Calendar events you query | Only data included in your message to the AI |
| Reminders | Reminders tool | Reminders you query or create | Only data included in your message to the AI |
| Location | Location tool | Current GPS coordinates | Only coordinates included in your message to the AI |
| Microphone | Voice input | Audio for speech-to-text | Processed on-device via Apple's Speech framework |
| Speech Recognition | Voice input | Speech-to-text transcription | Apple's Speech Recognition framework (on-device where possible) |

**Important**: When you use a device tool (e.g., "What's on my calendar today?"), the relevant data is included in the message sent to your LLM provider — just as if you had typed it yourself. Munin does not independently transmit this data to anyone.

---

## Voice and Speech

Voice input uses Apple's `SFSpeechRecognizer` framework. Apple may process speech data on its servers to improve recognition quality. Consult [Apple's Privacy Policy](https://www.apple.com/privacy/) for details on their speech processing practices.

The app's voice *output* (text-to-speech) uses Apple's `AVSpeechSynthesizer`, which operates entirely on-device.

---

## Children's Privacy

Munin does not knowingly collect any information from users under 13 years of age. The app requires an external API key to function, which implicitly limits use to those capable of creating accounts with LLM providers (typically age 13+, often 18+). The app is rated 4+ on the App Store for content reasons (no objectionable content) but is not targeted at children.

---

## Data Retention and Deletion

Because all data is stored on your device, you have complete control:

- **Delete a conversation**: Swipe to delete in the Conversations list
- **Clear all memory**: Settings → Memory → Clear All
- **Remove API keys**: Settings → AI Providers → Delete provider
- **Delete all data**: Delete the Munin app from your device. All SQLite data and Keychain entries are removed by iOS upon app deletion.

---

## iCloud and Backups

Munin does not use iCloud Drive or CloudKit. However, your device's standard iCloud or iTunes backup may include the app's on-device database if you have backups enabled. To exclude Munin from backups, you can disable backup for specific apps in your device's iCloud settings.

---

## Tracking

Munin does **not** use:
- Advertising identifiers (IDFA)
- Cross-app tracking
- Analytics SDKs (Firebase, Amplitude, Mixpanel, etc.)
- Crash reporting services (Sentry, Crashlytics, etc.)
- Any third-party SDKs that collect data

---

## Open Source

Munin's source code is publicly available. You can verify these privacy claims by reviewing the code directly. We welcome security researchers to audit the codebase.

---

## App Store Privacy Nutrition Labels

In accordance with Apple's App Store privacy requirements, here is the accurate nutrition label information:

### Data Not Collected
Munin does not collect any data from you.

### Data Linked to You
None.

### Data Not Linked to You
None.

### Data Used to Track You
None.

---

## Premium / Managed Service Tier

A future optional premium tier may provide managed LLM API access and encrypted cloud memory sync. If you use the premium tier:

- **Managed API proxy**: Your messages are routed through our proxy to the LLM provider. We do not log, store, or inspect message content. The proxy exists solely to authenticate requests using our bulk API credentials on your behalf.
- **Cloud memory sync**: If enabled, your on-device memories are end-to-end encrypted before leaving your device and stored in encrypted form on our sync servers. We cannot read your memories. Encryption keys are derived from your device and are never transmitted to us.
- **Account data**: The premium tier requires a minimal account (email address) for subscription management. We do not use this for marketing or share it with third parties.
- **You can opt out at any time**: Disabling cloud sync deletes your encrypted data from our servers. Cancelling the subscription reverts you to the free BYOK tier with no data loss — your on-device data is unaffected.

The free BYOK tier described above remains fully functional with zero data collection. The premium tier is strictly additive.

---

## Changes to This Policy

If the privacy policy changes materially (e.g., if a future version adds optional cloud sync), an updated policy will be published with a new "Last updated" date and changes will be noted in the app's release notes.

---

## Contact

For privacy questions or concerns, open an issue on the GitHub repository.

---

*This privacy policy applies to the Munin iOS application. It does not apply to your chosen LLM provider's services, which have their own separate privacy policies.*
