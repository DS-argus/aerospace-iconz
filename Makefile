APP        := AeroSpaceIconz
BUNDLE     := build/$(APP).app
INSTALL_TO := $(HOME)/Applications/$(APP).app

.PHONY: test build install run uninstall clean icon

test:
	swift test
	bash scripts/test-install.sh

build:
	swift build -c release
	rm -rf $(BUNDLE)
	mkdir -p $(BUNDLE)/Contents/MacOS $(BUNDLE)/Contents/Resources
	cp .build/release/$(APP) $(BUNDLE)/Contents/MacOS/
	cp Resources/Info.plist $(BUNDLE)/Contents/
	cp Resources/AppIcon.icns $(BUNDLE)/Contents/Resources/
	codesign --force --sign - $(BUNDLE)

# Redraws Resources/AppIcon.icns (committed) from scripts/make-app-icon.swift.
icon:
	rm -rf build/AppIcon.iconset
	swift scripts/make-app-icon.swift build/AppIcon.iconset
	iconutil -c icns build/AppIcon.iconset -o Resources/AppIcon.icns

# Replaces the installed copy and relaunches it.
install: build
	bash scripts/install.sh "$(BUNDLE)"

run: build
	-pkill -x $(APP)
	open $(BUNDLE)

uninstall:
	-pkill -x $(APP)
	rm -rf $(INSTALL_TO)

clean:
	rm -rf .build build
