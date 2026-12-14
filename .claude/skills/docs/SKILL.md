---
name: docs
description: Update project documentation (README.md, SPEC.md, CHANGELOG.md, CLAUDE.md) to reflect code changes. Triggered automatically after implementation work or manually via /docs. Use when code changes affect features, data models, hotkeys, permissions, languages, settings, network surface, build process, or project structure.
---

# Documentation Sync

Keep the repository's Markdown documentation in sync with the code after any implementation change. All documentation lives in this repository. There is no external wiki.

## Document purposes

Each file serves a different reader and must stay consistent with the others:

| Document | Reader | Purpose | Tone |
|----------|--------|---------|------|
| **README.md** | Users and new contributors | What Voicr is, download, requirements, build from source, commands | Clear, concise |
| **SPEC.md** | Engineers and agents | Full technical specification: data models, architecture, flows, settings, network surface | Precise, exhaustive |
| **CHANGELOG.md** | Users and maintainers | User-visible changes per release, in [Keep a Changelog](https://keepachangelog.com/) format | Plain, benefit-first |
| **CLAUDE.md** | Agents and contributors | Ground rules, project structure, engines, build commands | Terse, factual |
| **CONTRIBUTING.md** | Contributors | Setup, tests, translations, PR rules | Practical |

## When to update

After any code change that affects:

- **Features**: a new feature, a removed feature, changed behavior
- **Data models**: new, renamed or removed fields or models
- **Hotkeys**: changed bindings, new shortcuts
- **Permissions**: a new permission or a removed requirement
- **Languages**: added, removed or changed UI or transcription languages
- **Settings**: new settings, changed defaults
- **Engines and AI vendors**: new or removed transcription engines, models or AI providers
- **Network surface**: any new host the app talks to (this must also be justified against the rules in CLAUDE.md)
- **Build process**: new make targets, changed build steps, dependency changes, CI
- **Project structure**: new folders, moved files, renamed modules
- **Distribution**: signing, notarization, update feed

If a change is purely internal (a refactor with no behavior change, test-only changes, comment edits), no doc update is needed.

## How to update

### Step 1 — Identify what changed

If invoked automatically after implementation, you already know what changed. If invoked manually:

```
git diff HEAD~1 --stat        # files changed
git log --oneline -5          # recent commits
```

Focus on changes under `VoicrDesktop/` and `Packages/`. Look at scripts, `Makefile`, `project.yml` and `.github/` only when they affect the build or setup.

### Step 2 — Read the docs

Read README.md, SPEC.md, CHANGELOG.md and CLAUDE.md. Identify the sections the change affects. Most changes touch one or two documents.

### Step 3 — Update each document

#### README.md

Update if the change affects the feature list, requirements, download or build instructions, commands, permissions, or the language count.

- Keep it a practical guide, not a spec. Link to SPEC.md for detail.
- Use code blocks for commands.
- No marketing language.

#### SPEC.md

Update if **any** technical detail changes: data model fields, hotkeys and thresholds, permissions, architecture, menu bar items, processing flow, language lists, settings and defaults, network surface, build and distribution.

- Be exhaustive. This is the reference for implementation.
- Match field names, types and defaults exactly to the code. Read the code; don't guess.
- Use tables for structured data.
- Don't remove the "Future Considerations" section; it tracks planned work.

#### CHANGELOG.md

Add user-visible changes under `## [Unreleased]`, grouped as `Added`, `Changed`, `Fixed`, `Removed`. One line per change, written for users. Internal refactors and test changes don't go here. The release process moves `Unreleased` under the new version.

#### CLAUDE.md

Update the project structure tree, the engine notes, test counts, config keys and build commands when they change.

### Step 4 — Cross-check consistency

Check that these values match across README.md, SPEC.md and CLAUDE.md:

- UI language count (currently 27)
- Hotkeys (FN, FN + Control, Option + Space)
- macOS requirement (14.0 Sonoma; macOS 26 for Apple Speech and Apple Intelligence) and Apple Silicon only
- Permissions (Microphone, Accessibility)
- AI vendors (Apple Intelligence, Ollama, 14 cloud providers)
- Network surface (`voicr.pro/version.json` in official builds only, `huggingface.co`, the user's LLM endpoint)

### Step 5 — Report what changed

Say which documents were updated and which sections changed, one sentence per document. For example:
- "README.md: added the new Corrections tab to the feature list."
- "SPEC.md: added the `autoLanguage` field to AppSettings."
- "CHANGELOG.md: no change (internal refactor)."

## Anti-patterns

- **Don't rewrite whole documents for small changes.** Edit only the affected sections.
- **Don't update docs for test-only or refactor-only changes** with no behavior impact.
- **Don't guess values.** Read the code before writing a field name, default or count.
- **Don't link to private or internal systems.** Everything referenced must be reachable by anyone who clones the repository.
