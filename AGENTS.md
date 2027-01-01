# Moov

iPhone、iPad 和 iPhone Duo 上的本地视频播放器。只播放放进 App 的文件，没有网络播放，不需要账号。

动手前先看 `docs/prd.md`，它写的是 App 现在的行为。改了行为，同一次把它也改掉。

## 不能破的约束

**用户的文件和播放记录**

- 从外部导入走 `LibraryFiles.importFiles`：先拷进暂存目录，整批拷完再移入片库，失败或取消时撤回本批副本。
- 移动、改名和导入都不覆盖已有文件，重名时加序号或整组拒绝，规则在 `ConflictPolicy.swift` 和 `LibraryFiles.swift`。
- 打开外部文件后只清理系统放进 Inbox 的副本，其他路径是用户的原件，不能删。
- 删除走 `PendingDeletion`：先从片库隐藏，提示条到时才真正删除。片库里不要另写直接删文件的入口。
- 文件操作前检查目标是否正在播放，正在播放的抛 `LibraryError.playing`。
- 移动、改名、删除视频时，字幕和播放记录要跟着处理。字幕归哪个视频只由 `SubtitleMatcher` 判断，删除前先算完全部归属。
- 数据库打不开时 App 启动就会崩溃（`MoovApp.swift` 里的 `fatalError`）。改 `PlaybackRecord` 的字段前，先确认旧数据库还能打开。
- 播放记录存相对路径，App 容器路径变化后才能找到文件。
- 给用户的字幕文件转码时写临时副本，不改原文件。

**授权**

- 直接依赖只有 AetherEngine（LGPL-3.0），FFmpeg 以动态 framework 嵌入。改依赖或链接方式时，同步改两份 README 的许可证表。

## 代码放哪里

| 位置 | 放什么 |
| --- | --- |
| `Shared/` | 图标、界面文字，以及不依赖 UIKit、别的端也能用的模型和规则。不引用 `iOS/` 里的类型 |
| `Shared/Media` | 片库和播放器共用的规则，不引用界面和引擎 |
| `Shared/Library` | 片库的数据和文件操作。`LibraryFiles` 读写文件，`Manage/` 是拷贝、移动和待删除状态 |
| `Shared/Player` | 播放设置、播放阶段和判断规则（`PlaybackPolicy`）、片源信息、时间和缩放的规则。设置的键和默认值在 `PlayerSettings.swift` |
| `Shared/Subtitles` | 选轨、时间偏移、编码转换、字幕时钟 |
| `Shared/Persistence` | SwiftData 播放记录。视图只拿 `PlaybackSnapshot`，不拿记录对象 |
| `iOS/App` | 入口。全 App 共用一个引擎和一个 `PlaybackStore`，在 `MoovApp` 里创建后往下传 |
| `iOS/Library` | 片库界面，`LibraryFolderModel` 算列表。`List/` 给 iPhone 和 Duo 外屏，`Grid/` 给 iPad 和 Duo 内屏，`Manage/` 是导入、移动、改名和删除的界面，`Preview/` 是缩略图的生成和缓存 |
| `iOS/Player/Core` | `PlayerModel` 管播放状态，`FoldLayout` 是 Duo 半折的布局 |
| `iOS/Player` 的 `Controls/`、`Gestures/`、`HUD/` | 按钮和进度条、UIKit 手势层、手势提示 |
| `iOS/Player/Subtitles` | 字幕绘制、样式和字幕面板 |
| `iOS/Player/System` | 画中画、锁屏信息、转屏、存照片 |
| `iOS/Settings` | 设置页 |
| `iOS/Common` | 导航路由和多个功能共用的界面辅助代码 |
| `Samples` | 截图和测试用的样片，都用 ffmpeg 生成，总量保持在 20 MB 左右，不放有版权的片子 |

能不打开界面就测的判断和计算，写成独立类型并在 `iOSTests` 补测试，不写在视图里。

## 写法和容易踩的坑

**并发**

- 工程默认主线程隔离。后台用到的类型写 `nonisolated`，传给系统、会在后台队列执行的闭包写 `@Sendable`。漏写时编译不报错，运行时崩溃。

**引擎**

- 画面只通过 `AetherPlayerSurface` 显示。除了 `PictureInPictureController`，不要直接碰视频图层。引擎会在硬解和软解之间自动选，两条路径用的图层和画中画接法不同，播放功能要两条都验。
- 引擎的 `@Published` 在 `willSet` 时通知，回调里直接读引擎属性会拿到旧值。
- `stop()` 会把时间置零，并清掉音轨、倍速和锁屏信息，重新加载后要恢复。旧播放页关闭时会停止共用的引擎，等它关闭再打开新视频。
- 异步任务操作引擎前核对 `loadGeneration`，过期的任务不能再动引擎。
- 播放时钟更新很频繁。进度条和字幕各自订阅，不要让整个播放页跟着刷新。

