# Security Policy

## Reporting a vulnerability

Please report security issues **privately**. Don't open a public issue.

- Preferred: [report a vulnerability on GitHub](https://github.com/VoicrApp/voicr/security/advisories/new) (private vulnerability reporting).
- Or email **a@voicr.pro**.

Include what you found, how to reproduce it, and which version of Voicr and macOS you tested. You'll get an acknowledgement within a week. Once a fix is released, you'll be credited in the advisory unless you'd rather not be.

## Supported versions

Security fixes go into the latest release only. Update to the newest version before you report.

## What matters most

Voicr runs with broad local access, so these areas are the most sensitive:

- **Accessibility and input monitoring:** the global FN hotkey (a CGEvent tap), reading the selected text, replacing text in other apps, and the snippet keystroke buffer.
- **API keys:** cloud provider keys stored in the macOS Keychain (service `pro.voicr.desktop.credentials`).
- **Network surface:** the app should contact only the update feed (official builds), `huggingface.co` for model downloads, and the LLM endpoint the user configured. Any other connection is a bug.
- **Local data:** dictation history, notes and rules in `~/Library/Application Support/VoicrDesktop/`.
- **Update and download integrity:** the update feed and the downloaded DMG.

Out of scope: what a cloud AI provider does with text that the user chose to send to it.
