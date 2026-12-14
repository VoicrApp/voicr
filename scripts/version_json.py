#!/usr/bin/env python3
"""Write the in-app update feed (version.json) for a release.

Usage:
    python3 scripts/version_json.py --version 3.3.0 --build 17 \\
        --download-url https://github.com/VoicrApp/voicr/releases/download/v3.3.0/voicr_3_3_0.dmg \\
        --notes notes.md [--output public/version.json]

`--notes` is the release's CHANGELOG section (see release_notes.py). Its
bullets become the changelog lines the update window shows, prefixed by their
section: Added → "NEW:", Changed → "Updated:", Fixed → "Fixed:", Removed →
"Removed:". The JSON shape is what UpdateService decodes (VersionInfo).
"""
import argparse
import json
import sys
from pathlib import Path

PREFIXES = {
    "added": "NEW: ",
    "changed": "Updated: ",
    "fixed": "Fixed: ",
    "removed": "Removed: ",
    "security": "Security: ",
    "deprecated": "Deprecated: ",
}


def changelog_lines(notes: str) -> list[str]:
    lines, prefix = [], ""
    for raw in notes.splitlines():
        line = raw.strip()
        if line.startswith("### "):
            prefix = PREFIXES.get(line[4:].strip().lower(), "")
        elif line.startswith(("- ", "* ")):
            item = line[2:].strip().replace("`", "").replace("**", "")
            if item.endswith(".") and not item.endswith(".."):
                item = item[:-1]
            lines.append(prefix + item)
    return lines


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--version", required=True, help="Marketing version, e.g. 3.3.0")
    parser.add_argument("--build", required=True, type=int, help="CFBundleVersion (CURRENT_PROJECT_VERSION)")
    parser.add_argument("--download-url", required=True)
    parser.add_argument("--notes", required=True, type=Path)
    parser.add_argument("--output", type=Path, help="Write here instead of stdout")
    args = parser.parse_args()

    changelog = changelog_lines(args.notes.read_text(encoding="utf-8"))
    if not changelog:
        sys.exit("The release notes have no bullet points to put in the update feed.")

    feed = {
        "versionNumber": args.build,
        "versionName": args.version,
        "changelog": changelog,
        "downloadURL": args.download_url,
    }
    text = json.dumps(feed, indent=2, ensure_ascii=False) + "\n"
    if args.output:
        args.output.write_text(text, encoding="utf-8")
    else:
        sys.stdout.write(text)


if __name__ == "__main__":
    main()
