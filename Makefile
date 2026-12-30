# 让 Spotlight 跳过构建目录，避免搜到两份同名的 app。
DERIVED := build/DerivedData.noindex
# 本机的签名信息只从环境变量读，不写进仓库。
APP_BUNDLE_PREFIX ?= app
BUNDLE_ID := $(APP_BUNDLE_PREFIX).moov.Moov
IOS_SIM ?= iPhone 18 Pro
SAMPLE ?= $(CURDIR)/Samples/Coastline.mp4
# Team ID 和设备标识写成 $$VAR，由 shell 展开，make 打印命令时不会带出它们的值。
XCODEBUILD := xcodebuild -project Moov.xcodeproj -scheme Moov -derivedDataPath $(DERIVED) -quiet \
	APP_TEAM_ID="$$APP_TEAM_ID" APP_BUNDLE_PREFIX=$(APP_BUNDLE_PREFIX)
IOS_APP := $(DERIVED)/Build/Products/Debug-iphonesimulator/Moov.app
DEVICE_APP := $(DERIVED)/Build/Products/Release-iphoneos/Moov.app
# 工程不入库，依赖锁文件放在仓库根目录，生成工程后拷进去。
RESOLVED := Moov.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved

.PHONY: help generate lock build test lint format check run release device screenshots hooks clean

help:
	@awk -F ':.*## ' '/^[a-z-]+:.*## / { printf "%-15s %s\n", $$1, $$2 }' Makefile

need-%:
	@test -n "$${$*}" || { echo "error: $* is not set, see Install in README.md"; exit 1; }

generate: ## create Moov.xcodeproj from project.yml with the pinned dependencies
	xcodegen generate --quiet
	@mkdir -p $(dir $(RESOLVED))
	cp Package.resolved $(RESOLVED)

lock: ## save the resolved dependency versions after an upgrade
	cp $(RESOLVED) Package.resolved

build: generate ## build the app for the simulator (Debug)
	$(XCODEBUILD) -destination 'generic/platform=iOS Simulator' -configuration Debug build

# 测试要由 app 承载，只能在模拟器上跑。结果保存在 build/tests.xcresult，可用 Xcode 打开查看。
test: generate ## run the unit tests on a simulator (IOS_SIM="iPhone 18 Pro", SAMPLE=<video>)
	@trash build/tests.xcresult 2>/dev/null; true
	TEST_RUNNER_MOOV_SAMPLE_VIDEO='$(SAMPLE)' $(XCODEBUILD) \
		-destination 'platform=iOS Simulator,name=$(IOS_SIM)' -resultBundlePath build/tests.xcresult test

# 单独检查 git ls-files 的退出状态，避免获取文件列表失败时 lint 误报通过。
SWIFT_FILES = git ls-files -z -co --exclude-standard '*.swift' > build/swift-files || exit 1

lint: ## check formatting and lint rules, fails on any finding
	@mkdir -p build && $(SWIFT_FILES) && xargs -0 swift format lint --strict --parallel < build/swift-files

format: ## rewrite sources in place
	@mkdir -p build && $(SWIFT_FILES) && xargs -0 swift format format --in-place --parallel < build/swift-files

check: lint test build ## lint, test and build, the gate before committing

run: build ## build, install and launch on a simulator (IOS_SIM="iPhone 18 Pro")
	xcrun simctl bootstatus "$(IOS_SIM)" -b
	xcrun simctl install "$(IOS_SIM)" $(IOS_APP)
	xcrun simctl launch --terminate-running-process "$(IOS_SIM)" $(BUNDLE_ID)

release: need-APP_TEAM_ID need-APP_DEVICE_ID generate
	$(XCODEBUILD) -destination "id=$$APP_DEVICE_ID" -configuration Release -allowProvisioningUpdates build

# 免费账号签的 app 7 天后失效，重新运行一次即可，数据还在。
device: release ## build (Release), install and launch on the iPhone in APP_DEVICE_ID
	xcrun devicectl device install app --device "$$APP_DEVICE_ID" $(DEVICE_APP)
	xcrun devicectl device process launch --device "$$APP_DEVICE_ID" --terminate-existing $(BUNDLE_ID)

screenshots: generate ## retake the README screenshots in docs/images (IOS_SIM=<iPhone name>)
	iOSScreenshots/capture.sh "$(IOS_SIM)"

hooks: ## run make lint before every git commit
	git config core.hooksPath .githooks

clean: ## move build outputs and the generated project to the Trash
	trash build Moov.xcodeproj Config 2>/dev/null || true
