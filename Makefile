SHELL := /bin/bash
export CLANG_MODULE_CACHE_PATH := $(CURDIR)/.build/ModuleCache
.PHONY: app install test demo

app:
	bash scripts/package.sh

install: app
	@mkdir -p "$(HOME)/Applications"
	@test ! -e "$(HOME)/Applications/Today.app" || { echo "Today.app already exists. Quit it and replace it manually from dist/."; exit 1; }
	ditto dist/Today.app "$(HOME)/Applications/Today.app"
	open "$(HOME)/Applications/Today.app"

test:
	mkdir -p .build/checks
	swiftc -D STANDALONE Sources/TodayCore/*.swift Tests/TodayCoreTests/*.swift scripts/Check.swift -o .build/check
	.build/check
	swiftc -parse-as-library -whole-module-optimization -emit-module -emit-object -module-name TodayCore \
		-emit-module-path .build/checks/TodayCore.swiftmodule Sources/TodayCore/*.swift -o .build/checks/Core.o
	swiftc -I .build/checks Sources/Today/Model.swift Sources/Today/PanelWindow.swift Sources/Today/CalendarWriter.swift scripts/CheckPreferences.swift .build/checks/Core.o -o .build/checks/preferences
	.build/checks/preferences

demo:
	swift build --product Today
	.build/debug/Today --demo .build/frames
	cp .build/frames/demo.gif docs/demo.gif
