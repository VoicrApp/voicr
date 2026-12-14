<p align="center">
  <img src="docs/images/icon.png" alt="Voicr app icon" width="128" height="128">
</p>

<h1 align="center">Voicr: free, open-source dictation for Mac</h1>

<p align="center">
  <strong>Hold FN, speak, release. Polished text appears in any app on your Mac.</strong><br>
  On-device speech-to-text · your choice of AI, or none · no account, no subscription
</p>

<p align="center">
  <a href="https://github.com/VoicrApp/voicr/releases/latest"><img src="https://img.shields.io/github/v/release/VoicrApp/voicr?label=download&color=2ea44f" alt="Download the latest Voicr release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT License"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B%20·%20Apple%20Silicon-black?logo=apple" alt="macOS 14 or later on Apple Silicon">
  <a href="https://github.com/VoicrApp/voicr/actions/workflows/tests.yml"><img src="https://github.com/VoicrApp/voicr/actions/workflows/tests.yml/badge.svg" alt="Tests"></a>
</p>

<p align="center">
  <a href="https://github.com/VoicrApp/voicr/releases/latest"><strong>Download for Mac</strong></a> ·
  <a href="https://voicr.pro">Website</a> ·
  <a href="#faq">FAQ</a> ·
  <a href="#building-from-source">Build from source</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/main-dark.webp">
    <img src="docs/images/main-light.webp" alt="Voicr main window on macOS. The Status screen shows the fn key marked Ready, the hint 'Hold fn to dictate, Control + fn to save a note', and recent dictations. The sidebar lists History, Notes, Rules, Corrections, Snippets and Settings." width="760">
  </picture>
</p>

