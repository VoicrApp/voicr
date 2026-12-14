# Trademarks

The Voicr source code is licensed under the MIT License (see `LICENSE`). The license covers the code. It does not cover the **Voicr name, the Voicr logo and app icon, or the voicr.pro domain**, which remain the property of Aleks Shelestov.

## What you can do

- Build Voicr from source and use it yourself.
- Refer to Voicr by name when you write about it, compare it, or say your project is based on it ("based on Voicr", "a fork of Voicr").
- Link to https://voicr.pro and https://github.com/VoicrApp/voicr.

## What needs a different name and icon

If you distribute a modified version or a fork, publicly or commercially, it must:

- use a different name, one that is not confusingly similar to "Voicr";
- use a different icon and logo;
- not suggest that it is the official Voicr app or endorsed by its author;
- use its own bundle identifier and its own update feed. Source builds have the update check switched off by default (see `VOICR_UPDATE_FEED_URL` in `project.yml`).

The files to change are the product name and bundle identifier in `project.yml`, the app icon in `VoicrDesktop/Resources/`, and the DMG background in `assets/`.

Questions: a@voicr.pro.
