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
TEST_SOURCES := $(wildcard Tests/*Tests.m)
TEST_SUPPORT_SOURCES := $(filter-out Sources/VartaMenuBar/main.m,$(SOURCES))
TEST_BINARIES := $(patsubst Tests/%.m,$(BUILD_DIR)/tests/%,$(TEST_SOURCES))
CFLAGS := -fobjc-arc -fblocks -mmacosx-version-min=$(MIN_MACOS) -isysroot $(SDKROOT) -Wall -Wextra
LDFLAGS := -framework AppKit -framework UserNotifications -framework ServiceManagement

.PHONY: all build run zip clean check test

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

$(BUILD_DIR)/tests/%: Tests/%.m $(TEST_SUPPORT_SOURCES) $(wildcard Sources/VartaMenuBar/*.h) Makefile
	@mkdir -p "$(@D)"
	$(CC) $(CFLAGS) -I Sources/VartaMenuBar $< $(TEST_SUPPORT_SOURCES) -o "$@" $(LDFLAGS)

test: $(TEST_BINARIES)
	@set -e; for test_binary in $(TEST_BINARIES); do "$$test_binary" -AppleLanguages '(en)'; done
	"$(BUILD_DIR)/tests/VartaRegionPickerTests" -AppleLanguages '(uk)'

clean:
	rm -rf "$(BUILD_DIR)"
