#!/usr/bin/make -f
#
# Managed Notifications Dialog build
# Builds the app bundle. It ships inside the SwiftDialog package, which the
# release workflow assembles, so there is no package of its own. With
# SIGNING_IDENTITY_APP set it signs the bundle; without it the bundle is left
# unsigned, as the public release does. The app runs dialog as the signed-in
# user, so there is no privileged helper to install.
#
# RENDERER_APP is required: the Dialog.app the Xcode project builds with
# -DUNIFIED_MANAGED_DIALOG. Its executable is the window, the command and the
# renderer in one, and becomes Contents/MacOS/managednotificationsdialog, the
# only executable in the bundle. No other app is nested inside.
#

-include .env
export

# One build stamp, YYYY.MM.DD.HHMM, split for the About box as 2026.10.06 (1342).
VERSION := $(or $(VERSION),$(shell date '+%Y.%m.%d.%H%M'))
MARKETING_VERSION := $(shell echo $(VERSION) | sed 's/\.[^.]*$$//')
BUILD_NUMBER := $(shell echo $(VERSION) | sed 's/.*\.//')

# The upstream swiftDialog release this fork contains is stamped into
# Info.plist as UpstreamVersion, beside the fork's own date-based version.
# UPSTREAM_RECORD_TOOL reads it from .agents/upstream.json and refuses any value
# outside a strict pattern. Recipes take the tag from that tool into a shell
# variable; make never expands it into recipe text.
UPSTREAM_RECORD_TOOL = ../.agents/skills/upstream-sync/upstream-record

BUILD_DIR = build
PKG_ROOT = $(BUILD_DIR)/pkg-root
APP_BUNDLE_PATH = Applications/Utilities/Managed Notifications Dialog.app
APP_CONTENTS = $(PKG_ROOT)/$(APP_BUNDLE_PATH)/Contents
GUI_BINARY_NAME = managednotificationsdialog
APP_IDENTIFIER = au.csiro.dialog.gui

# The app icon is an Icon Composer bundle. actool compiles it into Assets.car,
# which holds the macOS 26 icon with its light and dark appearances, and a
# composited .icns for older macOS. An actool older than Xcode 27's drops the
# appearance stacks without an error, so the build finds Xcode 27 and refuses
# to go on without it. Set XCODE_27 to the Xcode app to use a specific one.
ICON_NAME = ManagedNotificationsDialog
ICON_SOURCE = Resources/$(ICON_NAME).icon
ICON_BUILD_DIR = $(BUILD_DIR)/actool-out

.PHONY: all build test icon app verify layout clean

all: app

# Record the SDK the binaries are linked against. Some toolchains write the
# deployment target as the SDK version, and AppKit then keeps the pre-macOS 26
# window chrome (a title bar plus a small tab strip) instead of the toolbar tabs.
SDK_VERSION := $(shell xcrun --show-sdk-version)
# The version is stamped after linking with vtool, because linker flags passed
# through some SwiftPM builds reach clang without -Xlinker on some Xcodes.
DEPLOYMENT_TARGET = 15.0
APP_SOURCE_BINARY = $(RENDERER_APP)/Contents/MacOS/Dialog
# Compile the Managed icon and the renderer's colours into the same Assets.car.
RENDERER_ASSETS = ../dialog/Assets.xcassets

build:
	swift build -c release --arch arm64

test:
	swift test

icon:
	@set -e; dev=""; \
	for xc in "$(XCODE_27)" /Applications/Xcode_27.app /Applications/Xcode_27.*.app \
		"$$(xcode-select -p 2>/dev/null | sed 's|/Contents/Developer$$||')" /Applications/Xcode.app; do \
		[ -n "$$xc" ] && [ -d "$$xc/Contents/Developer" ] || continue; \
		ver=$$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$$xc/Contents/Info.plist" 2>/dev/null || true); \
		if [ "$${ver%%.*}" -ge 27 ] 2>/dev/null; then dev="$$xc/Contents/Developer"; break; fi; \
	done; \
	if [ -z "$$dev" ]; then \
		echo "error: the app icon needs actool from Xcode 27 or later; none found." >&2; \
		echo "Install Xcode 27, select it with xcode-select, or set XCODE_27=/path/to/Xcode.app." >&2; \
		exit 1; \
	fi; \
	[ -d "$(ICON_SOURCE)" ] || { echo "error: icon bundle not found at $(ICON_SOURCE)" >&2; exit 1; }; \
	rm -rf "$(ICON_BUILD_DIR)"; mkdir -p "$(ICON_BUILD_DIR)" "$(APP_CONTENTS)/Resources"; \
	echo "Compiling $(ICON_SOURCE) with actool from $$dev"; \
	DEVELOPER_DIR="$$dev" xcrun actool \
		--compile "$(ICON_BUILD_DIR)" \
		--platform macosx \
		--minimum-deployment-target $(DEPLOYMENT_TARGET) \
		--app-icon "$(ICON_NAME)" \
		--output-partial-info-plist "$(ICON_BUILD_DIR)/partial-info.plist" \
		--warnings --errors \
		"$(ICON_SOURCE)" $(RENDERER_ASSETS) > /dev/null; \
	for out in Assets.car "$(ICON_NAME).icns"; do \
		[ -f "$(ICON_BUILD_DIR)/$$out" ] || { echo "error: actool did not produce $$out" >&2; exit 1; }; \
		cp "$(ICON_BUILD_DIR)/$$out" "$(APP_CONTENTS)/Resources/$$out"; \
	done