**Voicr is a free, open-source dictation app for macOS.** Hold the FN key, speak, and release: Voicr transcribes your speech, cleans it up with AI, and types the result into whatever app you're using, whether that's Mail, Slack, Notes, your browser or your code editor. Speech-to-text runs on your Mac with [Whisper](https://github.com/argmaxinc/WhisperKit) or Apple Speech. Rewriting uses the AI engine you choose: Apple Intelligence, a local Ollama model, or a cloud provider you hold the API key for. You can also skip AI entirely. There's no account, no subscription and no Voicr server.

It's an open-source alternative to Wispr Flow, Superwhisper and Apple's built-in Dictation, released under the MIT License.

## At a glance

| | |
|---|---|
| **Price** | Free. No subscription, plans or usage limits |
| **License** | Open source, [MIT](LICENSE) |
| **Platform** | macOS 14 Sonoma or later, Apple Silicon (M-series) Macs |
| **Speech-to-text** | On-device: WhisperKit (4 Whisper models, 460 MB – 3 GB) or Apple Speech (macOS 26, no download) |
| **AI rewriting** | Optional: Apple Intelligence, Ollama, or 14 cloud providers with your own key |
| **Languages** | Up to 100 dictation languages, depending on the model. The app is available in 27 languages |
| **Account** | None |
| **Your audio** | Never leaves your Mac |

## Why Voicr

- **Private by default.** Transcription always runs on your Mac. Audio is never uploaded. With Apple Intelligence or Ollama, your text stays on the Mac too.
- **Free, and it stays free.** No trial, no word limit, no account to create. The source is on GitHub under the MIT License, so anyone can check what Voicr does.
- **Your AI, or none.** Use Apple Intelligence, a local model through Ollama, or your own key for OpenAI, Anthropic Claude, Google Gemini and 11 more. If you don't set up an AI engine, Voicr pastes the raw transcript.
- **Works in every app.** Voicr types where your cursor is, so there's nothing to copy back and forth and no plugin to install.
- **Writes the way each app needs.** Set different instructions per app, such as formal for Mail or short and casual for Slack.

## How it works

1. **Hold FN and speak.** A panel in the top-right corner shows a live waveform and a timer.
2. **Release FN.** Voicr transcribes the recording on your Mac, then polishes it with your AI engine.
3. **The text appears** in the app you were typing in. It's also saved to your history and, unless you turn this off, copied to the clipboard.

| Shortcut | What it does |
|----------|--------------|
| **Hold FN** | Dictate: record, transcribe, polish and paste |
| **Hold FN + Control** | Record and save as a note |
| **Option + Space** | Rewrite the selected text in place, in any app |

## Features

### Voice dictation in any Mac app
- **Push-to-talk with the FN key.** Hold for more than 300 ms to start, so a quick tap does nothing.
- **Dictation panel.** Shows every stage (listening, transcribing, polishing), then the final text with Copy. You can see it working even with sounds off and the menu bar icon hidden.
- **Pure dictation mode.** Skip AI polishing to get the raw transcript.
- **Menu bar app.** The Dock icon is optional.

### AI rewriting and text correction
- **AI polishing.** By default, Voicr rewrites what you said clearly and professionally. Edit the default instruction to change the style.
- **Rules for each app.** Write a different instruction for each app. Voicr detects the app you're typing in and applies its rule.
- **Text correction with Option+Space.** Select text anywhere, press Option+Space, pick a correction style, and Voicr replaces the text in place.

### Notes, history and snippets
- **History.** Every dictation is saved and searchable, grouped by date.
- **Notes.** Hold FN + Control to save a thought without pasting it anywhere.
- **Snippets (text expansion).** Type a short trigger such as `addr` and Voicr expands it to the full text. Snippets support `{date}`, `{time}` and `{clipboard}` placeholders and work in any app, with or without AI.

### Languages and translation
- **Up to 100 dictation languages** with multilingual Whisper models. With Apple Speech, you get the languages macOS has installed.
- **Speak any language, get English.** With a multilingual Whisper model, select English and speak another language. Voicr types the English translation.
- **The app is translated into 27 languages:** Chinese, Czech, Danish, Dutch, English, Finnish, French, German, Greek, Hebrew, Hindi, Hungarian, Indonesian, Italian, Japanese, Korean, Norwegian, Polish, Portuguese, Romanian, Russian, Spanish, Swedish, Thai, Turkish, Ukrainian and Vietnamese.

## Supported AI engines

AI is optional. Pick one engine in **Settings → AI Engine**. It becomes active only after its connection test passes.

| Runs on | Engines |
|---------|---------|
| **Your Mac** | Apple Intelligence (macOS 26), [Ollama](https://ollama.com) with any model you've installed |
| **Cloud, with your own key** | OpenAI, Anthropic Claude, Google Gemini, xAI Grok, Groq, DeepSeek, Mistral, OpenRouter, Fireworks AI, Together AI, AWS Bedrock, Azure OpenAI, any OpenAI-compatible endpoint, any Anthropic-compatible endpoint |

API keys are stored in the macOS Keychain and sent only to the provider you chose.

## Privacy: what leaves your Mac

| Data | Where it goes |
|------|---------------|
| Your voice (audio) | Nowhere. Transcribed on your Mac |
| Transcribed text | Nowhere with Apple Intelligence, Ollama or no AI. With a cloud provider, it goes directly to that provider, under your key |
| Whisper models | Downloaded from Hugging Face, only when you click Download |
| Update check | Official builds fetch a version file from voicr.pro. Builds from source never do |

There is no analytics, telemetry or account. Settings → Privacy shows what leaves your Mac with your current setup.

## Download and install

1. Download the signed, notarized DMG from [GitHub Releases](https://github.com/VoicrApp/voicr/releases/latest) or [voicr.pro](https://voicr.pro).
2. Drag Voicr into Applications and open it.
3. The setup wizard walks you through permissions, a transcription model and, if you want one, an AI engine.

**Requirements**
- macOS 14.0 Sonoma or later
- An **Apple Silicon Mac** (M1 or later). From 3.0, Voicr is Apple Silicon only, because local transcription runs on the Neural Engine
- macOS 26 for the Apple Speech engine and Apple Intelligence

**Permissions**

| Permission | Why |
|------------|-----|
| **Microphone** | Recording your voice |
| **Accessibility** | The FN and Option+Space shortcuts, pasting into the active app, reading selected text, snippet expansion |

App Sandbox is off, because the Accessibility API requires that. Hardened Runtime is on.

## FAQ

### Is Voicr really free?
Yes. Voicr is free and open source under the MIT License, with no subscription, account or usage limits. If you choose a cloud AI provider, that provider bills you for your own API usage. Apple Intelligence and Ollama cost nothing.

### Does Voicr work offline?
Yes. Transcription always runs on your Mac. With Apple Intelligence or a local Ollama model, polishing does too, so dictation works without an internet connection once your Whisper model is downloaded. Without an AI engine, Voicr pastes the raw transcript, and notes, snippets, history and search all still work.

### Does my voice or text leave my Mac?
Your audio never does. Your text leaves only if you choose a cloud AI provider, and then it goes straight to that provider. Voicr has no server in between.

### Which AI providers does Voicr support?
Apple Intelligence and Ollama run on your Mac. In the cloud, Voicr supports OpenAI, Anthropic Claude, Google Gemini, xAI Grok, Groq, DeepSeek, Mistral, OpenRouter, Fireworks AI, Together AI, AWS Bedrock, Azure OpenAI, and any OpenAI- or Anthropic-compatible endpoint, all with your own API key.

### Which speech-to-text models does Voicr use?
WhisperKit runs OpenAI's Whisper models on the Apple Neural Engine. There are four to choose from: Small and Medium in English-only versions, plus multilingual Small and Large Turbo. On macOS 26 you can use Apple's on-device Speech engine instead, which needs no download.

### Which Macs does Voicr run on?
Apple Silicon Macs (M1 and later) with macOS 14 Sonoma or later. Intel Macs are not supported.

### How is Voicr different from Apple Dictation, Wispr Flow or Superwhisper?
Voicr combines local transcription with AI rewriting from a provider you choose, and lets you skip AI altogether. Its rules write differently for each app, and Option+Space corrects text you've already written. Voicr is open source, so you can read exactly what it does with your voice and text. It's free, with no account.

### Can I use Voicr in another language?
Yes. Multilingual Whisper models transcribe up to 100 languages, and the app itself is translated into 27. Speak another language with English selected, and Voicr types the English translation.

## Building from source

You need Xcode 26 or later (the Apple Speech and Apple Intelligence code uses the macOS 26 SDK) and [XcodeGen](https://github.com/yonaskolb/XcodeGen) 2.44.1 or later (`brew install xcodegen`). You don't need an Apple Developer account.

```bash
git clone https://github.com/VoicrApp/voicr.git
cd voicr
make open     # generates VoicrDesktop.xcodeproj from project.yml and opens it
make build    # or press Cmd+R in Xcode
```

The Xcode project is generated from `project.yml`. Regenerate it with `make generate` whenever you add or remove a source file, and run `make check-project` before committing.

**Signing.** Local builds sign ad-hoc, because `DEVELOPMENT_TEAM` is empty in `project.yml`. Don't commit a team ID: `make check-project` fails if the project differs from `project.yml`. To sign a distributable build with your own Developer ID team, run `make dmg TEAM_ID=ABCDE12345`. If you distribute a fork, give it its own name, icon and bundle identifier (see [TRADEMARKS.md](TRADEMARKS.md)).

Things to know about source builds:

- **They share the official app's data.** A source build uses the same bundle ID (`com.voicr-desktop.app`), so it reads the same settings, history, notes and Keychain items as an installed copy of Voicr. Quit the official app before running yours.
- **Permissions may need granting again.** Ad-hoc signatures change on every build, so macOS can silently drop the Accessibility permission. If the FN hotkey stops responding, run `make reset-permissions` and grant access again.
- **They don't check for updates.** The update feed comes from the `VOICR_UPDATE_FEED_URL` build setting, which only official builds set. To test the update flow against a local copy of the website, build with `VOICR_UPDATE_FEED_URL=http://localhost:3000/version.json`.
- **Use one builder.** If you build from both Xcode and the command line, the app and test bundles can end up signed by different identities, which fails at launch with "mapping process and mapped file have different Team IDs". Run `make clean` and stick to one builder.

### Make targets

```bash
make build             # Debug build
make test              # App unit tests (xcodebuild)
make test-packages     # Package tests (swift test)
make test-all          # Everything
make generate          # Regenerate the .xcodeproj from project.yml
make check-project     # Verify the generated project is committed
make open              # Generate + open in Xcode
make reset-onboarding  # Replay the setup wizard
make reset-permissions # Reset TCC entries for the app
make dmg               # arm64 DMG (official team; TEAM_ID=… for your own)
make notarize          # Notarize with Apple (NOTARY_PROFILE=… for your own)
make staple            # Staple notarization ticket
make release           # Full pipeline: clean -> dmg -> notarize -> staple -> copy (local fallback)
```

Voicr is written in Swift and SwiftUI, with SwiftData for storage, and is split into three local Swift packages: `VoicrCore`, `VoicrTranscription` (WhisperKit and Apple Speech) and `VoicrIntelligence` (the AI providers). [CLAUDE.md](CLAUDE.md) maps the project structure and [SPEC.md](SPEC.md) is the full technical specification.

## Documentation

- [SPEC.md](SPEC.md): full technical specification, including settings keys and the network surface
- [CHANGELOG.md](CHANGELOG.md): changes in each release
- [CONTRIBUTING.md](CONTRIBUTING.md): setup, tests, translations and pull requests
- [docs/RELEASING.md](docs/RELEASING.md): how official releases are built, signed, notarized and published
- [docs/adr/](docs/adr/): Architecture Decision Records
- [CLAUDE.md](CLAUDE.md): ground rules and project structure, for AI coding agents and humans alike

## Contributing and security

Bug reports, translations and pull requests are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) first. Report security issues privately as described in [SECURITY.md](SECURITY.md), not in public issues.

If Voicr is useful to you, a star on GitHub helps other people find it.

## Acknowledgments

On-device transcription is powered by [WhisperKit](https://github.com/argmaxinc/WhisperKit) from Argmax, running OpenAI's [Whisper](https://github.com/openai/whisper) models. Third-party components and their licenses are listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## License

Voicr is released under the [MIT License](LICENSE). Copyright © 2026 Aleks Shelestov.

The Voicr name, logo and icon are not covered by the license; see [TRADEMARKS.md](TRADEMARKS.md).
