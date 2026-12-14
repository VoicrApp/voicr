# Contributing to Voicr

Thanks for helping. Bug reports, translations, fixes and features are all welcome. This page covers what you need to get a change merged.

## Ground rules

These are the project's non-negotiables. A pull request that breaks one won't be merged, however good the rest is. If you think one should change, open an issue first.

- **No backend.** Voicr has no server, account or telemetry. Don't add an API client or analytics.
- **Never lose the user's words.** Every failure while polishing (no engine, provider error, timeout, empty response, refusal) falls back to the raw transcript.
- **Secrets go to the Keychain only.** API keys never go to `UserDefaults`, files or logs. A test enforces this.
- **The network surface is fixed:** the update feed (official builds only), `huggingface.co` for model downloads the user starts, and the LLM endpoint the user configured. Nothing else.
- **Every UI string is localized** into all 27 languages (see [Translations](#translations)).

[CLAUDE.md](CLAUDE.md) describes the architecture and the rest of the conventions. It's written for AI coding agents, and it's the quickest overview for humans too.

## Setup

1. Install Xcode 26 or later and XcodeGen 2.44.1 or later: `brew install xcodegen`.
2. Clone the repository and run `make open`. This generates `VoicrDesktop.xcodeproj` from `project.yml` and opens it.
3. Build and run (Cmd+R, or `make build`). Builds sign ad-hoc; you don't need an Apple Developer account.

Read [Building from source](README.md#building-from-source) before you run a build. A source build shares settings and data with an installed copy of Voicr, and macOS may ask for Accessibility permission again after a rebuild.

## Making a change

- **Edit `project.yml`, not the Xcode project.** `VoicrDesktop.xcodeproj` is generated. After adding or removing files, run `make generate`. Before committing, run `make check-project`: it fails if the committed project doesn't match `project.yml`, including when Xcode has written your signing team into it.
- **Run the tests:** `make test-all` runs the package tests and the app tests. Add tests for new behavior; the app suite is XCTest, the packages use swift-testing.
- **Update the docs** your change affects: README.md, SPEC.md (the technical reference), and an entry under `Unreleased` in CHANGELOG.md for anything users will notice.
- **Record architecture decisions** in [docs/adr/](docs/adr/).

## Translations

UI strings live in `translations/<language>.json`, one file per language. `en.json` is the source. Never edit `Localizable.xcstrings` by hand.

1. Add or change the key in `translations/en.json` and in every other language file.
2. Run `python3 scripts/generate_xcstrings.py` to rebuild the string catalog.
3. Run `python3 scripts/check_translations.py`. It checks that every language has every key, that the placeholders match, and that the code and catalog agree.

Native speakers fixing an existing translation are very welcome. Edit the JSON file and run the two scripts.

## Pull requests

- Keep a pull request to one change. Describe what changed and why, and how you tested it. Add screenshots for UI changes.
- CI runs `check-project`, the translation check, all tests and an unsigned Release build. It has to pass.
- **Sign off every commit** (`git commit -s`). This certifies the [Developer Certificate of Origin](https://developercertificate.org/): you wrote the change or have the right to submit it under the project's MIT License.
- Don't commit signing material, API keys, or a `project.pbxproj` with a `DEVELOPMENT_TEAM` set.

## Reporting bugs and security issues

Use the bug report form in [Issues](https://github.com/VoicrApp/voicr/issues/new/choose). Include your macOS version, Mac model, Voicr version, and the transcription and AI engines you use. Report security issues privately; see [SECURITY.md](SECURITY.md).

## Releases

Maintainers cut releases by pushing a version tag; the Release workflow builds, signs, notarizes and drafts the GitHub release. See [docs/RELEASING.md](docs/RELEASING.md). Official builds are signed with the project's Developer ID and are the only builds that check for updates.
