# Voicr Desktop for macOS

Hold FN, speak, release, and Voicr types polished text into whatever app you're in. A free, open-source menu bar app for dictation, AI rewriting and in-place text correction.

**Voicr runs entirely on your Mac.** No backend, no account, no subscription. Transcription is local (WhisperKit or Apple Speech); rewriting goes through an AI engine you choose — Apple Intelligence, a local Ollama model, or a cloud provider you hold the key for — or none at all.

## Download

Download the signed, notarized app from [GitHub Releases](https://github.com/VoicrApp/voicr/releases/latest) or [voicr.pro](https://voicr.pro). It needs an Apple Silicon Mac with macOS 14 or later.

To build it yourself, see [Building from source](#building-from-source).

## Features

- **Menu Bar App**: Lives in the tray, always accessible. The Dock icon is optional (Settings → General → Show in Dock, on by default)
- **FN Key Recording**: Hold FN to record, release to process
- **Dictation Panel**: A top-right panel shows every dictation stage (a live waveform and timer while you speak, then transcribing, then polishing), then reveals the final text with Copy/Close. You can see it working even with sounds off and the menu bar icon hidden
- **Local Transcription**: WhisperKit (4 models, 460 MB – 3 GB) or Apple's on-device Speech engine (macOS 26, no download)
- **Your Choice of AI**: Apple Intelligence · Ollama · 14 cloud providers — or none at all
- **Text Correction**: Select text, press Option+Space, pick a correction style — text is replaced in-place
- **Snippets / Text Expansion**: Type a short trigger (e.g. `addr`) followed by space or punctuation — Voicr replaces it with the full expansion text. Works in any app; supports `{date}`, `{time}`, `{clipboard}` placeholders
- **Context-Aware Rules**: Custom prompts for different apps (matched by bundle ID)
- **Pure Dictation Mode**: Skip polishing to get raw transcription
- **Instant Translation**: With a multilingual Whisper model, select English and speak another language — translation turns on automatically
- **History & Notes**: Track all recordings and save favorites
- **Up to 100 Languages**: Depending on the engine and model in use

Voicr works without an AI engine: dictation, notes, snippets, history and search all function, and it pastes the raw transcript. Polishing, Rules and Corrections switch off and say so in the UI.

## Requirements

- macOS 14.0 Sonoma or later
- **Apple Silicon Mac** (arm64 only from 3.0 — local transcription needs the Neural Engine)
- macOS 26 additionally required for the Apple Speech engine and Apple Intelligence

## Building from source

You need Xcode 26 or later (the Apple Speech and Apple Intelligence code uses the macOS 26 SDK) and [XcodeGen](https://github.com/yonaskolb/XcodeGen) 2.44.1 or later (`brew install xcodegen`). You don't need an Apple Developer account.

### 1. Generate Xcode Project

The project uses [XcodeGen](https://github.com/yonaskolb/XcodeGen). Generate the `.xcodeproj` from `project.yml`:

```bash
make generate     # or: xcodegen generate --no-env
```

Regenerate whenever you add or remove a source file — `project.yml` globs directories, so new files are not in the project until you do.
Run `make check-project` before committing to verify the checked-in project is exactly the environment-independent XcodeGen output. The project requires XcodeGen 2.44.1 or newer.

### 2. Open in Xcode

```bash
make open         # generates, then opens
```

### 3. Signing

Nothing to configure for local builds: `DEVELOPMENT_TEAM` is empty in `project.yml`, so builds sign ad-hoc and run on your own Mac. Don't commit a team ID — `make check-project` fails if the project differs from `project.yml`.

To sign a distributable build with your own Developer ID team, pass it to make: `make dmg TEAM_ID=ABCDE12345`. If you distribute a fork, give it its own name, icon and bundle identifier (see [TRADEMARKS.md](TRADEMARKS.md)).

Things to know about source builds:

- **They share the official app's data.** A source build uses the same bundle ID (`com.voicr-desktop.app`), so it reads the same settings, history, notes and Keychain items as an installed copy of Voicr. Quit the official app before running yours.
- **Permissions may need granting again.** Ad-hoc signatures change on every build, so macOS can silently drop the Accessibility grant. If the FN hotkey stops responding, run `make reset-permissions` and grant access again.
- **They don't check for updates.** The update feed comes from the `VOICR_UPDATE_FEED_URL` build setting, which only official builds set. To test the update flow against a local copy of the website, build with `VOICR_UPDATE_FEED_URL=http://localhost:3000/version.json`.

> If you build from both Xcode and the CLI If you build from both Xcode and the CLI you can end up with app and test bundles signed by different identities, which fails at launch with "mapping process and mapped file have different Team IDs". `make clean` and one builder fixes it.

### 4. Build & Run

```bash
make build    # or press Cmd+R in Xcode
```

## Build Commands

```bash
make build             # Debug build
make test              # App unit tests (xcodebuild)
make test-packages     # Package tests (swift test, both packages)
make test-all          # Everything
make generate          # Regenerate the .xcodeproj from project.yml
make check-project     # Verify the generated project is committed
make open              # Generate + open in Xcode
make reset-onboarding  # Clear onboardingCompleted to replay the wizard
make reset-permissions # Reset TCC entries for the app
make dmg               # arm64 DMG (official team; TEAM_ID=… for your own)
make notarize          # Notarize with Apple (NOTARY_PROFILE=… for your own)
make staple            # Staple notarization ticket
make release           # Full pipeline: clean -> dmg -> notarize -> staple -> copy (local fallback)
```

## Project Structure

```
Packages/                  — local SPM packages, engine code, no user-facing English
  VoicrCore/               — VoicrLog, SystemProfile (RAM/OS/locale), EngineError
  VoicrTranscription/      — Whisper + Apple Speech transcribers, model manager,
                             engine router, runtime, language policy, audio loading
  VoicrIntelligence/       — LLMVendor/Provider/Adapter, 19 adapters, OllamaService,
                             SigV4 signing, retry
VoicrDesktop/
  App/             — Entry point (VoicrDesktopApp.swift), AppDelegate, AppState, RootView
  Core/
    AI/            — AIEngine (the single rewrite seam), AISettings
    Models/        — DictationResult
    Storage/       — SwiftData models (Recording, Note, Rule, Correction, Snippet, AppSettings)
    Services/      — EngineSettings, KeychainStore, SoundService, UpdateService,
                     SettingsManager, ClipboardService, SystemVolumeController,
                     DockIconPreference
    Utils/         — Logging, ToastManager, AppLinks, WindowAccessor, LocalizedKey
  Features/
    Onboarding/    — 7-step setup wizard + chrome components
    AI/            — engine sheet, On-Device/Cloud/Ollama panes, no-AI banner
    MenuBar/       — NSStatusItem, icon animation, language filter
    Recording/     — HotKeyManager (CGEvent tap), RecordingService (AVAudioRecorder)
    Context/       — ContextDetector (active app bundle ID via NSWorkspace)
    Status/        — Main status tab, language picker, permissions
    History/       — Recording history (date grouping, search)
    Notes/         — Saved transcriptions (content-hash deduplication)
    Rules/         — App-specific custom prompts
    Corrections/   — Text correction (AX API text selection, floating picker)
    Snippets/      — Text expansion engine (keystroke buffer, trigger matcher,
                     placeholder resolver, CRUD UI)
    Settings/      — Preferences (Transcription, AI Engine, Privacy sections), tab navigation,
                     open-source licenses sheet
    Updates/       — Update modal
    Feedback/      — Feedback sheet (email, or a GitHub issue)
  Resources/
    Localizable.xcstrings — String catalog, 27 UI languages
VoicrDesktopTests/       — 44 XCTest files
translations/            — Translation sources, one JSON file per UI language
scripts/                 — String catalog generator and checker, DMG script, release notes and update feed
docs/adr/                — Architecture Decision Records
THIRD_PARTY_NOTICES.md   — Licenses of bundled third-party code (shipped in the app)
```

## Permissions

| Permission | Purpose |
|------------|---------|
| **Microphone** | Audio recording |
| **Accessibility** | Global hotkeys (CGEvent tap), auto-paste, reading selected text, snippet expansion |

App Sandbox is **OFF** (required for Accessibility API). Hardened Runtime is **ON**.

## Configuration

There is no API to configure. Engine settings live in `UserDefaults` under `voicr.transcription.*` and `voicr.ai.*` — see [SPEC.md](SPEC.md) for the key list. Nothing outside `EngineSettings` / `AISettings` reads them directly. The one app preference there, `voicr.app.showInDock`, is read only through `DockIconPreference`.

API keys and other secrets go to the **Keychain** (service `pro.voicr.desktop.credentials`), never to `UserDefaults`. A unit test enforces that.

The only URLs the app knows are in `Core/Utils/AppLinks.swift`: the website, privacy and terms pages, the GitHub repository, and the update feed. The feed comes from the `VOICR_UPDATE_FEED_URL` build setting and is empty in everything but official release builds, so Debug and source builds never contact `voicr.pro`.

## Testing

```bash
make test-all
```

- App suite: 44 XCTest files, target `VoicrDesktopTests`. No UI tests.
- `VoicrCore`: 7 tests, `VoicrTranscription`: 85 tests, `VoicrIntelligence`: 49 tests (swift-testing)

CI runs all of them, plus the translation check, `make check-project` and an unsigned Release build, on every pull request.

## Localization

27 UI languages via String Catalogs. Edit the JSON in `/translations/`, then:

```bash
python3 scripts/generate_xcstrings.py   # rebuild Localizable.xcstrings
python3 scripts/check_translations.py   # verify every locale has every key
```

## Documentation

- [SPEC.md](SPEC.md) — Full technical specification
- [CHANGELOG.md](CHANGELOG.md) — Changes in each release
- [CONTRIBUTING.md](CONTRIBUTING.md) — How to contribute: setup, tests, translations, pull requests
- [docs/RELEASING.md](docs/RELEASING.md) — How official releases are built, signed, notarized and published
- [docs/adr/](docs/adr/) — Architecture Decision Records
- [CLAUDE.md](CLAUDE.md) — Ground rules and structure, for AI coding agents and humans alike

## Contributing and security

Bug reports, translations and pull requests are welcome; read [CONTRIBUTING.md](CONTRIBUTING.md) first. Report security issues privately as described in [SECURITY.md](SECURITY.md), not in public issues.

## License

Voicr is released under the [MIT License](LICENSE). Copyright © 2026 Aleks Shelestov.

The Voicr name, logo and icon are not covered by the license; see [TRADEMARKS.md](TRADEMARKS.md). Third-party components and their licenses are listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
