## What and why

<!-- What does this change, and why? Link the issue it addresses: Fixes #123 -->

## How it was tested

<!-- Tests added or updated, and what you checked by hand. Screenshots for UI changes. -->

## Checklist

- [ ] `make test-all` passes
- [ ] `make check-project` passes (no `DEVELOPMENT_TEAM` or hand edits in the Xcode project)
- [ ] New or changed UI strings are in all 27 `translations/*.json` files, and `python3 scripts/check_translations.py` passes
- [ ] README.md, SPEC.md and CHANGELOG.md (`Unreleased`) are updated where this change affects them
- [ ] Every commit is signed off (`git commit -s`)
- [ ] No new network host, backend call, or secret outside the Keychain
