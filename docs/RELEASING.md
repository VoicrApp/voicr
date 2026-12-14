# Releasing Voicr

Official builds are made by the **Release** workflow (`.github/workflows/release.yml`). Pushing a version tag builds the app and signs it with the project's Developer ID. The workflow then notarizes the DMG, checks it with Gatekeeper and drafts a GitHub release. **Publishing the release is always a human step.**

Only maintainers can release: the signing secrets live in a protected environment that needs a maintainer's approval.

## Cutting a release

1. **Bump the version** on `master` (the `bump-version` skill, or by hand): `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` (+1) in `project.yml`, then `make generate`.
2. **Move the changelog:** in `CHANGELOG.md`, rename `## Unreleased` to `## X.Y.Z — YYYY-MM-DD` and start a new empty `## Unreleased` above it. The workflow uses that section for the release notes and the update feed, and fails if it's missing.
3. Merge that to `master` and wait for CI to pass.
4. **Tag and push:**
   ```
   git checkout master && git pull
   git tag vX.Y.Z && git push origin vX.Y.Z
   ```
5. **Approve the run:** GitHub → Actions → Release → *Review deployments* → `release` → Approve.
6. **Check the draft:** download the DMG from the draft release and open it on a Mac that has never run a development build. It must open without a Gatekeeper warning. Check the version in Settings → About.
7. **Publish the release** on GitHub.
8. **Turn on the in-app update:** merge the "Voicr X.Y.Z update feed" pull request the workflow opened in [VoicrApp/website](https://github.com/VoicrApp/website). Its CI builds the site; once merged, `main` deploys to Cloudflare Pages, and installed copies see the update within a day. Merge it only after step 7: until the release is published, the download link returns 404.

### Test runs

A tag with a suffix, such as `v3.3.0-rc1`, runs the whole pipeline but creates a **draft pre-release**, uses the `Unreleased` changelog section, and opens no website pull request. Delete the draft and the tag afterwards:

```
gh release delete v3.3.0-rc1 --yes --cleanup-tag
```

## What the workflow checks

It stops before anything is published if any of these fail:

- the tag matches `MARKETING_VERSION` and points at a commit on `master`;
- the generated Xcode project matches `project.yml`;
- the app is signed with Developer ID, with Hardened Runtime and a secure timestamp;
- the version, build number and update feed in `Info.plist` are right, and `THIRD_PARTY_NOTICES.md` is in the app;
- Apple accepts the notarization (otherwise the notarization log is printed);
- Gatekeeper accepts both the DMG and the app inside it.

## One-time setup

Repository → Settings → Environments → **`release`**:

- **Required reviewers:** the maintainers.
- **Deployment branches and tags:** selected tags only, pattern `v*`.
- **Environment secrets:**

| Secret | What it is |
|--------|-----------|
| `DEVELOPER_ID_P12_BASE64` | The "Developer ID Application" certificate and its private key, exported as .p12 and base64-encoded |
| `DEVELOPER_ID_P12_PASSWORD` | The .p12 export password |
| `KEYCHAIN_PASSWORD` | Any random string; it protects the temporary keychain on the runner |
| `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8` | An App Store Connect API key with the Developer role (Users and Access → Integrations → Team Keys), used for notarization. `ASC_KEY_P8` is the contents of the .p8 file |
| `WEBSITE_REPO_TOKEN` | Optional. A fine-grained personal access token: resource owner **VoicrApp**, repository access **only `VoicrApp/website`**, permissions **Contents: read and write** and **Pull requests: read and write**. Without it, update `public/version.json` on the website by hand with `scripts/version_json.py` |

Upload secrets from the files without copying them to the clipboard, for example:

```
base64 -i DeveloperID.p12 | gh secret set DEVELOPER_ID_P12_BASE64 --repo VoicrApp/voicr --env release
gh secret set ASC_KEY_P8 --repo VoicrApp/voicr --env release < AuthKey_XXXXXXXXXX.p8
gh secret set WEBSITE_REPO_TOKEN --repo VoicrApp/voicr --env release   # prompts for the token, input hidden
```

**Renewals:** the Developer ID certificate expires five years after it was issued, and the website token expires on the date chosen when it was created. Replace the secret before either runs out.

## If something fails

- **create-dmg**: it lays out the DMG window through Finder scripting, which can be flaky on runners. The workflow retries three times; after that, re-run the job.
- **Notarization rejected**: the log is printed in the "Notarize and staple" step. The usual causes are an unsigned nested binary or a missing Hardened Runtime.
- **Local fallback**: `make release` builds, notarizes and staples on a Mac with the certificate in its keychain and a `voicr-notarize` notarytool profile. Then upload the DMG to the release by hand.
