# MenuCal build: plain swiftc + a hand-assembled .app bundle.
# Needs only Apple's Command Line Tools (no Xcode).

APP        := MenuCal
BUILD      := build
BUNDLE     := $(BUILD)/$(APP).app
BIN        := $(BUNDLE)/Contents/MacOS/$(APP)
PLIST      := $(BUNDLE)/Contents/Info.plist
SOURCES    := $(wildcard Sources/*.swift)
MIN_OS     := 13.0
ARCH       ?= $(shell uname -m)
INSTALL_DIR ?= $(HOME)/Applications

SWIFTFLAGS := -O -wmo -swift-version 6 \
              -framework AppKit -framework ServiceManagement

.PHONY: all build universal run install clean

all: build

build: $(BIN) $(PLIST)
	codesign --force --sign - $(BUNDLE)

$(BIN): $(SOURCES) Makefile
	@mkdir -p $(dir $@)
	swiftc $(SWIFTFLAGS) -target $(ARCH)-apple-macos$(MIN_OS) $(SOURCES) -o $@
	strip $@

$(PLIST): Resources/Info.plist
	@mkdir -p $(dir $@)
	plutil -lint -s $<
	cp $< $@

# Fat binary for both Apple Silicon and Intel Macs.
universal: $(PLIST)
	@mkdir -p $(BUILD)/arm64 $(BUILD)/x86_64 $(dir $(BIN))
	swiftc $(SWIFTFLAGS) -target arm64-apple-macos$(MIN_OS)  $(SOURCES) -o $(BUILD)/arm64/$(APP)
	swiftc $(SWIFTFLAGS) -target x86_64-apple-macos$(MIN_OS) $(SOURCES) -o $(BUILD)/x86_64/$(APP)
	lipo -create -output $(BIN) $(BUILD)/arm64/$(APP) $(BUILD)/x86_64/$(APP)
	strip $(BIN)
	codesign --force --sign - $(BUNDLE)

run: build
	-@pkill -x $(APP) 2>/dev/null; true
	open $(BUNDLE)

install: build
	-@pkill -x $(APP) 2>/dev/null; true
	@mkdir -p $(INSTALL_DIR)
	rm -rf $(INSTALL_DIR)/$(APP).app
	cp -R $(BUNDLE) $(INSTALL_DIR)/
	open $(INSTALL_DIR)/$(APP).app

clean:
	rm -rf $(BUILD)