**字幕**

- 引擎只给出字幕条目，绘制由 App 做。没有接 libass，ASS 按纯文本显示。
- 引擎每次加载都会重新分配外挂字幕的轨道 ID，保存选择用 `SubtitleTrackKey`，不存 ID。
- 引擎读不了 GB18030、Big5、Shift-JIS 和 EUC-KR，由 `SubtitleTranscoder` 转成 UTF-8。
- 改支持的字幕格式时，同步改两份 README 和 `docs/prd.md` 里的扩展名列表，写成 `.srt` 这种形式，`DocumentedFormatsTests` 会核对。
- 改支持的视频格式时，同步改 `project.yml` 里的 `CFBundleDocumentTypes`，`LibraryManageTests` 会核对。

**布局和 iPhone Duo**

- 判断大布局用 `isRegularLayout`，不按机型判断。Duo 内屏横竖都是 regular 尺寸类，判断横竖屏要看宽高。
- Duo 半折时 `FoldLayout` 按折痕算出画面、控件和提示各自的边距。只调边距，不切换视图结构，否则开合时播放画面会重建。
- Duo 开合时片库在列表和网格之间互换，转屏时网格的列数会变，滚动位置都由 `TopItemRestorer` 恢复。
- 播放页各层用 `fillsVerticalBarArea()` 占满 Duo 摄像头那一侧，再由靠边的那一行自己避开摄像头。
- 转屏只通过 `PlayerOrientation` 限制可选方向，不指定方向。指定的方向在 Duo 内屏撤不掉。

**界面**

- 片库里增删、撤销和进出选择模式的动画统一用 `Animation.libraryChange`。
- 播放页的动画要响应「减弱动态效果」，手势和点按都要给 VoiceOver 提供等效动作。
- 播放页的按钮用 `PlayerControlsLayer.typeSizes` 限制字号，文件名、进度时间和面板不限制。
- 新增触感前先看 `docs/prd.md` 第 3.3 节，同一类事件用同一种。
- 界面文字英文写在代码里，简体中文补进 `Shared/Localizable.xcstrings`，两种语言都要有。给译者看的 `comment` 用英文。

**其他**

- 拷贝、枚举大目录这类同步读写用 `OffMain.run` 放到后台。
- 影响用户的错误用弹窗或页面告诉用户，其余写进 `Logger`，subsystem 用 `app.moov.Moov`。
- 有上限的简单做法，在注释里写明限制和什么时候要改。

## 命令

| 什么时候 | 跑什么 |
| --- | --- |
| 第一次克隆后 | `make hooks`，提交前会自动跑 `make lint` |
| 改了 `project.yml` 或增删文件 | `make generate` |
| 每次改完代码 | `make check`，格式问题用 `make format` 修 |
| 升级依赖 | 改 `project.yml` 里的版本，跑 `make test`，再跑 `make lock` 更新 `Package.resolved`。两份 README 和 `docs/prd.md` 里的版本号一起改 |
| 改了 README 截图里的界面 | `make screenshots`，需要 ImageMagick |
| 装到 iPhone | `make device`，固定按 Release 构建 |

- `make test` 在模拟器里运行 `app.moov.Moov`，会关掉正在用的 Moov。默认用 iPhone 18 Pro 和 `Samples/Coastline.mp4`，用 `IOS_SIM` 换模拟器，用 `SAMPLE` 换片子。测试明细在 `build/tests.xcresult`。
- 不想动模拟器里已有的 Moov 和片库时，加上 `APP_BUNDLE_PREFIX=<前缀>` 装一份测试副本，例如 `make run APP_BUNDLE_PREFIX=try`，用完卸载。
- 改了布局，要看 iPhone、iPad 和 Duo 内外屏的横竖屏。
- 不要给 `xcodebuild` 加 `-skipPackageUpdates`。本机依赖缓存比 `Package.resolved` 旧时会拉取失败。
- 模拟器没有 HEVC 硬解，也测不了画中画、音量手势和真实亮度。这些要在真机上看，没看过的如实写明。
- 模拟器上看日志用 `SIMCTL_CHILD_OS_ACTIVITY_DT_MODE=enable xcrun simctl launch --console-pty <UDID> app.moov.Moov`，`log show` 抓不到。
