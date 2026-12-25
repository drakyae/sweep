APP     := Sweep
VERSION := $(shell /usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)
MACOS   := 14.0
ARCH    ?= $(shell uname -m)
OUT     := build
BUNDLE  := $(OUT)/$(APP).app
DMG     := $(OUT)/$(APP).dmg
FOLDER  ?= $(HOME)/Downloads
DEMO    := /private/tmp/sweep-demo/Download

SRC    := $(wildcard Sources/*.swift)
# Everything but the entry point, for the tools below
PAGE   := $(filter-out Sources/App.swift,$(SRC))
SWIFTC := swiftc -parse-as-library

.PHONY: all run install dmg icon preview test advice clean

all: $(BUNDLE)

# One binary for each kind of Mac. `make` builds yours, `make dmg` joins the two.
$(OUT)/$(APP)-%: $(SRC)
	@mkdir -p $(OUT)
	@$(SWIFTC) -O -target $*-apple-macos$(MACOS) $(SRC) -o $@

define bundle
	@rm -rf $(BUNDLE)
	@mkdir -p $(BUNDLE)/Contents/MacOS $(BUNDLE)/Contents/Resources
	@lipo -create $(1) -output $(BUNDLE)/Contents/MacOS/$(APP)
	@cp Resources/Info.plist $(BUNDLE)/Contents/Info.plist
	@cp Resources/Sweep.icns $(BUNDLE)/Contents/Resources/
	@codesign --force -s - $(BUNDLE)
endef

$(BUNDLE): $(OUT)/$(APP)-$(ARCH) Resources/Info.plist Resources/Sweep.icns
	$(call bundle,$<)
	@echo "OK  $(BUNDLE)"

run: $(BUNDLE)
	@open $(BUNDLE)

install: $(BUNDLE)
	@rm -rf /Applications/$(APP).app
	@cp -R $(BUNDLE) /Applications/
	@echo "OK  /Applications/$(APP).app"

# The file for the release, for Apple silicon and Intel. Needs uv (brew install uv).
dmg: $(OUT)/$(APP)-arm64 $(OUT)/$(APP)-x86_64
	$(call bundle,$^)
	@rm -f $(DMG)
	@uvx --quiet dmgbuild -s Tools/dmg.py $(APP) $(DMG)
	@echo "OK  $(DMG), version $(VERSION)"

# Draws the icon again from Tools/MakeIcon.swift
icon:
	@mkdir -p $(OUT)
	@rm -rf $(OUT)/icon $(OUT)/Sweep.iconset
	@$(SWIFTC) -O Tools/MakeIcon.swift -o $(OUT)/icon
	@$(OUT)/icon $(OUT)/Sweep.iconset
	@iconutil -c icns $(OUT)/Sweep.iconset -o Resources/Sweep.icns
	@echo "OK  Resources/Sweep.icns"

# These two bin and recover files for real, so they only work on a made-up folder.
$(DEMO):
	@Tools/demo.sh

# Draws the screens to PNG files, in build/previews
preview: $(DEMO)
	@mkdir -p $(OUT)
	@rm -f $(OUT)/preview
	@$(SWIFTC) $(PAGE) Tools/RenderPreviews.swift -o $(OUT)/preview
	@$(OUT)/preview $(OUT)/previews $(DEMO)
	@$(OUT)/preview $(OUT)/previews $(DEMO) dentro

test: $(DEMO)
	@mkdir -p $(OUT)
	@rm -f $(OUT)/test
	@$(SWIFTC) $(PAGE) Tools/DeskTests.swift -o $(OUT)/test
	@$(OUT)/test $(DEMO)

# Lists what the app would suggest on a real folder. It only reads.
advice:
	@mkdir -p $(OUT)
	@$(SWIFTC) $(PAGE) Tools/AdviceReport.swift -o $(OUT)/advice
	@$(OUT)/advice "$(FOLDER)"

clean:
	@rm -rf $(OUT) /private/tmp/sweep-demo
