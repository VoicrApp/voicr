.PHONY: help reset-permissions reset-onboarding generate check-project open build clean dmg notarize staple copy-release release test test-packages test-all

# SwiftData store. Namespaced on purpose — the default SwiftData path is shared
# with other system processes that would migrate and destroy it.
STORE := $(HOME)/Library/Application Support/VoicrDesktop/VoicrDesktop.sqlite
BUNDLE_ID := com.voicr-desktop.app

# Signing and distribution. The defaults produce the official build; override
# them to sign with your own Apple Developer team, e.g.
#   make dmg TEAM_ID=ABCDE12345
#   make release TEAM_ID=ABCDE12345 NOTARY_PROFILE=my-notary-profile
OFFICIAL_TEAM_ID := YPT64JT9Q4
TEAM_ID ?= $(OFFICIAL_TEAM_ID)
NOTARY_PROFILE ?= voicr-notarize

# The in-app update check is on only in official builds. Other teams get no
# feed unless they pass their own: make dmg TEAM_ID=… UPDATE_FEED_URL=https://…
ifeq ($(TEAM_ID),$(OFFICIAL_TEAM_ID))
UPDATE_FEED_URL ?= https://voicr.pro/version.json
else
UPDATE_FEED_URL ?=
endif

# Default target
.DEFAULT_GOAL := help

# Show available commands
help:
	@echo "Available commands:"
	@echo "  make open              - Regenerate the project and open it in Xcode"
	@echo "  make generate          - Regenerate VoicrDesktop.xcodeproj from project.yml"
	@echo "  make check-project     - Verify the generated project is committed"
	@echo "  make build             - Build the app (Debug)"
	@echo "  make test              - Run app unit tests"
	@echo "  make test-packages     - Run engine package tests"
	@echo "  make test-all          - Run package + app tests"
	@echo "  make clean             - Clean build"
	@echo "  make dmg               - Build and create DMG (Apple Silicon)"
	@echo "  make notarize          - Notarize the DMG with Apple"
	@echo "  make staple            - Staple notarization ticket to DMG"
	@echo "  make release           - Full release: build + DMG + notarize + staple"
	@echo "  make reset-onboarding  - Run setup again on next launch (keeps models + data)"
	@echo "  make reset-permissions - Reset app permissions (microphone and accessibility)"
	@echo ""
	@echo "Signing (defaults build the official app):"
	@echo "  make dmg TEAM_ID=<your team id>   - Sign with your own Developer ID team"
	@echo ""
	@echo "First-time setup for notarization:"
	@echo "  xcrun notarytool store-credentials \"$(NOTARY_PROFILE)\" --apple-id <email> --team-id $(TEAM_ID)"

# Send the app back to onboarding on next launch.
#
# Clears only what decides `AppState.isOnboarded`: the completion flag and the
# engine/AI selections. Deliberately keeps downloaded Whisper models (they cost
# 460 MB – 3 GB to fetch again), history, notes, rules and Keychain API keys — so
# this is safe to run repeatedly while working on the setup flow.
#
# The app is quit first: it rewrites its settings on exit, which would undo this.
reset-onboarding:
	@pkill -x "Voicr Desktop" 2>/dev/null || true
	@sleep 1
	@if [ -f "$(STORE)" ]; then \
		sqlite3 "$(STORE)" "update ZAPPSETTINGS set ZONBOARDINGCOMPLETED = 0;" && \
		echo "==> onboardingCompleted = 0"; \
	else \
		echo "==> No store yet — next launch starts setup anyway"; \
	fi
	@defaults delete $(BUNDLE_ID) voicr.transcription.engine 2>/dev/null || true
	@defaults delete $(BUNDLE_ID) voicr.ai.vendor 2>/dev/null || true
	@echo "==> Cleared engine + AI selection"
	@rm -rf "$(HOME)/Library/Saved Application State/$(BUNDLE_ID).savedState"
	@echo "==> Done. Downloaded models, history and API keys were left alone."

