APP_NAME := Varta Menu Bar.app
PRODUCT_NAME := VartaMenuBar
BUILD_DIR := build
APP_DIR := $(BUILD_DIR)/$(APP_NAME)
CONTENTS_DIR := $(APP_DIR)/Contents
MACOS_DIR := $(CONTENTS_DIR)/MacOS
ZIP_NAME := Varta-Menu-Bar.zip
SDKROOT := $(shell xcrun --sdk macosx --show-sdk-path)
MIN_MACOS := 13.0

SOURCES := $(wildcard Sources/VartaMenuBar/*.m)
CFLAGS := -fobjc-arc -fblocks -mmacosx-version-min=$(MIN_MACOS) -isysroot $(SDKROOT) -Wall -Wextra
LDFLAGS := -framework AppKit -framework UserNotifications

.PHONY: all build run zip clean check

all: build

build:
	@mkdir -p "$(MACOS_DIR)"
	$(CC) $(CFLAGS) $(SOURCES) -o "$(MACOS_DIR)/$(PRODUCT_NAME)" $(LDFLAGS)
	cp "Resources/Info.plist" "$(CONTENTS_DIR)/Info.plist"
	codesign --force --deep --sign - "$(APP_DIR)"
	@printf '%s\n' "Built $(APP_DIR)"

run: build
	open "$(APP_DIR)"

zip: build
	ditto -c -k --norsrc --keepParent "$(APP_DIR)" "$(BUILD_DIR)/$(ZIP_NAME)"
	@printf '%s\n' "Created $(BUILD_DIR)/$(ZIP_NAME)"

check:
	$(CC) $(CFLAGS) -fsyntax-only $(SOURCES)
	plutil -lint "Resources/Info.plist"

clean:
	rm -rf "$(BUILD_DIR)"
