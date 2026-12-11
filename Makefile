SWIFT_SOURCES := Moov MoovTests
# Moov.xcodeproj 是生成物、不进版本控制，依赖锁文件放在仓库根目录，生成工程后拷进去。
RESOLVED := Moov.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved
SIMULATOR ?= iPhone 18 Pro

.PHONY: help generate lock test device lint format

help:
	@echo "generate  create Moov.xcodeproj from project.yml with the pinned dependencies"
	@echo "lock      save the resolved dependency versions after an upgrade"
	@echo "test      run unit tests on the simulator (SIMULATOR=name to change)"
	@echo "device    build, sign and install on an iPhone (TEAM=<team id> DEVICE=<udid>)"
	@echo "lint      check formatting and lint rules, fails on any finding"
	@echo "format    rewrite sources in place"

generate:
	xcodegen generate --quiet
	mkdir -p $(dir $(RESOLVED))
	cp Package.resolved $(RESOLVED)

lock:
	cp $(RESOLVED) Package.resolved

test:
	xcodebuild test -project Moov.xcodeproj -scheme Moov \
		-destination 'platform=iOS Simulator,name=$(SIMULATOR)' \
		-clonedSourcePackagesDirPath .build/spm -derivedDataPath .build/dd \
		CODE_SIGNING_ALLOWED=NO

# 签名团队不写进 project.yml，每次从命令行传入：make device TEAM=XXXXXXXXXX DEVICE=<udid>
device:
	@test -n "$(TEAM)" || { echo "usage: make device TEAM=<team id> DEVICE=<device udid>"; exit 1; }
	@test -n "$(DEVICE)" || { echo "usage: make device TEAM=<team id> DEVICE=<device udid>"; exit 1; }
	xcodebuild build -project Moov.xcodeproj -scheme Moov -destination 'id=$(DEVICE)' \
		-clonedSourcePackagesDirPath .build/spm -derivedDataPath .build/dd-device \
		-allowProvisioningUpdates DEVELOPMENT_TEAM=$(TEAM) CODE_SIGN_STYLE=Automatic
	xcrun devicectl device install app --device $(DEVICE) .build/dd-device/Build/Products/Debug-iphoneos/Moov.app

lint:
	swift format lint --strict --recursive --parallel $(SWIFT_SOURCES)

format:
	swift format format --in-place --recursive --parallel $(SWIFT_SOURCES)
