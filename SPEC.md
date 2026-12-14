# Voicr Desktop for macOS — Product Specification

## Overview

Voicr Desktop is a native macOS menu bar application that transforms voice into polished, professional text. Users hold the FN key to record speech, which is transcribed and intelligently rewritten with context-aware rules. The app also supports in-place text correction via Option+Space.

**As of 3.0, Voicr runs entirely on the user's Mac.** There is no backend, no account, no subscription and no metering. Transcription runs locally (WhisperKit or Apple's on-device Speech engine), and rewriting runs through an AI engine the user chooses and controls — Apple Intelligence, a local Ollama model, or a cloud provider they hold the API key for.

## Core Concept

The app lives in the macOS menu bar; its Dock icon is optional (**Settings → General → Show in Dock**, on by default). Users hold **FN** to record voice, and the app polishes the transcribed text using:

1. **App-specific rules** — custom prompts defined for specific apps (matched by bundle ID)
2. **Default prompt** — fallback when no specific rule matches
3. **Skip polishing** — option to get raw transcription without AI rewriting

After processing, the text is copied to the clipboard, automatically pasted into the active text input. A top-right **dictation panel** shows progress for the whole dictation and then reveals the final text (see [Dictation Panel](#dictation-panel)).

A separate **text correction** flow (Option+Space) lets users select existing text in any app, pick a correction style, and replace it in-place.

### Two independent engines

Voicr 3.0 has two separate engine choices, and they degrade independently:

| | Purpose | Required? |
|---|---|---|
| **Transcription engine** | Speech → text | **Yes.** The app cannot dictate without one |
| **AI engine** | Text → rewritten text | **No.** Without one, Voicr pastes the raw transcript |

"No AI engine" is a supported configuration, not a broken one. Dictation, notes, snippets, history and search all work; polishing, Rules and Corrections are switched off and say so.

---

## User Experience Flow

### Voice Recording (FN Key)

- **Trigger**: Hold FN key (must hold >300ms to activate, prevents accidental triggers)
- **Note mode**: Hold FN + Control to record and save as a note instead of a regular recording
- **Visual feedback**: Menu bar icon animates to recording state, and the dictation panel shows "Listening…" with a live waveform and elapsed timer
- **Audio feedback**: Optional start/stop sounds (configurable)
- **Duration**: unlimited; recording continues while FN is held
- **Release to stop**: Releasing FN ends recording and starts processing

### Text Correction (Option+Space)

- **Trigger**: Press Option+Space with text selected in any app
- **Flow**: Reads selected text via Accessibility API (with Cmd+C fallback), shows floating correction picker, user selects a correction style, result replaces the selected text in-place
- **Requires**: Accessibility permission, and a configured AI engine. Without an engine the panel opens in a "needs AI setup" state rather than reading the selection and failing later

### Snippets / Text Expansion

- **Trigger**: Type a saved snippet trigger (e.g. `addr`) followed by a word-boundary character (space, Tab, Return, or punctuation: `.`, `,`, `;`, `:`, `!`, `?`, `(`, `)`, `[`, `]`, `{`, `}`, `"`, `'`)
- **Flow**: An in-memory rolling buffer of the last 64 typed characters is matched against saved snippets when a boundary character is typed. On match, the trigger + boundary are removed via simulated backspaces, then the expansion and retained boundary (plus a separator space for punctuation) are pasted atomically via the clipboard
- **Placeholders**: `{date}` (locale short date), `{time}` (locale short time), `{clipboard}` (current pasteboard string, captured before the paste)
- **Suppressed**: While `recordingStatus == .recording`, when the master `Snippets enabled` toggle is off, or when no Accessibility permission
- **Buffer resets**: On app focus change, modifier-bearing keystrokes (Cmd / Control / Opt / FN combos), and control keys (arrows, Esc, etc.)
- **Requires**: Accessibility permission (same as FN dictation — no additional permission needed). Needs no AI engine

### Processing Flow

```
User holds FN key
        |
        v
Menu bar icon -> Recording state
Dictation panel -> Listening (waveform + timer)
Engine resolved + readiness checked (before recording, not after)
Audio recording starts (m4a format)
Configured transcription engine is already prepared and resident
        |
        v
User releases FN key
        |
        v
Menu bar icon -> Processing state
Dictation panel -> Transcribing
Transcribe locally (WhisperKit or Apple Speech)
        |
        v
Polish via the configured AI engine
  - dictation panel -> Polishing (raw transcript shown) when polishing will run
  - rule-matched or default prompt
  - skipped when no engine, or when polishing is off
  - any failure falls back to the raw transcript
        |
        v
Copy text to clipboard
Auto-paste into the active text input
Dictation panel -> Final (polished text, Copy/Close)
Save to History
Menu bar icon -> Idle state
```

Two properties of this flow are deliberate:

- **The engine is resolved before recording starts**, so a missing model is reported while the user still has their finger on the key, rather than after they have spoken.
- **The resolution is captured at record start** and reused at stop, so changing engines mid-dictation cannot switch engines under an in-flight transcription.

---

## Onboarding

The app is unusable until a transcription engine is chosen and a model is on disk, so 3.0 ships a setup wizard. It runs in the app's single window; the main window and onboarding are mutually exclusive, driven by `AppState.isOnboarded`.

`isOnboarded` is true only when **both** conditions hold: the user completed setup, *and* a usable transcription engine exists. The second condition catches a 2.x upgrade (those installs never had onboarding, so they have no local model) and the case where someone deleted their model.

### Steps (7)

| # | Step | Content | Skippable |
|---|------|---------|-----------|
| 1 | Welcome | Free, runs on your Mac, no account | — |
| 2 | How it works | Dictation / Notes / Writing Assistant, as tabs | — |
| 3 | Microphone | `AVCaptureDevice` permission | No |
| 4 | Accessibility | Needed for FN capture, auto-paste, Option+Space and snippets | No |
| 5 | Transcription | Engine cards, then the model list with sizes, on-disk badges and RAM gating | No |
| 6 | Language | Engine-aware language list; search appears above 20 options | Auto-skipped |
| 7 | AI engine | On-Device / Cloud / Ollama, then the credential fields for the paths that need them | **Yes** |

Two screens are *conditional branches* rather than steps of their own and share their parent's progress marker: the Whisper model download (inside step 5) and the cloud credential fields (inside step 7).

Step 6 is skipped outright when the chosen engine offers only one language — an English-only Whisper model has nothing to choose.

There is deliberately no "you're all set" step: it was the only screen with no decision on it, and everything it said lives somewhere the user sees more than once.

**Re-entry**: Settings → Setup → "Run setup again", and automatically whenever the configured model is missing from disk.

---

## Transcription

### Engines

| Engine | Requirement | Languages | Download |
|--------|-------------|-----------|----------|
| **WhisperKit** | Apple Silicon | 100 (multilingual models) or English only | 460 MB – 3 GB, once |
| **Apple Speech** | macOS 26 | Whatever the OS reports as installed (~10) | None |

The engine choice lives in `EngineSettings` and is changeable at any time in Settings → Transcription.

### Whisper model catalog

| Model | CoreML variant | Size | Scope | Gated |
|-------|----------------|------|-------|-------|
| Whisper Small (English) | `openai_whisper-small.en` | ~460 MB | English only | — |
| Whisper Medium (English) | `openai_whisper-medium.en` | ~1.5 GB | English only | — |
| Whisper Small | `openai_whisper-small` | ~460 MB | Multilingual | — |
| Whisper Large Turbo | `openai_whisper-large-v3_turbo` | ~3 GB | Multilingual | Requires high RAM |

Models download from `huggingface.co` on explicit user action only, into the app's application-support directory. Settings shows per-model Download / Use / Delete, total disk usage, and a confirmation before deleting.

### Model lifetime

Model load is the expensive part of local transcription — seconds for a Whisper model. `TranscriptionRuntime` manages it:

1. **Prepare before recording** — onboarding verification retains its loaded instance; every later app launch prepares the configured engine immediately after app setup. Recording key-down also performs an idempotent, non-blocking residency check as recovery if the startup load failed or the runtime was unexpectedly cleared.
2. **Keep resident** — the selected model survives between dictations with no idle unload.
3. **Unload only on an explicit configuration change** — switching engine/model, changing Apple Speech language, or deleting the active model releases/replaces it immediately.

Only one model is resident: replacement waits for an in-flight transcription, unloads the old engine,
then prepares the latest selection. Rapid setting changes are revision-guarded so a stale load cannot win.
Deleting the model that is currently active unloads it before removing its files.

### Language availability

The language picker offers exactly what the active engine and model accept, and says why when the list is short:

- **English-only Whisper model** → no picker at all; English, always
- **Apple Speech** → the locales the OS reports installed
- **Multilingual Whisper** → 100 languages, with a search field

There is **no user-selectable Auto language**. Normal transcription always uses the selected language; on short dictation, per-utterance detection guesses wrong often enough to be worse than a fixed choice, and Apple's engine cannot detect at all. A 2.x install with the `"auto"` sentinel stored is migrated to the system language on first launch (`AppSettings.migrateLegacyAutoLanguage`). Whisper source-language detection is used internally only for the automatic translation case below.

### Translate to English

There is no translation setting. `TranscriptionEngineRouter.resolve` automatically runs Whisper's translate task when — and only when — a multilingual Whisper model is active and the effective language is English. English is the output choice, so the decoder detects the spoken source language for that mode and inserts English text.

Apple Speech and English-only Whisper models never translate. The Status header shows the localized **Translation Active** badge only while the derived rule is true, using the same rule as the dictation pipeline.

---

## AI Engines

All AI work goes through one seam — `AIEngine.rewrite(text:instruction:)` — so dictation polishing and Option+Space corrections are engine-agnostic: plain text in, plain text out.

### Paths

| Pane | Vendor | Setup | Text leaves the Mac |
|------|--------|-------|---------------------|
| **On-Device** | Apple Intelligence | None | **No** |
| **Ollama** | Local Ollama daemon | Install Ollama, pull a model | **No** |
| **Cloud** | 14 providers | API key (+ model/endpoint fields for some) | **Yes** |

Cloud vendors: Anthropic, OpenAI, Gemini, xAI, Groq, DeepSeek, Mistral, OpenRouter, Fireworks, Together, Bedrock, Azure OpenAI, Custom OpenAI-compatible, Custom Anthropic-compatible.

### Branded cloud models

The seven branded vendors take only an API key and use one hardcoded model (`<Vendor>Adapter.defaultModelID`). Every Voicr request is built with the `.lowLatency` profile, which turns reasoning off, or down to the lowest level the model allows, because each request sits between key-up and text appearing.

| Vendor | Model | Polish request shaping |
|--------|-------|------------------------|
| Anthropic | `claude-sonnet-5-5` | `thinking: {type: "between_tools"}` (thinking off; also sent on `.quality`), `output_config.effort: "low"` |
| OpenAI | `gpt-6-luna` | `reasoning_effort: "none"` |
| Gemini | `gemini-3.5-flash-lite` | `generationConfig.thinkingConfig.thinkingLevel: "minimal"` |
| xAI | `grok-4.3` | `reasoning_effort: "none"` |
| Groq | `openai/gpt-oss-120b` | `reasoning_effort: "low"` (cannot be disabled); `include_reasoning: false` on every request |
| DeepSeek | `deepseek-flash` | `thinking: {type: "disabled"}` |
| Mistral | `mistral-small-2603` | `reasoning_effort: "none"` |

A replacement model must accept the same off switch: newer Grok models, Gemini 3.6/3.8 Flash and Mistral Large 4 cannot turn reasoning off and would break the shaping above. `RequestShapeTests` pins the models and the shaping together.

Free-text vendors (OpenRouter, Fireworks, Together, Bedrock, Azure OpenAI, Custom) send no vendor-specific fields for unknown models, except OpenRouter's `reasoning: {effort: "low", exclude: true}`.

**No sampling parameters on cloud requests.** No cloud request sends `temperature`, `top_p` or `top_k`: Claude 5.5 models and OpenAI's GPT-6 family return a 400 for them, and Gemini ignores them now and will reject them later. The polisher prompt's rules keep edits faithful. Ollama, which runs local models, keeps `temperature: 0`.

When Ollama has no models, the pane suggests `ollama pull qwen3.5` (9B by default, above the 7.9B small-model warning threshold).

### Selection rules

- **Verify before promoting.** A vendor becomes the live engine only after its connection test passes, so a bad key can never silently degrade the next dictation to raw text.
- **A saved key is not a live engine.** Cloud fields save as they are typed, and the picker marks a vendor ✓ once its fields are complete, but only a passing **Test & Use** switches engines. If the user edits the fields of the cloud vendor on screen in the AI Engine sheet and presses **Done** while that vendor isn't live, the sheet asks **Start using \<vendor\>?** (**Test & Use** / **Later**). A passing test promotes the vendor and closes the sheet; a failing one keeps the sheet open with the reason beside the pane's button. It doesn't ask while a test is already running, for a vendor that was only viewed, or for incomplete fields (`AIEngineSheet.vendorAwaitingActivation`).
- **Test results name the cause.** 401/403 and key-related 400s → invalid credentials; 404 → model unavailable; **402, and OpenAI's 429 with `insufficient_quota`** → no credit ("check its billing settings", never retried, because no retry can succeed); any other 429 → rate limited (retried). Every test outcome is logged at `notice` level under the `ai` category with the vendor's raw value and the result, so it survives in `log show`. Credentials never reach the log: responses that can echo a key map to invalid credentials, which carries no provider text.
- **Apple Intelligence availability is a runtime check, not an OS check.** It can be unavailable on macOS 26 (turned off, ineligible Mac, model still preparing); each reason has its own message and, where applicable, an "Open System Settings" button. It is re-checked when the app activates.
- **Ollama is probed, not assumed** — the pane distinguishes not-running, running-with-no-models, and running-with-models, and offers an action for each.

### Failure behavior

**A polish failure must never lose the user's words.** No engine configured, provider error, timeout, empty response or an Apple Intelligence guardrail refusal all return the raw transcript, which the dictation panel shows as the final text. Corrections leave the selection untouched on failure rather than replacing it with nothing.

### Credential storage

| Data | Store |
|------|-------|
| API keys, AWS secrets | **Keychain**, service `pro.voicr.desktop.credentials`, one item per vendor+field |
| Selected vendor, model IDs, endpoints, regions | `UserDefaults` |

One item per vendor+field means switching vendors does not clobber the previous one's key. A unit test asserts that no secret ever reaches `UserDefaults`.

Items live in the user's **login keychain** (file-based), not the data protection keychain. The data protection keychain requires a keychain-access-group entitlement, which a Developer ID app gets only with a provisioning profile. Voicr ships with neither, and in 3.0–3.2 every write there failed with `errSecMissingEntitlement` (-34018), so cloud keys were never saved. The login keychain needs no entitlement. Access is bound to the app's designated requirement (Team ID + bundle ID), so updates signed with the same Developer ID keep access, and items never sync to iCloud. Ad-hoc signed debug builds may show a one-time access prompt after a rebuild. `KeychainStore` logs every failed operation's `OSStatus` (never the value) under the `settings` category. `KeychainStoreTests` round-trips against the real Keychain.

---

## Menu Bar

### Icon States

| State | Description |
|-------|-------------|
| Idle | Default state, app ready |
| Recording | Animated microphone, actively recording |
| Processing | Dimmed logo with a spinning arc, transcription/polish in progress. The arc is a `CAShapeLayer` on the status bar button, rotated by Core Animation and added once per dictation. Never animate the status item by redrawing its image: on macOS 26 every image change is a fenced scene update to Control Center, and the former 80 ms image spinner stalled the main thread for 10–30 s |
| Completed | Brief success indicator |
| Error | Error indicator |

### Dictation Panel

One borderless, non-activating `NSPanel` in the top-right of the main screen (380 pt wide) lives for the whole dictation and changes state in place. It is always shown and has no setting. `ToastManager` (`Core/Utils/`) owns it. `AppState` drives it through the `DictationPanelPresenting` protocol (`AppState.panel`), which tests replace with a fake.

| State (`DictationPanelState`) | Trigger | Content | Auto-hide | Mouse |
|---|---|---|---|---|
| `listening(isNote:)` | Recorder started | Pulsing dot (red, or purple for notes), "Listening…" / "Recording note…", waveform from `RecordingService.getCurrentAmplitude()` polled every ~50 ms, elapsed timer | — | click-through |
| `transcribing` | FN released | Shimmering placeholder lines | — | click-through |
| `polishing(raw:)` | Transcript ready and `AppState.willPolish(...)` is true | Raw transcript with shimmer | — | click-through |
| `final(ToastMode)` | Pasted / note saved | Final text; Copy + Close on hover | 5 s; paused while hovered; 2 s after hover ends | interactive |
| `message(_, isError:)` | Silence or empty transcript ("Didn't catch that"), `setError`, note save failure | One-line status | 1.5 s (info) / 3 s (error) | click-through |

Rules:

- **Focus.** Before `final`, the panel ignores mouse events and is never key. If it is key when a new dictation starts (the user hovered the previous result), it is ordered out and back in to give up key status, so the paste reaches the user's app.
- **Sizing.** The height follows the card, reported by `onGeometryChange`, with the top edge fixed. The panel grows immediately and shrinks after 400 ms. The hosting view is a fixed 420 pt, pinned to the top, with the card top-aligned. Text scrolls past 300 pt.
- **Reuse.** A new recording while `final` is showing resets the same window to `listening`. `cancelRecording()` dismisses the panel.
- **Animation.** The shimmer, the pulsing dot and the pulsing header icon are Core Animation layer animations (`LayerAnimated` in `DictationPanelComponents.swift`): SwiftUI renders the content once in a nested `NSHostingController` and the render server runs the sweep mask / opacity pulse. Do not use SwiftUI `repeatForever` or repeating `symbolEffect`s in the panel — they re-render on the main thread every frame, and on macOS 26 each frame can block in RenderBox (`RB::SharedSurfaceGroup::wait_for_allocations`) until the window server displays the previous one, which froze dictation for 10–30 s in 3.1.0.
- **Reduce Motion.** Turns off the shimmer, the pulsing dot and the pulsing header icon. The waveform bars still move.
- **FN released during start.** If FN is released while `startRecording()` is still in flight (engine resolve, mic prompt, recorder start), the stop is remembered and replayed once the start finishes, so the recorder and panel never keep running with FN up.
- **FN after an error.** Pressing FN while the status is still `.error` clears the error and starts a new recording.

### Context Menu

Built in `AppDelegate.swift` via NSMenu:

| Item | Shortcut | Description |
|------|----------|-------------|
| Status text | - | Shows current state (disabled, informational) |
| Language | - | Submenu: recent languages (up to 5) + all languages the engine accepts |
| Copy Recent | - | Submenu: last 20 recordings with preview text |
| Save Last to Notes | Cmd+Opt+N | Saves most recent recording as a note |
| Open App | Cmd+O | Opens the main application window |
| Quit | Cmd+Q | Quits the app |

---

## Text Correction Flow

1. User selects text in any app
2. Presses Option+Space
3. If no AI engine is configured, the panel opens in a "needs AI setup" state and stops here
4. `TextReader` reads selected text (AX API first, Cmd+C clipboard fallback)
5. `CorrectionPanel` appears — floating picker showing enabled Correction presets
6. User picks a correction style
7. `AIEngine.rewrite(text:instruction:)` runs it through the configured engine
8. Result replaces the selected text via `ClipboardService.insert()`

### Correction Panel
- Floating NSPanel with list of enabled corrections
- Each correction has a name and prompt
- Managed by `CorrectionService`

---

## Rules System

### Rule Structure

Each rule consists of:
- **Target**: App bundle ID (e.g., `com.tinyspeck.slackmacgap`)
- **Name**: Display name (e.g., "Slack Messages")
- **Prompt**: Custom prompt text
- **Enabled**: Toggle on/off

### Rule Matching

```
App Rule (matched by bundle ID of frontmost app)
    | (if not found)
Default Prompt
```

Context detection uses `NSWorkspace.shared.frontmostApplication?.bundleIdentifier`. No browser URL detection — rules match by app bundle ID only.

Rules need an AI engine to do anything. Without one, the Rules tab shows a banner saying they are not being applied, with a **Set Up** button that opens the AI engine sheet in place.

---

## Snippets System

### Snippet Structure

Each snippet consists of:
- **Trigger**: 2–30 character string with no whitespace and no boundary characters (the chars that fire the expansion)
- **Expansion**: Free-form text (single-line or multi-line) with optional `{date}` / `{time}` / `{clipboard}` placeholders
- **Enabled**: Per-snippet toggle

### Matching

Trigger matching uses **word-boundary** semantics:

- The buffer must end with the trigger string.
- The character immediately preceding the trigger in the buffer must be a boundary character — OR the trigger must be the entire buffer.
- Matching is **case-sensitive** at MVP.
- If multiple snippets match the same buffer, the **longest trigger** wins.

### Expansion Pipeline

1. `SnippetTriggerMatcher.match(buffer:snippets:)` is called when a boundary character is typed.
2. On match, the clipboard string is snapshotted (used for `{clipboard}` resolution).
3. `PlaceholderResolver.resolve(text:now:clipboardString:)` substitutes the three placeholders.
4. `SnippetsService` posts `triggerLength + 1` backspace events (deletes the trigger + the user-typed boundary).
5. `SnippetExpansionPlan` appends the typed boundary to the expansion, normalizes Return to a newline, and adds a separator space after punctuation.
6. `ClipboardService.insert(replacement, appendTrailingSpace: false)` pastes that complete replacement atomically through a promised-text pasteboard item. The service waits until the destination actually requests that text, then restores the ordered byte-for-byte snapshot of every previous item/type in one write. This avoids both the dropped-boundary race and premature restoration when the clipboard contains mixed text, RTF, images, or file URLs.
7. A 100 ms cooldown keeps `SnippetsService.isExpanding` true so generated paste callbacks do not pollute the buffer.

### Master Toggle

`AppSettings.snippetsEnabled` (default `true`) is a global kill switch. When `false`, the engine ignores all keystrokes regardless of per-snippet `isEnabled`. Surfaced as the "Enable Snippets" row in Settings → General.

### Privacy

The engine maintains an in-memory rolling buffer of the last 64 typed characters. The buffer is never persisted, never sent over the network, and is wiped on focus change, modifier-key chords, and after every expansion.

---

## Main Application Window

Accessed via menu bar context menu "Open App" or Cmd+O. Tab-based navigation (900x600 default).

### Tabs

#### 1. Status
- Hero section with app state
- Permissions status (microphone, accessibility)
- A persistent banner when no AI engine is configured, stating what is off
- Recent recordings
- Language picker (sheet), scoped to what the active engine accepts
- Translation info button (only visible when the language is set to English)

#### 2. History
- All recordings grouped by date (Today, Yesterday, Last Week, Last 30 Days, Older)
- Search and filter
- Each entry shows: content, language, applied rule, timestamp, context app

#### 3. Notes
- Saved transcriptions with content-hash deduplication (MD5)
- Grouped by date
- Link to source recording (if applicable)
- Search functionality

#### 4. Rules
- List of app-specific rules
- Add/edit/delete rules
- Enable/disable individual rules
- Rule validation
- "Needs an AI engine" banner when none is configured

#### 5. Corrections
- List of text correction presets
- Add/edit/delete corrections
- Enable/disable individual corrections
- These appear in the Option+Space correction picker
- "Needs an AI engine" banner when none is configured

#### 6. Snippets
- List of text-expansion snippets (trigger + expansion + enabled)
- Add/edit/delete snippets via a sheet editor (trigger TextField + multi-line expansion TextEditor + inline validation)
- Enable/disable individual snippets
- Validation: trigger length 2–30, no whitespace, no boundary chars, expansion non-empty, trigger uniqueness across snippets

#### 7. Settings

Sections in order: General · Transcription · AI Engine · Privacy · Dictation Mode · Default Prompt · Setup · About.

- **General**: Launch at login · Show in Dock (default on; off switches to the `.accessory` activation policy — no Dock icon, not in Command-Tab, the window opens from the menu bar icon; applied immediately and at launch in `applicationWillFinishLaunching`) · Mute audio while recording · Enable snippets
- **Transcription**: engine picker · per-model Download / Use / Delete with sizes and on-disk state · total disk usage. Translation and model retention have no settings; both follow the active engine/model automatically
- **AI Engine**: status row naming the live engine and what it means for the user's text, plus **Change**, which opens a tabbed sheet (On-Device / Cloud / Ollama). **Done** asks before closing on a cloud key that was typed but never tested (see AI Engines → Selection rules)
- **Privacy**: a readout of what leaves the Mac *for the current configuration* — audio, transcribed text, model downloads, update check (shown only in builds that check for updates). The headline claims "nothing you dictate leaves this Mac" only when the configured AI engine is local, and names the provider when it isn't
- **Dictation Mode**: Skip polishing for default
- **Default Prompt**: fallback prompt when no rule matches; disabled with a "needs an AI engine" banner when none is configured
- **Setup**: "Run setup again" — returns to onboarding
- **About**: version, update notice (official builds only), website / privacy / terms links, **Source code** (GitHub repository), **Open-source licenses** (sheet showing the bundled `THIRD_PARTY_NOTICES.md`)
- **Feedback** (sidebar): a mail draft to the support address, plus a **Report a bug on GitHub** link that opens the repository's issue chooser

#### 8. How To Use
In-app guide covering dictation, notes, corrections and snippets.

---

## Technical Architecture

### Technology Stack

| Component | Technology |
|-----------|------------|
| Framework | Swift + SwiftUI (100% SwiftUI views) |
| Minimum OS | macOS 14 Sonoma (Apple Speech engine and Apple Intelligence require macOS 26) |
| Architecture | **Apple Silicon only** (`ARCHS: arm64`) |
| Local Storage | SwiftData |
| Audio Recording | AVFoundation (AVAudioRecorder, m4a) |
| Transcription | WhisperKit (CoreML) or `SpeechAnalyzer` / `SpeechTranscriber` |
| AI rewriting | Apple `FoundationModels`, Ollama HTTP, or a cloud provider's HTTP API |
| Credentials | Keychain (`kSecUseDataProtectionKeychain`, `AfterFirstUnlockThisDeviceOnly`) |
| Global Hotkeys | CGEvent tap (FN, FN + Control, Option+Space) + Carbon API. The tap runs on a dedicated thread (`pro.voicr.desktop.hotkeys`) with its own run loop, never the main thread, so a busy main thread can't stall system-wide keyboard input or get the tap disabled. FN state and the 300 ms hold timer are confined to that thread; callbacks are delivered on the main thread |
| Snippet Engine | Shared CGEvent tap with `onCharacterTyped` / `onTextInputReset` callbacks driving an in-memory keystroke buffer (`SnippetsService`) |
| Text Reading | Accessibility API (AXUIElement) |
| Context Detection | NSWorkspace (frontmost app bundle ID) |
| Menu Bar | NSStatusItem + NSMenu |
| Concurrency | Actors (RecordingService, TranscriptionRuntime), @MainActor |
| Build System | XcodeGen (project.yml) |
| Distribution | Official builds: Developer ID signed (team `YPT64JT9Q4`), notarized and stapled DMG (arm64), built by `.github/workflows/release.yml` on a `v*` tag and published as a GitHub release (`make release` is the local fallback). Source builds sign ad-hoc or with `TEAM_ID=…` |
| License | MIT (`LICENSE`); third-party notices in `THIRD_PARTY_NOTICES.md`, bundled into the app as a resource |

Apple Silicon only from 3.0 on: local transcription needs the Neural Engine to be fast enough for hold-to-dictate, and Apple Intelligence is Apple-Silicon-only regardless.

### Local Swift packages

Engine code lives in three local SPM packages, kept out of the app target so it is testable without a host app and carries no user-facing English.

| Package | Contents | Tests |
|---------|----------|-------|
| `VoicrCore` | `VoicrLog`, `SystemProfile` (RAM / OS / locale), `EngineError` | — |
| `VoicrTranscription` | Whisper + Apple Speech file transcribers, model manager, engine router, runtime, language policy, audio loading | 68 |
| `VoicrIntelligence` | `LLMVendor` / `LLMProvider` / `LLMAdapter`, 19 adapter files, `OllamaService`, SigV4 signing, retry | 39 |

The one external dependency is **WhisperKit**, pinned exactly.

### Data Models

Six SwiftData models. The 2.x → 3.0 upgrade needs no schema migration — History, Notes, Rules, Corrections and Snippets carry over untouched.

#### Recording
```swift
@Model
class Recording {
    var id: UUID
    var content: String           // final text (polished, or raw when no engine)
    var createdAt: Date
    var language: String          // ISO 639-1 code
    var appliedRuleId: UUID?      // Link to rule used
    var contextApp: String?       // Bundle ID of active app
}
```

#### Note
```swift
@Model
class Note {
    var id: UUID
    var content: String
    var createdAt: Date
    var sourceRecordingId: UUID?
    var contentHash: String       // MD5 for dedup
}
```

#### Rule
```swift
@Model
class Rule {
    var id: UUID
    var name: String
    var target: String            // App bundle ID
    var prompt: String
    var isEnabled: Bool
    var createdAt: Date
    var updatedAt: Date
}
```

#### Correction
```swift
@Model
class Correction {
    var id: UUID
    var name: String
    var prompt: String
    var isEnabled: Bool
    var createdAt: Date
    var updatedAt: Date
}
```

#### Snippet
```swift
@Model
class Snippet {
    var id: UUID
    var trigger: String           // 2–30 chars, no whitespace, no boundary chars
    var expansion: String         // free-form, may contain {date} / {time} / {clipboard}
    var isEnabled: Bool
    var createdAt: Date
    var updatedAt: Date
}
```

#### AppSettings
```swift
@Model
class AppSettings {
    var language: String
    var recentLanguages: [String]
    var defaultPrompt: String
    var activationKey: String
    var maxRecordingDuration: Int // legacy migration field; ignored at runtime
    var audioFeedback: Bool
    var launchAtLogin: Bool
    var resultsWindowPositionRaw: String
    var themeRaw: String
    var onboardingCompleted: Bool
    var skipPolishingForDefault: Bool
    var autoCopyToClipboard: Bool
    var muteAudioWhileRecording: Bool
    var snippetsEnabled: Bool     // default true; master kill switch for the snippet engine
}
```

Store location: `~/Library/Application Support/VoicrDesktop/VoicrDesktop.sqlite`

The explicit namespaced store URL is deliberate: the default SwiftData path is shared with other non-sandboxed system processes that also use default configuration, and they will run lightweight migrations on that file.

### Engine configuration (UserDefaults)

Engine and model configuration lives in `UserDefaults`, not the SwiftData store — it is read from non-main-actor engine code, it is not user content, and keeping it out of the store means the 2.x → 3.0 upgrade touches no schema. Nothing outside `EngineSettings` / `AISettings` spells the raw keys.

| Key | Meaning |
|-----|---------|
| `voicr.transcription.engine` | `whisperKit` or `appleSpeech` |
| `voicr.transcription.whisperModel` | Selected variant id |
| `voicr.ai.vendor` | Selected AI vendor, absent when the user skipped AI setup |
| `voicr.ai.ollamaModel` | Selected Ollama model name |
| `voicr.ai.field.<vendor>.<field>` | Non-secret vendor fields (model ids, endpoints, regions) |
| `voicr.app.showInDock` | Bool, default `true` when absent. Show in Dock. Read only through `DockIconPreference`; it lives here rather than in `AppSettings` because it must be applied in `applicationWillFinishLaunching`, before SwiftData is available |

Secrets are **never** written here — see Credential storage above.

---

## Network Surface

Voicr 3.0 makes no network call of its own except the update check, and only official builds make that one. In full:

| Destination | When | Carries |
|-------------|------|---------|
| `voicr.pro/version.json` | Update check, once per day — **official builds only** | Nothing identifying |
| `huggingface.co` | Only when the user taps Download for a Whisper model | Nothing identifying |
| The user's configured LLM endpoint | Only on a rewrite, only for the Cloud path | The text being rewritten |

`localhost` for Ollama and **nothing at all** for Apple Intelligence. With a local AI engine, no dictation ever leaves the Mac.

There is no telemetry, no analytics, no crash reporting and no account.

### Update feed

The feed URL is not in the source code. It comes from the `VOICR_UPDATE_FEED_URL` build setting, which `project.yml` leaves empty, through the Info.plist key `VoicrUpdateFeedURL`. `AppLinks.updateFeed` returns `nil` for an empty, unexpanded (`$(…)`) or non-HTTP(S) value, and then `UpdateService.isEnabled` is false:

- no check runs, and a cached update from an installed official copy (same bundle ID, same `UserDefaults`) is not shown;
- the update notice and the Privacy "Update check" row are hidden.

`make dmg` sets the feed to `https://voicr.pro/version.json` only when `TEAM_ID` is the official team. Debug builds, source builds and forks never contact voicr.pro. To test the update flow against a local website, build with `VOICR_UPDATE_FEED_URL=http://localhost:3000/version.json`.

`version.json` format: `{ "versionNumber": Int (CFBundleVersion), "versionName": String, "changelog": [String], "downloadURL": String }`. An update is offered when `versionNumber` is greater than the running build's `CFBundleVersion`.

---

## Permissions

| Permission | Purpose | When Requested |
|------------|---------|----------------|
| Microphone | Audio recording | Onboarding step 3 |
| Accessibility | Global hotkeys, auto-paste, reading selected text, snippet expansion | Onboarding step 4, polled every 2s until granted |

Accessibility is checked via `AXIsProcessTrusted()` and requested via `AXIsProcessTrustedWithOptions()` with a prompt to open System Settings.

---

## Keyboard Shortcuts

| Shortcut | Action |
|----------|--------|
| Hold FN | Record (dictation mode, hold >300ms) |
| Hold FN + Control | Record (note mode) |
| Option+Space | Trigger text correction on selected text |
| Type trigger + boundary | Expand a saved snippet (any text input field) |
| Cmd+O | Open main app window |
| Cmd+Opt+N | Save last recording to notes |
| Cmd+Q | Quit app |

---

## Localization

The app UI is localized in 27 languages using Swift String Catalogs (`Localizable.xcstrings`). Transcription supports up to 100 languages, depending on the engine and model.

- Translation source JSON files in `/translations/` (one per language)
- Scripts: `scripts/generate_xcstrings.py`, `scripts/check_translations.py`
- Usage: `String(localized: "key_name")`, or `String(localizedKey:)` for keys only known at runtime

### Transcription Languages

The picker offers what the active engine accepts — see *Language availability* above. On a multilingual Whisper model that is all 100 Whisper large-v3-turbo languages: Afrikaans, Albanian, Amharic, Arabic, Armenian, Assamese, Azerbaijani, Bashkir, Basque, Belarusian, Bengali, Bosnian, Breton, Bulgarian, Burmese, Cantonese, Catalan, Chinese, Croatian, Czech, Danish, Dutch, English, Estonian, Faroese, Finnish, French, Galician, Georgian, German, Greek, Gujarati, Haitian Creole, Hausa, Hawaiian, Hebrew, Hindi, Hungarian, Icelandic, Indonesian, Italian, Japanese, Javanese, Kannada, Kazakh, Khmer, Korean, Lao, Latin, Latvian, Lingala, Lithuanian, Luxembourgish, Macedonian, Malagasy, Malay, Malayalam, Maltese, Maori, Marathi, Mongolian, Nepali, Norwegian, Nynorsk, Occitan, Pashto, Persian, Polish, Portuguese, Punjabi, Romanian, Russian, Sanskrit, Serbian, Shona, Sindhi, Sinhala, Slovak, Slovenian, Somali, Spanish, Sundanese, Swahili, Swedish, Tagalog, Tajik, Tamil, Tatar, Telugu, Thai, Tibetan, Turkish, Turkmen, Ukrainian, Urdu, Uzbek, Vietnamese, Welsh, Yiddish, Yoruba.

### Language Initialization

On first launch, the app detects the system language via `Locale.preferredLanguages.first` and sets it if supported, otherwise falls back to English.

---

## Testing

| Suite | Count |
|-------|-------|
| App (`VoicrDesktopTests`, XCTest) | 45 files |
| `VoicrTranscription` (swift-testing) | 85 tests |
| `VoicrIntelligence` (swift-testing) | 53 tests |

```
make test           # app suite via xcodebuild
make test-packages  # both package suites via swift test
make test-all       # everything
```

---

## Future Considerations

- iCloud sync for rules/notes across Macs
- Shortcuts app integration
- Raycast/Alfred extensions
- Multiple prompt versions per rule
- Rule import/export
- Input Source-based language switching (follow macOS keyboard layout via TIS APIs)
- Language Tutor, rebuilt against `@Generable` guided generation on the On-Device path (removed in 3.0 — it was the only feature needing structured rather than plain-text output, and a hand-rolled JSON parser was too failure-prone across engines)

---

## Performance Targets

Local transcription replaces a network round-trip, so the budget moved rather than disappeared.

- Release-to-paste under 3 seconds for a typical dictation after eager engine preparation
- Idle memory includes the selected resident model (approximately 460 MB–3 GB on disk, model-dependent in memory)
- < 1% CPU when idle
- Instant menu bar response
- Engine loading begins at app startup or during onboarding verification, before the first dictation

Targets to be validated on 8 GB / 16 GB / 32 GB Apple Silicon Macs before release.
