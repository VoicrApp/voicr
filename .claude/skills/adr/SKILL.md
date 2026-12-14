---
name: adr
description: Maintain Architecture Decision Records in docs/adr/. Use when the user says "/adr", "create an ADR", "record this decision", or "document this architecture choice". Also proactively suggest ADRs during implementation when you recognize an architecture decision being made.
---

# Architecture Decision Records

Record significant architecture decisions in `docs/adr/` so contributors can understand why things are the way they are. ADRs are plain Markdown files in this repository.

## When to Suggest an ADR

During implementation work, suggest filing an ADR when you recognize:

- **Technology/pattern choice** — choosing one approach over another (e.g., actors vs locks, SwiftData vs UserDefaults)
- **Data model changes** — adding, removing, or restructuring persisted models
- **API contract changes** — modifying request/response shapes, adding endpoints
- **New architectural patterns** — introducing a pattern not previously used in the codebase
- **Component removal/replacement** — dropping or swapping a significant component

Prompt the user: *"This looks like an architecture decision worth recording — want me to file an ADR?"*

Do NOT suggest ADRs for:
- Bug fixes that don't change architecture
- Simple refactors (renames, extractions) that preserve behavior
- UI-only changes (layout, styling, copy)
- Adding tests
- Version bumps or config tweaks

## ADR Template

```markdown
# NNNN. Title of Decision

**Date:** YYYY-MM-DD
**Status:** Accepted
**Issue:** #NN (optional — the GitHub issue or PR this came from)

## Context

What is the issue motivating this decision? What forces are at play?

## Decision

What change are we making? Be specific.

## Alternatives Considered

What other approaches were evaluated? Why were they rejected?

## Consequences

What becomes easier or more difficult because of this change?
```

## How to File an ADR

1. **Determine the next number.** List files in `docs/adr/`, find the highest `NNNN` prefix, add 1. If the folder is empty, start at `0001`.

2. **Draft the ADR.** Fill in the template using context from the current conversation. Use today's date. Set status to `Accepted`. Link the GitHub issue or pull request if one exists for the current work; otherwise drop the Issue line. The "Alternatives Considered" section can be brief if the conversation didn't explore alternatives — but always include it.

3. **Present the draft to the user.** Show the full ADR content and ask for review before writing.

4. **Write the file.** Save to `docs/adr/NNNN-kebab-case-title.md`. Use lowercase, hyphens, no special characters in the filename.

5. **Report the file path** so the user can review and commit when ready.

## Superseding an ADR

When a new decision replaces an old one:

1. Update the old ADR's status: `Superseded by [NNNN](NNNN-new-title.md)`
2. In the new ADR's Context section, reference the old ADR: `Supersedes [NNNN](NNNN-old-title.md)`

## Rules

- **Never auto-commit ADRs.** The user decides when to commit.
- **Never create an ADR without showing the draft first.** Always get user review.
- **Keep ADRs concise.** Each section should be 2-5 sentences, not essays.
- **One decision per ADR.** If a change involves multiple independent decisions, file separate ADRs.
- **Title should be the decision, not the problem.** Good: "Use actors for recording service isolation." Bad: "Recording service concurrency."
