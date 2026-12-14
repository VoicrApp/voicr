---
name: bump-version
description: Bump the app version (MARKETING_VERSION and CURRENT_PROJECT_VERSION) in the Xcode project and XcodeGen spec. Use when the user says "bump version", "change version", "update version", or "release X.Y.Z".
---

# Version Bump

Bump the version number across all locations that track it in the macOS app.

## Locations to update

1. **Xcode project** (2 occurrences — Debug and Release):
   - `VoicrDesktop.xcodeproj/project.pbxproj`
   - `MARKETING_VERSION` — the user-facing version (e.g., `1.2.0`)
   - `CURRENT_PROJECT_VERSION` — the build number (integer, increment by 1 each bump)

2. **XcodeGen project spec**:
   - `project.yml`
   - `MARKETING_VERSION` — under `settings.base`
   - `CURRENT_PROJECT_VERSION` — under `settings.base`

## How to bump

1. Ask the user for the new version if not provided (e.g., `1.2.0`).
2. Read the current `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` from `project.pbxproj`.
3. Update both occurrences of `MARKETING_VERSION` in `project.pbxproj` to the new version.
4. Increment `CURRENT_PROJECT_VERSION` by 1 in both occurrences.
5. Update `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `project.yml`.
6. In `CHANGELOG.md`, rename `## Unreleased` to `## <new version> — <today's date>` and add a new empty `## Unreleased` above it. The release workflow reads the release notes from that section and fails without it.
7. Run `make generate` so the Xcode project matches `project.yml`.
8. Confirm all changes to the user. Releasing is then: merge to `master`, `git tag v<version>`, push the tag (see `docs/RELEASING.md`).

## Rules

- `MARKETING_VERSION` uses semver format: `X.Y.Z`
- `CURRENT_PROJECT_VERSION` is an integer build number — always increment by 1 from current value
- Both Debug and Release configurations in `project.pbxproj` must match
- If the user says "bump to 1.1" interpret as `1.1.0`