# Reset app permissions (microphone and accessibility)
reset-permissions:
	tccutil reset Microphone com.voicr-desktop.app
	tccutil reset Accessibility com.voicr-desktop.app

# Run unit tests
test:
	xcodebuild test -scheme VoicrDesktopTests -configuration Debug -destination 'platform=macOS'

# Run the engine packages' own tests (VoicrCore / VoicrTranscription / VoicrIntelligence)
test-packages:
	@for pkg in VoicrCore VoicrTranscription VoicrIntelligence; do \
		echo "==> $$pkg"; \
		swift test --package-path Packages/$$pkg || exit 1; \
	done

# Everything: package tests + app tests
test-all: test-packages test

# Regenerate the Xcode project from project.yml (XcodeGen is the source of truth —
# the .xcodeproj is generated output, so never edit target settings in Xcode).
generate:
	xcodegen generate --no-env

# Regenerate first, then fail if the committed project is not exactly the output
# described by project.yml. This also removes local metadata Xcode may have
# written into the generated project while changing signing settings.
check-project: generate
	@if [ -n "$$(git status --porcelain -- VoicrDesktop.xcodeproj)" ]; then \
		echo "ERROR: VoicrDesktop.xcodeproj does not match project.yml"; \
		git status --short -- VoicrDesktop.xcodeproj; \
		exit 1; \
	fi
	@echo "==> VoicrDesktop.xcodeproj matches project.yml"

# Open the project in Xcode. Regenerates first, so a project.yml change (a new
# source folder, a package, a build setting) is always picked up rather than
# opening a stale project that silently misses it.
open: generate
	open VoicrDesktop.xcodeproj

# Build the app
build:
	xcodebuild -scheme VoicrDesktop -configuration Debug build

# Clean build
clean:
	xcodebuild -scheme VoicrDesktop clean
	rm -rf ./build

# Build the DMG (Apple Silicon) for independent distribution
dmg:
	@echo "==> Archiving (Apple Silicon)..."
	xcodebuild -scheme VoicrDesktop -configuration Release -destination 'generic/platform=macOS' -archivePath ./build/VoicrDesktop.xcarchive archive ARCHS="arm64" ONLY_ACTIVE_ARCH=NO DEVELOPMENT_TEAM="$(TEAM_ID)" VOICR_UPDATE_FEED_URL="$(UPDATE_FEED_URL)"
	@echo "==> Exporting with Developer ID (team $(TEAM_ID))..."
	cp ExportOptions.plist ./build/ExportOptions.plist
	plutil -replace teamID -string "$(TEAM_ID)" ./build/ExportOptions.plist
	xcodebuild -exportArchive -archivePath ./build/VoicrDesktop.xcarchive -exportOptionsPlist ./build/ExportOptions.plist -exportPath ./build
	@echo "==> Creating DMG..."
	./scripts/create-dmg.sh

# Notarize the DMG (requires credentials stored in Keychain)
notarize:
	@echo "==> Submitting to Apple for notarization..."
	xcrun notarytool submit ./build/VoicrDesktop.dmg --keychain-profile "$(NOTARY_PROFILE)" --wait

# Staple the notarization ticket to the DMG
staple:
	@echo "==> Stapling notarization ticket..."
	xcrun stapler staple ./build/VoicrDesktop.dmg

# Copy notarized DMG to versioned release files
copy-release:
	$(eval VERSION := $(shell sed -n 's/.*MARKETING_VERSION = \(.*\);/\1/p' VoicrDesktop.xcodeproj/project.pbxproj | head -1))
	$(eval VERSION_UNDERSCORED := $(shell echo $(VERSION) | tr '.' '_'))
	@mkdir -p ./build/release
	cp -f ./build/VoicrDesktop.dmg "./build/release/voicr_$(VERSION_UNDERSCORED).dmg"
	@echo "==> Release DMG: ./build/release/voicr_$(VERSION_UNDERSCORED).dmg"

# Full release pipeline: clean + build + DMG + notarize + staple + copy
release: clean dmg notarize staple copy-release
	@echo "==> Release complete!"
