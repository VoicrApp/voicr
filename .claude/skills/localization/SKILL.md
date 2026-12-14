---
name: localization
description: Manage localizations for Voicr Desktop — add, remove, or update languages. Use when the user asks about translations, localization, languages, or i18n.
---

# Localization Management

This project uses individual JSON files as the source of truth for localizations. A Python script generates the Xcode String Catalog from them. Never edit `Localizable.xcstrings` manually.

## Key files

- **Source JSON files**: `translations/{lang_code}.json` (e.g., `en.json`, `fr.json`)
- **Generator script**: `scripts/generate_xcstrings.py`
- **Generated output**: `VoicrDesktop/Resources/Localizable.xcstrings`
- **Supported languages list**: `VoicrDesktop/Core/Storage/AppSettings.swift` → `SupportedLanguage.all`

## Adding a language

1. Create `translations/{code}.json` with all keys translated (use `en.json` as reference)
2. Add a `SupportedLanguage` entry to `SupportedLanguage.all` in `AppSettings.swift` — keep alphabetical order by English name (A-Z)
3. Run: `python3 scripts/generate_xcstrings.py`

## Removing a language

1. Delete `translations/{code}.json`
2. Remove the `SupportedLanguage` entry from `SupportedLanguage.all` in `AppSettings.swift`
3. Run: `python3 scripts/generate_xcstrings.py`

## Updating translations

1. Edit the relevant `translations/{code}.json`
2. Run: `python3 scripts/generate_xcstrings.py`

## Rules

- English (`en.json`) is the source language — all keys must exist there
- The generator reads all `*.json` files from the translations directory; the filename stem is the language code
- Never manually edit `Localizable.xcstrings` — always edit the source JSON and regenerate
- `SupportedLanguage.all` controls what appears in the tray dropdown menu — keep it sorted A-Z by English name
- Files in `build/*.lproj/` are build artifacts, not source files
