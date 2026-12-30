#!/bin/bash
# 重拍 docs/images 里的 README 截图，需要 ImageMagick。用法：capture.sh <iPhone 模拟器名称>
set -euo pipefail
cd "$(dirname "$0")/.."
command -v magick >/dev/null || { echo "ImageMagick not found: brew install imagemagick" >&2; exit 1; }

simulator=$1
# 用另一个前缀构建，Bundle ID 就和已装的 Moov 不同，不碰它的片库。
prefix=shots
bundle=$prefix.moov.Moov
derived=build/DerivedData-screenshots.noindex
raw=$PWD/build/screenshots
# 依赖有几百 MB，和 make build 共用一份。
build_args=(-project Moov.xcodeproj -scheme Moov-iOSScreenshots -derivedDataPath "$derived" -quiet
	-destination "platform=iOS Simulator,name=$simulator"
	-clonedSourcePackagesDirPath build/DerivedData.noindex/SourcePackages
	"APP_BUNDLE_PREFIX=$prefix")

xcodebuild build-for-testing "${build_args[@]}"

xcrun simctl bootstatus "$simulator" -b >/dev/null
appearance=$(xcrun simctl ui "$simulator" appearance)
restore() {
	xcrun simctl uninstall "$simulator" "$bundle"
	xcrun simctl uninstall "$simulator" "$bundle.screenshots.xctrunner"
	xcrun simctl status_bar "$simulator" clear
	xcrun simctl ui "$simulator" appearance "$appearance"
}
trap restore EXIT

xcrun simctl uninstall "$simulator" "$bundle"
xcrun simctl install "$simulator" "$derived/Build/Products/Debug-iphonesimulator/Moov.app"
documents=$(xcrun simctl get_app_container "$simulator" "$bundle" data)/Documents
mkdir -p "$documents" "$raw"
# 片库按加入时间倒序排列，拷贝顺序决定图里的顺序。
cp "Samples/Ocean Drive.mkv" "$documents/"
cp "Samples/City at Dusk.mov" "$documents/"
cp "Samples/Desert Highway.mkv" "$documents/"
cp -R Samples/Nature "$documents/"
# Coastline 只用来拍播放页，放进文件夹，免得首页列表过长。
cp Samples/Coastline.* "$documents/Nature/"
xcrun simctl status_bar "$simulator" override --time 9:41 \
	--batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3

TEST_RUNNER_MOOV_SCREENSHOT_DIR=$raw xcodebuild test-without-building "${build_args[@]}" \
	-parallel-testing-enabled NO

# 横屏截图的像素是竖的，靠方向标记转正。这里直接转像素并去掉标记，各种看图软件显示才一致。
for shot in "$raw"/{library,library-dark}-{zh,en}.png; do
	magick "$shot" -auto-orient -resize 552x -strip "docs/images/${shot##*/}"
done
for shot in "$raw"/player-{zh,en}.png; do
	magick "$shot" -auto-orient -resize 1680x -strip "docs/images/${shot##*/}"
done
