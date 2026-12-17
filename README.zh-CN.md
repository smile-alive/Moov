<div align="center">

# Moov

**原生的 iPhone 本地视频播放器。**

把视频放进来就能播，不用转码，不用注册，没有广告。

![iOS 26+](https://img.shields.io/badge/iOS-26%2B-black?logo=apple)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF)
[![License: MIT](https://img.shields.io/badge/License-MIT-green)](LICENSE)

[English](README.md) | 简体中文

<img src="docs/images/library-zh.png" width="260" alt="片库">&nbsp;&nbsp;<img src="docs/images/library-dark-zh.png" width="260" alt="片库深色模式">

<img src="docs/images/player-zh.png" width="840" alt="播放页手势：单击呼出控件，横滑拖动进度并预览画面，双击右侧快进，左侧纵滑调亮度">

</div>

## 为什么用 Moov

- **常见格式直接能播。** MKV、MP4、MOV、AVI、TS、WebM 文件里的 H.264、HEVC、AV1、VP9 视频直接播放。硬解不了的编码，Moov 自动改走软解。
- **原生 iOS 界面。** 用 SwiftUI 和 Apple 系统组件构建，使用 Liquid Glass 控件，支持深色模式、动态字体和旁白。
- **纯本地运行。** 不用登录，不接在线服务，不刮削元数据。文件只留在你的设备上。

## 功能

### 播放

- 手势：单击显示控件，双击跳转或暂停，横滑拖动进度，纵滑调亮度和音量，长按 2 倍速，捏合在 0.5 到 5 倍之间缩放，靠近适应和填充时自动吸附。
- 截图：按原始分辨率把当前画面存到「照片」。
- 倍速播放，0.5 到 2 倍。
- 播放时切换音轨，查看片源信息。
- 横竖屏切换按钮，系统开着竖排方向锁定也能横屏。
- 锁定模式，防止误触。
- 断点续播，不弹窗询问。
- 画中画、后台播放音频、锁屏和控制中心控制。

### 字幕

- 同目录同名字幕自动加载，播放时也能手动指定任意字幕文件。
- 支持 `.srt` `.ass` `.ssa` `.vtt` `.sup`。
- 字幕可以跟随「设置」>「辅助功能」里的系统样式，也可以自己调字号和描边。

### 片库

- 按目录浏览，带缩略图、观看进度、排序和搜索。
- 片库顶部有「继续观看」。
- 在 App 内新建、重命名、移动、删除文件和文件夹，支持多选。
- 可以查看片源信息。
- 从文件 App、通过 USB 连接 Finder、分享面板、AirDrop 导入。

界面支持英文和简体中文，跟随系统语言。

## 安装

Moov 不上架 App Store，用 Xcode 构建后安装到自己的 iPhone。

需要 Xcode 27、[XcodeGen](https://github.com/yonaskolb/XcodeGen) 和运行 iOS 26 及以上版本的 iPhone。

```sh
git clone https://github.com/smile-alive/Moov.git
cd Moov
make generate
make device TEAM=<team id> DEVICE=<udid>
```

- `TEAM` 是 Apple 开发者团队 ID，免费 Apple ID 也可以。`DEVICE` 是 `xcrun devicectl list devices` 列出的 UDID。
- 用免费 Apple ID 签名的 App 7 天后失效，重新执行一次 `make device` 即可。
- 第一次打开前，到「设置」>「通用」>「VPN 与设备管理」里信任你的开发者证书。

## 开发

工程文件 `Moov.xcodeproj` 由 `project.yml` 生成，不进版本控制。

```sh
make generate    # 生成工程，使用锁定的依赖版本
make test        # 在模拟器上跑单元测试，SIMULATOR=<名称> 可换模拟器
make lint        # 检查代码格式和 lint 规则
make help        # 列出全部命令
```

| 路径 | 内容 |
| --- | --- |
| `Moov/App` | 入口、本地化辅助 |
| `Moov/Library` | 片库、导入、文件管理 |
| `Moov/Media` | 片库和播放器共用的规则：文件类型、字幕匹配、续播门槛 |
| `Moov/Player` | 播放页、手势、控件、字幕、音轨 |
| `Moov/Persistence` | 播放进度等元数据（SwiftData） |
| `Moov/Settings` | 设置页 |
| `MoovTests` | 单元测试（Swift Testing） |
| `docs/PRD.md` | 产品规则 |

## 致谢

Moov 通过 [AetherEngine](https://github.com/superuser404notfound/AetherEngine) 播放视频，AetherEngine 基于 [FFmpeg](https://ffmpeg.org)。

## 许可证

Moov 自己的代码使用 [MIT 许可证](LICENSE)。Moov 链接了下列第三方组件，各自使用自己的许可证。

| 组件 | 许可证 | 链接方式 |
| --- | --- | --- |
| [AetherEngine](https://github.com/superuser404notfound/AetherEngine/tree/7.80.0) 7.80.0 | LGPL-3.0，带 App Store / DRM 例外 | 静态链接 |
| [FFmpeg](https://github.com/superuser404notfound/FFmpegBuild/tree/4.1.0)，由 FFmpegBuild 4.1.0 构建 | LGPL-2.1-or-later | 动态 framework，嵌入 App 的 `Frameworks/` |
| libdovi | MIT | 静态库，经 [LibDovi](https://github.com/superuser404notfound/LibDovi) |
| Anime4K | MIT | 着色器编译进 AetherEngine |

- AetherEngine 的源码就是上表链接指向的 tag 7.80.0。AetherEngine 许可证的例外条款允许通过 App Store 分发，对它自己的依赖不适用。
- FFmpeg 必须保持动态链接，用户才能换成自己构建的版本。各组件的许可证文本见 FFmpegBuild 的 [LICENSES](https://github.com/superuser404notfound/FFmpegBuild/tree/4.1.0/LICENSES) 目录。
- libdovi：Copyright (c) quietvoid and contributors，来自 [dovi_tool](https://github.com/quietvoid/dovi_tool)。
- [Anime4K](https://github.com/bloc97/Anime4K)：Copyright (c) 2019-2021 bloc97。

截图中的视频是生成的示例素材。
