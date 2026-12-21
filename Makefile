APP := dist/DeskType.app
BIN := $(APP)/Contents/MacOS/DeskType
SOURCES := $(wildcard Sources/*.swift)
ARCH := $(shell uname -m)

.PHONY: build run
build: $(BIN)

$(BIN): $(SOURCES) Makefile Info.plist
	mkdir -p $(APP)/Contents/MacOS
	cp Info.plist $(APP)/Contents/
	xcrun swiftc -swift-version 5 -parse-as-library -O -target $(ARCH)-apple-macosx14.0 -module-cache-path .build/ModuleCache $(SOURCES) -o $(BIN)
	codesign --force --sign - $(APP)

run: build
	open $(APP)
