# Changelog

All notable changes to Voicr Desktop for macOS are listed here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

## Unreleased

## 3.2.3 — 2026-12-14

### Fixed
- If you enter a cloud AI key in Settings → AI Engine and press Done without testing it, Voicr now asks whether to start using it. Before, the previous engine stayed in use without saying so.
- When your account with an AI provider has no credit, Voicr says so and points you to its billing settings, instead of reporting rate limiting and telling you to try again shortly.

## 3.2.2 — 2026-12-14

### Added
- Voicr is open source under the MIT License.
- Settings → About links to the source code and lists the open-source licenses of the components Voicr includes.
- The Feedback window links to GitHub for bug reports.

### Changed
- Only official builds check for updates. Copies built from source never contact voicr.pro.

### Removed
- The unused `voicr://` link handler left over from the 2.x sign-in.

## 3.2.1 — 2026-12-09

### Fixed
- API keys for cloud AI providers are now saved, so OpenAI, Anthropic, Google Gemini and the other cloud providers can be set up.

### Changed
- Cloud AI providers use their current models, and Groq works again.

## 3.2.0 — 2026-09-30

The first public release of Voicr 3: free and fully local. It includes the 3.0 and 3.1 work, which wasn't released separately.

### Added
- On-device transcription with WhisperKit (four models, 460 MB – 3 GB) or Apple's Speech engine on macOS 26, which needs no download.
- Your choice of AI engine for polishing, Rules and Corrections: Apple Intelligence, a local Ollama model, or one of 14 cloud providers with your own API key. Voicr also works without one, and then pastes the raw transcript.
- A dictation panel that shows listening (with a live waveform and timer), transcribing and polishing as they happen, then the final text with Copy.
- A Show in Dock setting, for keeping Voicr only in the menu bar.
- A new setup wizard.

### Changed
- Voicr is free, with no account, no subscription and no monthly word limit.
- Apple Silicon only.

### Fixed
- Dictation no longer freezes for several seconds while transcribing or polishing.

### Removed
- The account, plans and the Voicr server. Your dictation never leaves your Mac unless you choose a cloud AI provider.
- Language Tutor.
- The Auto language option. Multilingual Whisper models still detect the spoken language when English is selected as the output.
- Support for Intel Macs.
