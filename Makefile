FORMAT_PATHS := Mothball MothballTests MothballScreenshots

# App Store Connect API key; the .p8 itself lives in 1Password under ASC_KEY_ITEM.
ASC_KEY_ID    := YKYV3KLQVJ
ASC_ISSUER_ID := ddeb2389-f4e3-4804-a04e-4b5fd77b1a4e
ASC_KEY_ITEM  := hd444byt2soiz5hivq2rx6twqy

.PHONY: generate
generate:
	xcodegen generate --quiet

.PHONY: format
format:
	swift format --recursive --in-place $(FORMAT_PATHS)

.PHONY: lint
lint:
	swift format lint --recursive --strict $(FORMAT_PATHS)
	shellcheck scripts/*.sh

.PHONY: build
build: generate
	xcodebuild -project Mothball.xcodeproj -scheme Mothball -destination 'generic/platform=iOS Simulator' -quiet CODE_SIGNING_ALLOWED=NO build

.PHONY: test
test: generate
	./scripts/test.sh

# Runs the round-trip spike on a simulator and prints the report. Override the device with
# IOS_SIM="iPhone 16 Pro".
.PHONY: spike-sim
spike-sim: generate
	./scripts/spike-sim.sh

# Re-renders the app icon PNGs from design/icon/*.svg after an edit. Needs rsvg-convert.
.PHONY: app-icon
app-icon:
	./scripts/app-icon.sh

# Captures the App Store screenshots into a folder per display size under build/screenshots.
.PHONY: screenshots
screenshots: generate
	./scripts/screenshots.sh build/screenshots

# Draws the App Store product page header from design/store/header.svg. Needs rsvg-convert.
.PHONY: header
header:
	./scripts/header.sh build/app-store/header.png

# Installs a Debug build on the paired iPhone. Pick one with IOS_DEVICE="Jeffrey’s iPhone".
.PHONY: install
install: generate
	./scripts/install.sh

# Uploads a Release build to App Store Connect and tags it. Submit and release it there by hand.
.PHONY: release
release:
	./scripts/release.sh $(ASC_KEY_ID) $(ASC_ISSUER_ID) $(ASC_KEY_ITEM)

.PHONY: clean
clean:
	rm -rf Mothball.xcodeproj Mothball/Info.plist Mothball/Mothball.entitlements
