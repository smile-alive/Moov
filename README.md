# Moov

Moov 是一个 iOS 本地视频播放器：播放你自己放进 App 的视频，格式覆盖全，手势顺手，界面干净。

Moov 不上架 App Store，用 Xcode 构建后签名安装到自己的 iPhone，步骤见[构建与运行](#构建与运行)。用免费 Apple ID 签名时，App 7 天后失效，重新执行一次 `make device` 即可。

## 功能

- 常见容器、编码和字幕格式直接播放，不需要转码；硬解不了的编码自动改走软解。
- 同目录同名字幕自动加载，也可以在播放页手动指定任意字幕文件；支持 `.srt` `.ass` `.ssa` `.vtt` `.sup`。
- 播放页手势：单击显示控件，双击跳转或暂停，横滑拖动进度，纵滑调亮度和音量，长按 2 倍速，捏合切换适应和填充，并有锁定模式。
- 断点续播，不弹窗询问；片库顶部有「继续观看」。
- 画中画、后台播放音频、锁屏和控制中心播放控制。
- 片库按目录浏览，带缩略图、观看进度、排序和搜索；可以在 App 内新建、重命名、移动、删除，并查看片源信息。
- 从文件 App、Finder USB、分享面板、AirDrop 导入。
- 界面支持英文和简体中文，跟随系统语言。

## 环境要求

- Xcode 27
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)
- iOS 26 及以上，仅 iPhone

## 构建与运行

工程文件 `Moov.xcodeproj` 由 `project.yml` 生成，不进版本控制。

```sh
make generate    # 生成工程并写入依赖锁文件
make test        # 在模拟器上跑单元测试，SIMULATOR=<名称> 可换模拟器
make device TEAM=<team id> DEVICE=<udid>    # 签名、构建并安装到 iPhone
```

签名团队不写进 `project.yml`，每次通过 `TEAM` 传入。`make help` 列出全部命令。

## 目录结构

| 路径 | 内容 |
| --- | --- |
| `Moov/App` | 入口、本地化辅助 |
| `Moov/Library` | 片库、导入、文件管理 |
| `Moov/Media` | 片库和播放器共用的规则：视频与字幕的文件类型、字幕匹配、续播门槛 |
| `Moov/Player` | 播放页、手势、控件、字幕、音轨 |
| `Moov/Persistence` | 播放进度等元数据（SwiftData） |
| `Moov/Settings` | 设置页 |
| `MoovTests` | 单元测试（Swift Testing） |
| `docs/PRD.md` | 产品规则 |
| `project.yml` | XcodeGen 工程定义 |

## 许可证

Moov 自己的代码使用 [MIT 许可证](LICENSE)。

Moov 链接了下列第三方组件，各自保留自己的许可证。

| 组件 | 许可证 | 链接方式 |
| --- | --- | --- |
| [AetherEngine](https://github.com/superuser404notfound/AetherEngine/tree/7.80.0) 7.80.0 | LGPL-3.0，带 App Store / DRM 例外 | 静态链接 |
| [FFmpeg](https://github.com/superuser404notfound/FFmpegBuild/tree/4.1.0)（FFmpegBuild 4.1.0 构建） | LGPL-2.1-or-later | 动态 framework，嵌入 App 的 `Frameworks/` |
| libdovi | MIT | 静态库，经 [LibDovi](https://github.com/superuser404notfound/LibDovi) |
| Anime4K | MIT | 着色器随 AetherEngine 编译进来 |

- AetherEngine 的源码就是上表链接指向的 tag 7.80.0。该许可证的例外允许通过 App Store 分发，对它自己的依赖不适用。
- FFmpeg 必须保持动态链接，用户才能换成自己构建的版本。各组件的许可证文本见 FFmpegBuild 的 [LICENSES](https://github.com/superuser404notfound/FFmpegBuild/tree/4.1.0/LICENSES) 目录。
- libdovi：Copyright (c) quietvoid and contributors，来自 [dovi_tool](https://github.com/quietvoid/dovi_tool)。
- [Anime4K](https://github.com/bloc97/Anime4K)：Copyright (c) 2019-2021 bloc97。
