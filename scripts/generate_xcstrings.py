#!/usr/bin/env python3
"""
Generate Localizable.xcstrings from individual language JSON files.

Usage:
    python generate_xcstrings.py

This script reads all JSON files from the translations/ directory
and generates VoicrDesktop/Resources/Localizable.xcstrings
"""

import json
import os
from pathlib import Path

SCRIPT_DIR = Path(__file__).parent
TRANSLATIONS_DIR = SCRIPT_DIR.parent / "translations"
OUTPUT_FILE = SCRIPT_DIR.parent / "VoicrDesktop" / "Resources" / "Localizable.xcstrings"


def load_translations():
    """Load all translation JSON files."""
    translations = {}

    for json_file in sorted(TRANSLATIONS_DIR.glob("*.json")):
        lang_code = json_file.stem
        with open(json_file, "r", encoding="utf-8") as f:
            translations[lang_code] = json.load(f)

    return translations


def generate_xcstrings(translations):
    """Generate xcstrings structure from translations."""
    if "en" not in translations:
        raise ValueError("English (en.json) translation file is required")

    # Get all keys from English as the base
    en_strings = translations["en"]

    xcstrings = {
        "sourceLanguage": "en",
        "strings": {},
        "version": "1.0"
    }

    for key in sorted(en_strings.keys()):
        xcstrings["strings"][key] = {
            "localizations": {}
        }

        # Add translations for each language
        for lang_code, lang_strings in translations.items():
            if key in lang_strings:
                xcstrings["strings"][key]["localizations"][lang_code] = {
                    "stringUnit": {
                        "state": "translated",
                        "value": lang_strings[key]
                    }
                }

    return xcstrings


def main():
    print(f"Loading translations from: {TRANSLATIONS_DIR}")
    translations = load_translations()

    if not translations:
        print("Error: No translation files found!")
        return 1

    print(f"Found {len(translations)} language(s): {', '.join(sorted(translations.keys()))}")

    xcstrings = generate_xcstrings(translations)

    print(f"Generated {len(xcstrings['strings'])} string keys")

    # Write output
    OUTPUT_FILE.parent.mkdir(parents=True, exist_ok=True)
    with open(OUTPUT_FILE, "w", encoding="utf-8") as f:
        json.dump(xcstrings, f, indent=2, ensure_ascii=False, sort_keys=False)

    print(f"Written to: {OUTPUT_FILE}")
    return 0


if __name__ == "__main__":
    exit(main())
