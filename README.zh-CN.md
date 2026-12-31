<div align="center">

<img src="docs/images/icon.png" width="128" alt="Moov 图标">

# Moov

**原生的 iPhone 和 iPad 本地视频播放器。**

![iOS 27.2+](https://img.shields.io/badge/iOS-27.2%2B-black?logo=apple)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF)
[![License: MIT](https://img.shields.io/badge/License-MIT-green)](LICENSE)

[English](README.md) | 简体中文

<img src="docs/images/library-zh.png" width="260" alt="片库">&nbsp;&nbsp;<img src="docs/images/library-dark-zh.png" width="260" alt="片库深色模式">

<img src="docs/images/player-zh.png" width="780" alt="iPhone 上的播放控件">

</div>

## 功能

### 支持的格式

| 类型 | 格式 |
| --- | --- |
| 文件 | MKV、MP4、M4V、MOV、AVI、TS、M2TS、WebM、FLV、WMV |
| 视频编码 | H.264、HEVC、AV1、VP9 |
| 字幕 | `.srt` `.ass` `.ssa` `.vtt` `.sup` |

优先使用硬件解码，硬件不支持的编码使用软件解码。

### 播放

- 滑动调节进度、亮度和音量，双击快进、快退，长按 2 倍速，双指缩放
- 0.5 到 2 倍速播放、断点续播、音轨切换
- 画中画、后台播放、锁屏和控制中心控制
- 按视频原始分辨率截图
- 控件锁定、横竖屏切换
- 键盘快捷键

### 字幕

- 自动加载同目录的同名字幕，或手动选择字幕文件
- 使用系统字幕样式，或自定义字号和描边
- 调整字幕时间偏移

### 片库

- 按文件夹浏览，支持搜索、排序和继续观看
- 新建文件夹，重命名、移动和删除文件，支持批量操作
- 从文件 App、Finder、分享面板和 AirDrop 导入
- 查看编码、分辨率、音轨等片源信息

### 系统

- 适配 iPhone、iPad 和 iPhone Duo
- 支持深色模式、动态字体和旁白
- 支持英文和简体中文
- 视频保存在本机，不需要账号

## 安装

Moov 未上架 App Store，需要自行构建安装。

环境要求：

- Xcode 27.2
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)
- Apple Development 证书，免费 Apple ID 即可
- iOS 27.2 或 iPadOS 27.2 及以上版本的设备

在 shell 配置文件里设置：

```sh
export APP_TEAM_ID=<team id>
export APP_DEVICE_ID=<设备 udid>
export APP_BUNDLE_PREFIX=<前缀>
```

- `APP_TEAM_ID`：`security find-certificate -c "Apple Development" -p | openssl x509 -noout -subject` 输出里的 OU 字段
- `APP_DEVICE_ID`：设备 UDID，通过 `xcrun devicectl list devices` 查看
- `APP_BUNDLE_PREFIX`：Bundle ID 的第一段，默认是 `app`。一个 iOS Bundle ID 只能属于一个 Apple 账号，要换成自己的，例如 `com.example`

```sh
git clone https://github.com/smile-alive/Moov.git
cd Moov
make device    # 构建并安装到 iPhone 或 iPad
```

- 首次打开前，在「设置」>「通用」>「VPN 与设备管理」中信任开发者证书
- 免费 Apple ID 的签名有效期为 7 天，到期后重新运行 `make device`

在模拟器上运行不需要 Team ID：`make run IOS_SIM="<模拟器名称>"`。

## 开发

`Moov.xcodeproj` 由 `project.yml` 生成，不纳入版本控制。

```sh
make hooks       # 每次提交前自动运行 make lint
make generate    # 生成工程，使用锁定的依赖版本
make check       # 检查格式、跑测试、编译
make screenshots # 用 Samples 重拍 README 截图
make help        # 列出全部命令
```

Xcode 读不到上面的环境变量，要签名的构建都走 `make`。

| 路径 | 内容 |
| --- | --- |
| `Shared` | 文件操作、播放记录、字幕和播放的规则，界面文字和图标。不依赖 UIKit |
| `iOS` | iPhone 和 iPad 应用，包括片库、播放页和设置 |
| `iOSTests` | 单元测试（Swift Testing） |
| `iOSScreenshots` | README 截图脚本（XCUITest） |
| `Samples` | 生成的示例视频和字幕，用于截图和播放测试 |
| `docs/prd.md` | 需求文档 |
| `docs/dev-plan.md` | 开发方案 |

## 许可证

播放内核使用 [AetherEngine](https://github.com/superuser404notfound/AetherEngine)，它基于 [FFmpeg](https://ffmpeg.org)。

Moov 的代码使用 [MIT 许可证](LICENSE)，第三方组件使用各自的许可证：

| 组件 | 许可证 | 链接方式 |
| --- | --- | --- |
| [AetherEngine](https://github.com/superuser404notfound/AetherEngine/tree/7.87.0) 7.87.0 | LGPL-3.0，带 App Store / DRM 例外 | 静态链接 |
| [FFmpeg](https://github.com/superuser404notfound/FFmpegBuild/tree/4.4.0)，由 FFmpegBuild 4.4.0 构建 | LGPL-2.1-or-later | 动态 framework，嵌入 App 的 `Frameworks/` |
| libdovi | MIT | 静态库，经 [LibDovi](https://github.com/superuser404notfound/LibDovi) |
| Anime4K | MIT | 着色器编译进 AetherEngine |

- AetherEngine：源码见上表链接。许可证的例外条款允许通过 App Store 分发，但不适用于它的依赖。
- FFmpeg：必须保持动态链接，以便用户替换为自己构建的版本。许可证文本见 FFmpegBuild 的 [LICENSES](https://github.com/superuser404notfound/FFmpegBuild/tree/4.4.0/LICENSES) 目录。
- libdovi：Copyright (c) quietvoid and contributors，来自 [dovi_tool](https://github.com/quietvoid/dovi_tool)。
- [Anime4K](https://github.com/bloc97/Anime4K)：Copyright (c) 2019-2021 bloc97。

截图使用生成的示例视频。
