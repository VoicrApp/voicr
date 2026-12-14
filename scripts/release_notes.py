#!/usr/bin/env python3
"""Print one version's section of CHANGELOG.md, for the GitHub release notes.

Usage:
    python3 scripts/release_notes.py 3.3.0
    python3 scripts/release_notes.py 3.3.0 --allow-unreleased   # test releases (v3.3.0-rc1)

Exits with an error if CHANGELOG.md has no section for the version. With
--allow-unreleased it falls back to the "Unreleased" section, so a test release
can be cut before the changelog is moved under the new version.
"""
import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def section(text: str, heading: str) -> str:
    """The body of the first `## ` section whose heading matches `heading` (a regex)."""
    body, inside = [], False
    for line in text.splitlines():
        if line.startswith("## "):
            if inside:
                break
            inside = re.match(heading, line) is not None
            continue
        if inside:
            body.append(line)
    return "\n".join(body).strip()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("version", help="Marketing version, e.g. 3.3.0")
    parser.add_argument("--allow-unreleased", action="store_true",
                        help="Fall back to the Unreleased section")
    parser.add_argument("--changelog", type=Path, default=ROOT / "CHANGELOG.md")
    args = parser.parse_args()

    text = args.changelog.read_text(encoding="utf-8")
    notes = section(text, rf"^## \[?{re.escape(args.version)}\]?(\s|$)")
    if not notes and args.allow_unreleased:
        notes = section(text, r"^## \[?Unreleased\]?(\s|$)")
    if not notes:
        sys.exit(f"CHANGELOG.md has no section for {args.version}. "
                 f"Move the Unreleased entries under '## {args.version} — <date>' first.")
    print(notes)


if __name__ == "__main__":
    main()