app:
	@test -x "$(APP_SOURCE_BINARY)" || { \
		echo "error: set RENDERER_APP to the Dialog.app built with -DUNIFIED_MANAGED_DIALOG" >&2; exit 1; }
	@rm -rf "$(PKG_ROOT)"
	@mkdir -p "$(APP_CONTENTS)/MacOS" "$(APP_CONTENTS)/Resources"
	@vtool -show-build "$(APP_SOURCE_BINARY)" | grep -Eq 'minos +15[.]0$$'
	@ditto "$(RENDERER_APP)/Contents/Resources" "$(APP_CONTENTS)/Resources"
	@cp "$(APP_SOURCE_BINARY)" "$(APP_CONTENTS)/MacOS/$(GUI_BINARY_NAME)"
	@test "$$(lipo -archs "$(APP_CONTENTS)/MacOS/$(GUI_BINARY_NAME)")" = arm64
	@chmod 755 "$(APP_CONTENTS)/MacOS/"*
	@for bin in "$(APP_CONTENTS)/MacOS/"*; do \
		vtool -set-build-version macos $(DEPLOYMENT_TARGET) $(SDK_VERSION) -replace -output "$$bin.stamped" "$$bin" && \
		mv "$$bin.stamped" "$$bin" && codesign --force --sign - "$$bin" 2>/dev/null; \
	done
	@sed -e 's/{{MARKETING_VERSION}}/$(MARKETING_VERSION)/g' \
	     -e 's/{{BUILD_NUMBER}}/$(BUILD_NUMBER)/g' \
	     -e 's/{{DEPLOYMENT_TARGET}}/$(DEPLOYMENT_TARGET)/g' \
	     packaging/resources/Info.plist.template > "$(APP_CONTENTS)/Info.plist"
	@upstream_tag=$$("$(UPSTREAM_RECORD_TOOL)" tag) || { echo "error: the upstream record was refused" >&2; exit 1; }; \
	/usr/bin/plutil -insert UpstreamVersion -string "$$upstream_tag" "$(APP_CONTENTS)/Info.plist"
	@$(MAKE) --no-print-directory icon
ifneq ($(SIGNING_IDENTITY_APP),)
	@codesign --force --sign "$(SIGNING_IDENTITY_APP)" --options runtime --timestamp \
		--identifier $(APP_IDENTIFIER) "$(PKG_ROOT)/$(APP_BUNDLE_PATH)"
	@echo "Signed app bundle"
else
	@echo "SIGNING_IDENTITY_APP not set: app bundle left unsigned"
endif

verify:
	@codesign --verify --strict --verbose=2 "$(PKG_ROOT)/$(APP_BUNDLE_PATH)"

# managednotificationsdialog is the only executable in the bundle: no second
# command, no nested app, no helper. Frameworks and dylibs are not executables
# and are allowed.
layout:
	@test "$$(ls "$(APP_CONTENTS)/MacOS")" = "$(GUI_BINARY_NAME)" || { \
		echo "error: Contents/MacOS holds more than $(GUI_BINARY_NAME)" >&2; exit 1; }
	@nested=$$(find "$(APP_CONTENTS)" -name '*.app'); \
	[ -z "$$nested" ] || { echo "error: apps nested in the bundle:" >&2; echo "$$nested" >&2; exit 1; }
	@[ ! -e "$(APP_CONTENTS)/Helpers" ] || { echo "error: the bundle has a Contents/Helpers folder" >&2; exit 1; }
	@extra=$$(find "$(APP_CONTENTS)" -type f ! -path "$(APP_CONTENTS)/MacOS/$(GUI_BINARY_NAME)" -print0 | \
		xargs -0 file | grep -E 'Mach-O.* executable' || true); \
	[ -z "$$extra" ] || { echo "error: executables other than $(GUI_BINARY_NAME):" >&2; echo "$$extra" >&2; exit 1; }
	@upstream_tag=$$("$(UPSTREAM_RECORD_TOOL)" tag) || { echo "error: the upstream record was refused" >&2; exit 1; }; \
	stamped=$$(/usr/bin/plutil -extract UpstreamVersion raw -o - "$(APP_CONTENTS)/Info.plist") || stamped=""; \
	[ "$$stamped" = "$$upstream_tag" ] || { echo "error: Info.plist does not carry the recorded upstream tag" >&2; exit 1; }; \
	echo "Bundle layout is correct: one executable, upstream $$upstream_tag"

clean:
	@rm -rf $(BUILD_DIR) .build
