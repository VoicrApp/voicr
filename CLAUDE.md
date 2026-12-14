# Voicr Desktop (macOS)

Native menu bar app that transforms voice into polished, professional text. Hold FN to record speech, which is transcribed and intelligently rewritten using AI. Detects the active application and applies context-specific writing rules automatically. Also supports text correction via Option+Space hotkey for in-place rewriting of selected text.

**3.0 is free, local and backend-free.** Transcription runs on-device (WhisperKit or Apple Speech); rewriting runs through an AI engine the user picks (Apple Intelligence, Ollama, or a cloud provider with their own key). There is no account, no subscription, no metering and no server. Running without an AI engine is a supported state — the app pastes the raw transcript and disables the features that need one.

**Open source** under the MIT License (`LICENSE`) at [github.com/VoicrApp/voicr](https://github.com/VoicrApp/voicr). The name and icon are not covered by the license (`TRADEMARKS.md`).

## Tech Stack

- **SwiftUI** (100% SwiftUI views), macOS 14.0+ (Sonoma); Apple Speech engine and Apple Intelligence need macOS 26
- **SwiftData** for persistence (6 models: Recording, Note, Rule, Correction, Snippet, AppSettings)
- **XcodeGen** (`project.yml` generates `.xcodeproj`) — regenerate after adding/removing files
- **Async/await + actors** (RecordingService and TranscriptionRuntime are actor-isolated)
- **3 local SPM packages** — VoicrCore, VoicrTranscription, VoicrIntelligence
- **One external dependency:** WhisperKit (pinned exactly)
- **Distribution:** official builds are Developer ID signed and notarized DMGs (team `YPT64JT9Q4`) — **arm64 only from 3.0**. Source builds sign ad-hoc or with the builder's own team (`make dmg TEAM_ID=…`)

## Project Structure

```
Packages/
  VoicrCore/           — VoicrLog, SystemProfile (RAM/OS/locale), EngineError
  VoicrTranscription/  — Whisper + Apple Speech transcribers, WhisperModelManager,
                         TranscriptionEngineRouter, TranscriptionRuntime, language policy (85 tests)
  VoicrIntelligence/   — LLMVendor/Provider/Adapter, 19 adapters, OllamaService, SigV4 (53 tests)
VoicrDesktop/
  App/             — Entry point (VoicrDesktopApp.swift), AppDelegate, AppState, RootView
  Core/
    AI/            — AIEngine (the single rewrite seam), AISettings
    Models/        — DictationResult
    Storage/       — SwiftData @Model definitions (Recording, Note, Rule, Correction, Snippet, AppSettings)
    Services/      — EngineSettings, KeychainStore, SoundService, UpdateService,
                     SettingsManager, ClipboardService, SystemVolumeController,
                     DockIconPreference
    Utils/         — Logging, ToastManager, AppLinks, WindowAccessor, LocalizedKey
  Features/
    Onboarding/    — 7-step setup wizard (+ Steps/ and chrome components)
    AI/            — AIEngineSheet, On-Device/Cloud/Ollama panes, AINotConfiguredBanner
    MenuBar/       — NSStatusItem, icon animation, language filter
    Recording/     — HotKeyManager (CGEvent tap for FN/FN + Control/Opt+Space), RecordingService (AVAudioRecorder)
    Context/       — ContextDetector (active app bundle ID via NSWorkspace)
    Status/        — Main status tab, language picker, hero section, permissions
    History/       — Recording history (SwiftData queries, date grouping, search)
    Notes/         — Saved transcriptions (content-hash deduplication)
    Rules/         — App-specific custom prompts (bundle ID matching)
    Corrections/   — Text correction flow (AX API text selection, floating picker)
    Snippets/      — Text expansion (keystroke buffer, trigger matcher, placeholder resolver)
    Settings/      — Preferences (Transcription / AI Engine / Privacy sections), tab navigation,
                     open-source licenses sheet
    Updates/       — Update modal
    Feedback/      — Feedback sheet (email + GitHub issue link)
  Resources/
    Localizable.xcstrings — String catalog, 27 UI languages
VoicrDesktopTests/       — XCTest files covering App, Core, Features
THIRD_PARTY_NOTICES.md   — Licenses of bundled third-party code; shipped inside the app
docs/adr/                — Architecture Decision Records (`/adr`)
docs/images/             — README icon and screenshots (light/dark, copied from the website)
.github/                 — CI (tests.yml), Dependabot, issue and PR templates
```

## Engines

**There is no backend.** Do not add one, and do not reintroduce an API client.

- **Transcription** — `TranscriptionEngineRouter.resolve()` picks WhisperKit (4 model variants) or Apple Speech (macOS 26) from `UserDefaults`. `TranscriptionRuntime` eagerly prepares the configured engine at startup/setup, repeats an idempotent residency check at recording key-down, and keeps it resident until the engine/model changes or is deleted.
- **AI** — everything that rewrites text goes through `AIEngine.rewrite(text:instruction:)`. 16 vendors across three paths: Apple Intelligence, Ollama, and 14 cloud providers.
- **Never lose the user's words.** Every polish failure path (no engine, provider error, timeout, empty response, guardrail refusal) falls back to the raw transcript.
- **Config keys:** `voicr.transcription.*` and `voicr.ai.*` in `UserDefaults`, read only through `EngineSettings` / `AISettings`. `voicr.app.showInDock` (Show in Dock) is read only through `DockIconPreference`. Secrets go to the **Keychain** (`pro.voicr.desktop.credentials`) and never to `UserDefaults` — a test enforces this.
- **Network surface:** `voicr.pro/version.json` (update check, **official builds only**), `huggingface.co` (model download, on tap only), and the user's configured LLM endpoint. Nothing else.
- **Update check** — the feed URL comes only from the `VOICR_UPDATE_FEED_URL` build setting (Info.plist `VoicrUpdateFeedURL`, read through `AppLinks.updateFeed`). It is empty by default, so Debug and source builds never check for updates. `make dmg` sets it only for the official team.

## Key Hotkeys

| Hotkey | Action | Duration |
|--------|--------|----------|
| Hold FN | Record + transcribe + polish | Hold >300ms, max 180s (configurable) |
| Hold FN + Control | Record + save as note | Same |
| Option+Space | Correct selected text in-place | Instant |

## Build & Test

```
make build            # Debug build
make generate         # Regenerate .xcodeproj (required after adding/removing files)
make test             # App unit tests (xcodebuild)
make test-packages    # Package tests (swift test)
make test-all         # Everything
make reset-onboarding # Replay the setup wizard
make dmg              # arm64 DMG (TEAM_ID=… to sign with your own team)
make release          # clean → dmg → notarize → staple → copy
python3 scripts/check_translations.py  # Translation sources vs. code and catalog
```

CI (`.github/workflows/tests.yml`) runs `check-project`, the translation check, package tests, app tests and an unsigned Release build on every PR. Releases: pushing a `v*` tag runs `.github/workflows/release.yml` (sign, notarize, draft GitHub release, update-feed PR on [VoicrApp/website](https://github.com/VoicrApp/website)) — see `docs/RELEASING.md`. Release notes and the feed come from `CHANGELOG.md` via `scripts/release_notes.py` and `scripts/version_json.py`.

## Data Models (SwiftData)

- **Recording** — id, content, createdAt, language, appliedRuleId?, contextApp?
- **Note** — id, content, createdAt, sourceRecordingId?, contentHash (MD5 dedup)
- **Rule** — id, name, target (bundle ID), prompt, isEnabled
- **Correction** — id, name, prompt, isEnabled
- **Snippet** — id, trigger, expansion, isEnabled
- **AppSettings** — language, recentLanguages, defaultPrompt, activationKey, maxRecordingDuration, audioFeedback, launchAtLogin, resultsWindowPositionRaw, themeRaw, onboardingCompleted, skipPolishingForDefault, autoCopyToClipboard, muteAudioWhileRecording, snippetsEnabled

Engine/model config is **not** in SwiftData — it lives in `UserDefaults` (see Engines above), so the 2.x → 3.0 upgrade needs no schema migration.

Store location: `~/Library/Application Support/VoicrDesktop/VoicrDesktop.sqlite`

## Localization

- String catalogs (`Localizable.xcstrings`) with 27 UI languages; transcription offers up to 100 languages depending on engine and model. There is no user-selectable Auto language; multilingual Whisper detects the source language internally only when English is selected as the translation output
- Translation source JSON in `/translations/` (one file per language)
- Scripts: `scripts/generate_xcstrings.py`, `scripts/check_translations.py`
- Usage: `String(localized: "key_name")` — literals only. For keys known at runtime use `String(localizedKey:)`

## Documentation (auto-update required)

All documentation is Markdown in this repository:
- **README.md** — what Voicr is, download, build from source
- **SPEC.md** — full technical specification
- **CHANGELOG.md** — user-visible changes per release ([Keep a Changelog](https://keepachangelog.com/))
- **CONTRIBUTING.md** — setup, tests, translations, PR rules
- **docs/adr/** — Architecture Decision Records, filed with `/adr`

**After completing any implementation work that changes features, data models, hotkeys, permissions, languages, settings, network surface, build process, or project structure, run `/docs` to update all affected documentation.** This is not optional — stale docs mislead future agents and developers. Skip only for pure refactors or test-only changes with no behavior impact.

## Contributing

- Issues and pull requests on [GitHub](https://github.com/VoicrApp/voicr). Security reports go through private vulnerability reporting (`SECURITY.md`), never public issues.
- Every commit carries a DCO sign-off (`git commit -s`).
- Never commit signing material, API keys, or a `project.pbxproj` with a `DEVELOPMENT_TEAM` set — `make check-project` catches the last one.
