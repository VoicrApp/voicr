#!/usr/bin/env python3
"""Validate translation sources, Swift usage, placeholders, and the generated catalog."""

import json
import re
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parent.parent
TRANSLATIONS_DIR = ROOT / "translations"
EN_FILE = TRANSLATIONS_DIR / "en.json"
CATALOG_FILE = ROOT / "VoicrDesktop" / "Resources" / "Localizable.xcstrings"
SOURCE_DIR = ROOT / "VoicrDesktop"

FORMAT_TOKEN = re.compile(r"%(?:\d+\$)?(?:lld|ld|d|@)")
NAMED_TOKEN = re.compile(r"\{(?:date|time|clipboard)\}")

LOCALIZED_LITERAL_PATTERNS = (
    re.compile(r'String\(localized:\s*"([^"]+)"'),
    re.compile(r'String\(localizedKey:\s*"([^"]+)"'),
    re.compile(r'LocalizedStringKey\(\s*"([^"]+)"'),
    re.compile(
        r'\b(?:Text|Button|Label|Toggle|Picker|Link)\(\s*'
        r'"([a-z][a-z0-9_]*(?:[^"\n]*))"'
    ),
    re.compile(
        r'\.(?:navigationTitle|alert|confirmationDialog|help|accessibilityLabel|accessibilityHint)'
        r'\(\s*"([a-z][a-z0-9_]*(?:[^"\n]*))"'
    ),
)


def load_json(path: Path) -> dict[str, str]:
    with path.open(encoding="utf-8") as handle:
        data = json.load(handle)
    if not isinstance(data, dict):
        raise ValueError(f"{path}: top-level JSON value must be an object")
    return data


def placeholder_signature(value: str) -> tuple[list[str], list[str]]:
    return sorted(FORMAT_TOKEN.findall(value)), sorted(NAMED_TOKEN.findall(value))


def source_key_exists(raw_key: str, english_keys: set[str]) -> bool:
    if "\\(" not in raw_key:
        return raw_key in english_keys

    prefix = raw_key.split("\\(", 1)[0]
    # A localized interpolation can itself contain a string literal (for
    # example `value ?? ""`), so the lightweight source regex may stop before
    # the closing parenthesis. Counting interpolation openings is sufficient
    # for matching it to the catalog's printf placeholders.
    interpolation_count = raw_key.count("\\(")
    return any(
        key.startswith(prefix) and len(FORMAT_TOKEN.findall(key)) == interpolation_count
        for key in english_keys
    )


def find_source_keys() -> dict[str, list[str]]:
    usages: dict[str, list[str]] = {}
    for source_file in SOURCE_DIR.rglob("*.swift"):
        source = source_file.read_text(encoding="utf-8")
        for pattern in LOCALIZED_LITERAL_PATTERNS:
            for match in pattern.finditer(source):
                raw_key = match.group(1)
                line = source.count("\n", 0, match.start()) + 1
                location = f"{source_file.relative_to(ROOT)}:{line}"
                usages.setdefault(raw_key, []).append(location)
    return usages


def validate_catalog(
    english: dict[str, str], translations: dict[str, dict[str, str]]
) -> list[str]:
    issues: list[str] = []
    try:
        catalog = load_json(CATALOG_FILE)
    except (OSError, ValueError, json.JSONDecodeError) as error:
        return [f"Catalog could not be read: {error}"]

    catalog_strings = catalog.get("strings")
    if not isinstance(catalog_strings, dict):
        return ["Catalog has no valid `strings` object"]

    expected_keys = set(english)
    catalog_keys = set(catalog_strings)
    if missing := sorted(expected_keys - catalog_keys):
        issues.append(f"Catalog missing {len(missing)} key(s): {', '.join(missing)}")
    if extra := sorted(catalog_keys - expected_keys):
        issues.append(f"Catalog has {len(extra)} extra key(s): {', '.join(extra)}")

    for key in sorted(expected_keys & catalog_keys):
        localizations = catalog_strings[key].get("localizations", {})
        for locale, locale_strings in translations.items():
            actual = (
                localizations.get(locale, {})
                .get("stringUnit", {})
                .get("value")
            )
            expected = locale_strings[key]
            if actual != expected:
                issues.append(f"Catalog mismatch: {locale}.{key}")
    return issues


def main() -> int:
    issues: list[str] = []

    try:
        english = load_json(EN_FILE)
    except (OSError, ValueError, json.JSONDecodeError) as error:
        print(f"ERROR: English source could not be read: {error}")
        return 1

    files = sorted(TRANSLATIONS_DIR.glob("*.json"))
    translations: dict[str, dict[str, str]] = {}
    english_keys = set(english)

    for file in files:
        try:
            locale_strings = load_json(file)
        except (OSError, ValueError, json.JSONDecodeError) as error:
            issues.append(f"{file.name}: invalid JSON: {error}")
            continue

        locale = file.stem
        translations[locale] = locale_strings
        locale_keys = set(locale_strings)

        if missing := sorted(english_keys - locale_keys):
            issues.append(f"{file.name}: missing {len(missing)} key(s): {', '.join(missing)}")
        if extra := sorted(locale_keys - english_keys):
            issues.append(f"{file.name}: extra {len(extra)} key(s): {', '.join(extra)}")

        for key in sorted(english_keys & locale_keys):
            value = locale_strings[key]
            if not isinstance(value, str) or not value.strip():
                issues.append(f"{file.name}: `{key}` is empty or not a string")
                continue
            if placeholder_signature(value) != placeholder_signature(english[key]):
                issues.append(
                    f"{file.name}: `{key}` placeholder mismatch "
                    f"{placeholder_signature(english[key])} != {placeholder_signature(value)}"
                )

    for raw_key, locations in sorted(find_source_keys().items()):
        if not source_key_exists(raw_key, english_keys):
            issues.append(
                f"Source localization key missing from en.json: `{raw_key}` "
                f"({', '.join(locations)})"
            )

    if set(translations) == {file.stem for file in files} and not any(
        "missing" in issue or "extra" in issue or "placeholder" in issue
        for issue in issues
    ):
        issues.extend(validate_catalog(english, translations))

    if issues:
        print(f"Localization validation failed with {len(issues)} issue(s):")
        for issue in issues:
            print(f"  - {issue}")
        return 1

    print(
        f"Localization validation passed: {len(translations)} locales, "
        f"{len(english)} keys, source usage and generated catalog are in sync"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
