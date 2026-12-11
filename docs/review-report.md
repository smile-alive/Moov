# Moov 代码审查报告

范围：`Moov/`、`MoovTests/`、`project.yml`、`Makefile`、`docs/PRD.md`。共 62 条发现：中风险 10 条，低风险 52 条，没有高风险。

可信度两档。「已确认」指代码事实和后果都能从源码推出，或已在模拟器、真机上复现。「推测，未复现」指代码事实成立，后果依赖运行时行为，还没复现。

编号 `D{维度号}-{序号}`，全篇唯一，第 3 节按编号引用。

## 1 整体评价

本报告对应 2026-12-10 修复前的代码状态。

结论：结构清楚，规则抽得干净，本地化和无障碍做得细。风险集中在三处：导入和「结束后重载」两条异步路径、`PlayerModel` 与 `LibraryFolderView` 两个大对象没有测试、模块之间循环依赖。

- 好的地方：不碰引擎的规则抽成纯函数并带单测（`PlaybackPolicy`、`ZoomPolicy`、`ResumePolicy`、`MediaPreviewQueue`）；异步结果用 `loadGeneration` 丢弃过期值；取消语义统一成 `CancellationError`；注释只写 WHY，没有 TODO。
- 欠账：`PlayerModel` 的结束后 seek、重载、失败分类，和 `LibraryFolderView` 的加载、搜索、删除清理，状态多、没有测试接缝，几个行为缺陷（D12-2、D12-3、D7-2、D10-2）都出在这里。`SubtitleModel` 里同一概念有多种表示（D2-1、D10-3、D7-1）。Persistence、Library、Player 三个目录互相引用（D13-1）。
- 产品体验：主路径顺畅，问题集中在边界场景，包括拷贝出错或离开页面后导入失控（D5-1、D12-1）、结束后重载丢手选音轨（D12-2）、画中画期间还能切填充（D9-1）、VoiceOver 锁定后找不到解锁按钮（D11-1），以及所有者真机报告的三项（D12-4 到 D12-6）。

验证现状：
- PASS（模拟器）：旧 SwiftData 库加可选字段后正常打开且「继续观看」保留；观看进度圆环；视频行无箭头、文件夹行有箭头；长名称两行加中间截断；片库横屏布局；播放页跟随设备方向、锁定固定方向、解锁恢复；编辑模式工具栏。
- PASS：完整测试 202 个、27 个 suite 全部通过。
- 模拟器复现：播放结束后点进度条中间，从头重播而不是跳到点的位置（D12-3）；播放结束后单次点后退按钮正常后退（D12-8，连续双击仍未复现）。
- UNKNOWN（只能真机验证）：硬件解码、后台音频、画中画、HDR 标签、PGS、VoiceOver 实测、跨卷导入的进度与取消、「用 Moov 打开」去重。

## 2 按维度的发现

格式：编号、风险、可信度、位置、问题和后果。每个维度末尾的「其余」一行列出同维度的其他发现。

### 2.1 函数式思维

- **D1-1** 低 / 已确认 / `Moov/Player/Subtitles/Model/SubtitleModel.swift:46` `prepareLoad(for:options:)`：会 `throw` 的读目录放在第一行，抛错时后面的 `preferredSubtitleLanguages`、`skipsContainerAttachments` 都没设上，这次加载忽略字幕语言偏好。纯配置和 I/O 混在一个函数里是根因。触发条件窄，目录读不了时视频多半也加载失败。

### 2.2 归一化思维

- **D2-1** 低 / 已确认 / `SubtitleModel.swift:10` `TrackItem.key`：`SubtitleTrackKey` 存成 `String`，选轨时再解析回来（`SubtitleSelectionPolicy.swift:26`），解析失败时 `select` 静默什么都不做；`initialChoice` 已解析出 key 却用字符串比较。
- **D2-2** 低 / 已确认 / `Moov/Player/Core/MediaInfoFormatter.swift:101` `resolutionLabel(width:height:)`：档位按横屏阈值套用，1080×1920 竖屏显示成 1440p，720×1280 显示成 1080p。三处调用都用它。

### 2.3 声明式思维

- **D3-1** 低 / 推测，未复现 / `Moov/Library/Manage/NamePromptModifier.swift:67` `presentRetry`：失败后用没人取消的延时 `Task` 重新弹框，绕过了「播放页盖住片库时不弹框」的清理（`LibraryFolderView.swift:165`），重试框可能盖在播放页上。
- **D3-2** 低 / 已确认 / `Moov/Player/HUD/PlayerHUDLayer.swift:174` `announce`：VoiceOver 播报规则分在 View 的 `onChange` 和 `PlayerModel.showZoomHUD`（`PlayerModel.swift:656`）两处；加速期间 `scheduleHUDClear` 把 `hud` 改回 `.speed`，「2× 速度」会被再播一遍。
- **D3-3** 低 / 已确认 / `Moov/Library/Manage/DeletionConfirmation.swift:6`：手工派生 `isPresented` 和 `presenting`。项目规范（swiftui-pro `navigation.md`）要求单个可选值驱动时用 `confirmationDialog(_:item:)`，本机 Xcode 27.2 已提供。

### 2.4 职责分离 / 分层

- **D4-1** 低 / 已确认 / `Moov/Library/LibraryFolderView.swift`（536 行、23 个 `@State`）：加载、搜索、删除清理的规则写在 View 里，没有测试接缝。「过期加载被丢弃」「删除部分失败只清理已不存在的项」两条规则没有测试。修法见建议 7。

### 2.5 错误优先与早期返回

- **D5-1** 中 / 已确认 / `Moov/Library/Manage/FileCopy.swift:18` `copy` 的回调：除取消外一律返回 `COPYFILE_CONTINUE`。copyfile(3) 文档写明数据回调遇错返回 `CONTINUE` 会重试写入，所以跨卷拷贝遇到目标写满或掉线时无限重试，不抛错也不结束，`ENOSPC` 映射走不到，用户只能点取消。
- **D5-2** 低 / 推测，未复现 / `Moov/Player/Core/PlayerModel.swift:436` `load(from:holdingTimeline:)`：成功分支只对 `phase` 做半个守卫，`await` 期间引擎已发布 `.error` 时，字幕和画中画会话仍会照常建立。窗口很窄。

### 2.6 配置与行为分离

- **D6-1** 低 / 已确认 / `PlayerHUDLayer.swift:117` 与 `Moov/Player/Controls/PlayerControlsLayer.swift:44`：横屏顶部 20 pt 写两份；预览卡片宽 160 pt（`PlayerHUDLayer.swift:139`）与 `Moov/Player/HUD/ScrubPreviewLoader.swift:31` 的 `160 * 3` 隐式耦合，都只靠注释保持一致。
- **D6-2** 低 / 已确认 / `Moov/Player/Gestures/PlayerGestureOverlay.swift:150` `Coordinator.skip`：双击步长直接读 `UserDefaults`，带一个走不到的 `stored > 0 ? stored : Default` 兜底（`registerDefaults` 启动时已注册）。`PlayerSettings` 补一个读取函数即可。

### 2.7 数据流 / 管道

- **D7-1** 低 / 已确认 / `Moov/Player/Subtitles/UI/SubtitlePanel.swift:68` 与 `SubtitleModel.swift:102` `adjustOffset(by:)`：两个调用方手里都是绝对值，先减成增量，model 再加回；「重置」写成 `adjustOffset(by: -subtitles.offset)`（`:79`）。改成 `setOffset(_:)` 并调 `SubtitleOffset.clamped` 后，`SubtitleOffset.adjusted` 只剩测试在用，可以删。
- **D7-2** 低 / 推测，未复现 / `PlayerModel.swift:554` `seekEvents` 的 sink：精确 seek 会同步顶掉上一次节流 seek，引擎发 `.superseded`，sink 把它当落点清掉 `landingTarget`。`SeekEvent` 文档写明只有 `.landed` 才能读时钟。进度可能先跳回旧位置再到落点，主要在软解路线。
- **D7-3** 低 / 已确认 / `Moov/Persistence/PlaybackStore.swift:19` `record(for:)`（插入在 `:33`，调用点 `PlayerModel.swift:143`）：播放成功前就插入 `updatedAt = .now` 的记录，打不开或加载中退出的视频会排到「最近播放」最前。进度条和「继续观看」有 `duration > 0` 守卫，不受影响。

### 2.8 领域语言与命名

- **D8-1** 低 / 已确认 / `Moov/Player/Subtitles/UI/SubtitleOverlay.swift:26` `usesOwnStyle` 与 `SubtitlePanel.swift:17` `styleLocked`：同一条规则（样式只对非 ASS 字幕生效，PRD 第 226 行）两个名字、两套条件，前者只看 `isASS`，后者看 `isASS || isBitmap`；`usesOwnStyle` 为 true 时用的反而是默认样式，名字和含义相反。今天无害，改条件会漏一边。
- **D8-2** 低 / 已确认 / `Moov/Library/LibraryView.swift:58`：「是不是视频、字幕」的扩展名判断散在 7 处（`LibraryFolderView.swift:409`、`LibraryFiles.swift:293`、`:485`、`SubtitleMatcher.swift:25`、`:55`、`SubtitleModel.swift:127`）。加一种格式要改 7 处。
- **D8-3** 低 / 已确认 / `PlaybackStore.swift:111` `removed(_:)`：用 `replacingPrefix(path, with: path, in:) != nil` 表示「在这个路径下」，仓库其他地方都直接写 `x == p || x.hasPrefix(p + "/")`（`LibraryFiles.swift:170`、`MoveDestination.swift:16`）。

### 2.9 不变量与前置条件

- **D9-1** 中 / 已确认 / `PlayerModel.swift:330` `setPictureMode(_:)`：`pinchChanged`（295）、`restoreDefaultPictureMode`（322）、`applyPendingDefaultFill`（485）都守着「画中画期间保持 fit」，只有这个入口漏了。画中画运行时底栏按钮（`PlayerBottomBar.swift:52`）照常可点，画面被切成填充。窗口的实际表现 UNKNOWN，需真机确认。
- **D9-2** 低 / 已确认 / `Moov/Library/LibraryFiles.swift:302` `importNames` 的 `join`：字幕只按 stem 配对，不看来源文件夹。`[A/Movie.mkv, B/Movie.mkv, A/Movie.zh.srt, B/Movie.en.srt]` 会让 B 的英文字幕挂到 A 的视频下，`Movie 2.mkv` 没有字幕，与顺序无关。需在文档选择器里跨文件夹多选才触发。

### 2.10 状态管理层

- **D10-1** 低 / 已确认 / `Moov/Library/VideoRow.swift:54`、`ContinueWatchingRow.swift:40`、`Moov/Library/Preview/MediaPreviewQueue.swift:15`：文件拷贝中 `cacheKey` 反复变化，`onDisappear` 只撤销新 key，旧 key 留在队列里，轮到它时对已变化的文件完整 probe 和抽帧（4K 解码器每个 100 MB 以上），还会再触发一轮全栈重载。
- **D10-2** 低 / 已确认 / `LibraryFolderView.swift:376` `delete(_:)`：`:396` 先 `busy = nil`，`:397` 才 `await reload()`，重载完成前被删的行和「继续观看」还能点，点开是「文件已被移走」的失败页。窗口多长取决于片库大小，搜索状态下还要重新枚举全树，没有测量。不丢数据。
- **D10-3** 低 / 已确认 / `SubtitleModel.swift:33` `file`、`record`、`store`、`isSessionLoaded`：四个并行字段表示一个「会话已加载」，只在 `sessionDidLoad` 一起赋值。`PlayerModel.init` 手里已有 `file` 和 `store`，却只传 `engine`，所以可选链散在 `adjustOffset`、`persist`、`importSubtitle`。

其余：**D10-4** 低 / 已确认 `LibraryFolderView.swift:72`、`:249` `body` 读整个 `previews` 字典，每出一张缩略图就重跑搜索池过滤和列表排序。

### 2.11 UI 层与 Apple 设计规范

- **D11-1** 中 / 已确认 / `PlayerModel.swift:360` `handleSingleTap`、`Moov/Player/PlayerView.swift:33`：VoiceOver 下锁定后，解锁按钮 3 秒自动消失（不像 `autoHides` 那样豁免 VoiceOver），`showControls()` 锁定时又直接 `return`，读屏用户要在 3 秒内找到并双击；手势层的 hint 在锁定时仍读「显示或隐藏播放控件」。
- **D11-2** 低 / 已确认 / `Moov/Library/Manage/ProgressCard.swift:22`：「取消」点击区域只有文字高，约 22 pt，低于 PRD 2.2 的 44 pt；导入期间它是唯一的中断入口。
- **D11-3** 低 / 已确认 / `Moov/Player/Controls/PlayerScrubber.swift:53`：VoiceOver 的值写死成 `"m:ss / m:ss"`，不本地化，读屏逐字读出冒号和「斜杠」；HUD 的 `HUDFormat.seekDetail` 已用本地化句式。

其余：**D11-4** 低 / 推测，未复现 `PlayerStatusLayer.swift:27` 失败页「重试」「关闭」约 34 到 36 pt；**D11-5** 低 / 推测，未复现 `PlayerControlsLayer.swift:24` 底部渐变固定 180 pt，大字号下盖不住文件名和时间；**D11-6** 低 / 已确认 `PlayerView.swift:71` 播放中关掉 VoiceOver 后没人重新安排隐藏，控件常驻到下一次点击；**D11-7** 低 / 推测，未复现 `PlayerView.swift:35` magic tap 和 escape 挂在手势层兄弟元素上，焦点在控件上时可能收不到。

### 2.12 产品逻辑流畅性

- **D12-1** 中 / 已确认 / `LibraryFolderView.swift:125` `.navigationBarBackButtonHidden(isEditing)`：子文件夹里导入时，返回按钮和边缘右滑都没挡，返回后页面销毁，`importTask`、`busy`、`importProgress` 随之消失。卡片和「取消」看不到，拷贝在后台继续，结束时的错误和「已导入字幕」提示丢失，违反 PRD 4.1「拷贝期间列表和工具栏不可操作」。「用 Moov 打开」替换路径也会弹掉这个页面。
- **D12-2** 中 / 已确认 / `PlayerModel.swift:413` `load(from:holdingTimeline:)`：先 `engine.stop()` 清掉当前音轨，再只带 `preferredAudioLanguages` 加载。结束后拖回进度条、双击左侧、「重新播放」、「重试」都走这里，手选的音轨被换回默认。字幕选择存在 record 里会恢复，只有音轨丢。
- **D12-3** 中 / 已确认 / `Moov/Player/Core/PlaybackPolicy.swift:24` `reloadsAfterEnd`、`PlayerModel.swift:243` `scrubEnded`：播放结束后点进度条中间，模拟器里从头重播，没有跳到点的位置。原因：无 thumb 的 Slider 拖动是相对的，轻触不改值，按下和松开仍触发 `onEditingChanged`，`scrubEnded(commit: true)` 照样提交 `commitSeek(to: currentTime)`。结束时时钟停在结尾前不到 0.5 s（引擎注释记录过 12.0 s 片源停在 11.97 s），严格的 `target < duration` 成立，于是在片尾重载；引擎把结尾前 0.5 s 算片尾，重载后 `play()` 先跳回 0。

真机反馈（来源：所有者在真机上的报告）：

- **D12-4** 中 / 已确认 / `Moov/Player/Gestures/SystemVolume.swift:12`：播放时按物理音量键没有任何音量提示。`SystemVolume` 把透明 `MPVolumeView` 留在窗口里，目的是不让系统音量 HUD 弹出（PRD 2.1 也这样要求）；Moov 自己的音量浮层只由右半屏竖滑触发（`PlayerGestureOverlay.swift:234`），仓库里没有观察 `outputVolume` 的代码，所以按键时系统和 Moov 都不出提示。
- **D12-5** 中 / 已确认 / `Moov/Player/PlayerView.swift:75`：播放时退到桌面，再点画中画窗口回到 App，界面是竖屏且转不回横屏。所有者确认当时系统的竖排方向锁定开着，转动设备不会转屏，只能靠 App 自己请求方向。原因是回到前台后没有再请求。`PlayerOrientation.request(forAspect:)` 只在 `videoAspect` 首次出现时调一次，`scenePhase` 的处理（`:65`）不碰方向；`restoreUserInterfaceForPictureInPictureStop...` 直接 `completionHandler(true)`（`Moov/Player/System/PictureInPictureController.swift:127`）。
- **D12-6** 低 / 已确认 / `Moov/Player/System/PictureInPictureController.swift:59` `rebuild()`、`Moov/Player/Core/PlayerSettings.swift`：需要一个设置项，回到桌面时不自动出画中画。所有者确认小窗是不点按钮自动出现的。代码和引擎里都没有设置 `canStartPictureInPictureAutomaticallyFromInline`，触发机制 UNKNOWN，解决条件见建议 5。

其余：
- **D12-7** 低 / 已确认 `LibraryView.swift:51` 「用 Moov 打开」的 `.disabled(!openings.isEmpty && !isPlayerVisible)` 加在整个 `NavigationStack` 上，片库导入卡片的「取消」随之失效；两张卡片居中叠在一起，播放中打开时还盖在播放/暂停键上（`:52`，由布局推出，没有在界面上看过）。
- **D12-8** 低 / 已确认 `PlayerModel.swift:205` `skip`：结束后单次点后退按钮能正常后退（模拟器已验证），但跳转 HUD 刚出现就被 `load` 清掉（`:678` 起的 `Task` 在 `skip` 返回后把 `hud` 置 nil）；连续双击后几下被吞（`load` 把 `phase` 改成 `.loading`，`acceptsSkip` 拒绝后几下；推测，未复现）。
- **D12-9** 低 / 已确认 `LibraryFolderView.swift:491` `fillSearchPool`：枚举失败后同一次加载内不重试，换搜索词仍是同一个错误。
- **D12-10** 低 / 推测，未复现 `IncomingFile.swift:28`、`LibraryView.swift:63`：同一个外部文件快速连续「用 Moov 打开」两次会复制两份，违背 PRD 4.1 去重。
- **D12-11** 低 / 推测，未复现 `ImportRunner.swift:28`：后台时间用完时导入被静默撤销，回前台没有说明。
- **D12-12** 低 / 推测，未复现 `PlaybackStore.swift:123` `save`（`:166` `fetch` 同理）：`assertionFailure` 让磁盘满时 Debug 包在播放中崩溃，而本项目就装 Debug 包。
- **D12-13** 低 / 已确认 `Moov/Library/Manage/MoveSheet.swift:117` `requestNewFolder`：没选目标时新文件夹建在片库根目录，当前文件夹那一行被停用选不中（`:96`），所以在子文件夹里多选后没法直接在当前文件夹里新建，只能退出编辑模式新建再重选。
- **D12-14** 低 / 已确认 `LibraryFolderView.swift:111`：空片库和空文件夹只给文字，没有「导入」按钮。
- **D12-15** 低 / 已确认 `Moov/Player/Core/ResumePolicy.swift:6`：「已看不足 5 秒从头播放」不在 PRD 里，同时决定「继续观看」是否出现。
- **D12-16** 低 / 已确认 `Moov/Player/Audio/AudioTrackPanel.swift:54`：加载期间显示「无音轨」，字幕面板有加载禁用态，两者不一致。

### 2.13 项目开发规范与 Skill 符合度

- **D13-1** 中 / 已确认 / `PlaybackStore.swift:19` 及周边：Persistence 依赖 Library 的 `VideoFile` 和 Player/Core 的 `ResumePolicy`（`PlaybackStore.swift:19`、`:52`、`:53`），Library 的 `IncomingFile` 又调 `PlaybackStore.relativePath`，`PlaybackPolicy` 依赖 `PlayerModel.Phase`。只有字幕改名规则由调用方以闭包传入（`moved`，`:80`），其余依赖都在。任何一个目录都不能单独测试或复用。
- **D13-2** 中 / 已确认 / `PlayerModel.swift:590`：核心状态机没有测试。纯规则已有 `PlaybackPolicyTests`，但结束后 seek（`seekableAtEnd`、`holdsTimeline`、补读 `duration`、`commitSeek` 重载）和 `fail()` 的 `fileMissing` / `unplayable` 分类没有。D12-2、D12-3、D7-2 都出在这里。
- **D13-3** 低 / 已确认 / `docs/PRD.md:156` 与 `:191`：5.1 写「出错（带重试和关闭）」，5.4 写文件不在时只给「关闭」，互相矛盾。

其余：**D13-4** 低 `SubtitleModel.swift:96` `select` 的选择持久化与 `:120` `importSubtitle` 导入、`Moov/Library/Preview/MediaPreviewLoader.swift` 的生成流程没有测试；**D13-5** 低 `MoovTests/LibraryFilesTests.swift:373` 分块拷贝（进度、中途取消、错误映射）没有测试；**D13-6** 低 `ImportRunner.swift:33` 取消桥接没有测试；**D13-7** 低 `project.yml:10` 没开 `SWIFT_EMIT_LOC_STRINGS`，String Catalog 不会从代码自动同步；**D13-8** 低 `LibraryFiles.swift:134` `conflicts(moving:to:)` 只有测试调用；**D13-9** 低 `LibraryFolderView.swift:525` 三个 `@concurrent` 包装与 `OffMain.run` 重复；**D13-10** 低 `Moov/Player/Core/TrackLabel.swift:6`、`MediaInfoFormatter.audioTrackSummary` 不接受 `locale` 也没有测试；**D13-11** 低 仓库根目录没有 `README.md` 和 `LICENSE`，与 PRD 的「开源仓库分发」对不上（依赖 AetherEngine 是 LGPL v3）；**D13-12** 低 `Moov/Player/Subtitles/Model/SubtitleTextCleaner.swift:4`（调用在 `SubtitleModel.swift:216` 的 `cleaned`）与引擎内核重复，`prepareLoad` 的注释（`:56`）把 `skipsContainerAttachments` 的作用写错了，引擎文档写明它只是不读 MKV 附件；**D13-13** 低 `PlayerGestureOverlay.swift:167` 长按触感用 `UIImpactFeedbackGenerator`，与锁定按钮的 `sensoryFeedback` 不一致；**D13-14** 低 `SubtitleOverlay.swift:31` 字幕关闭时仍 10 Hz 重建；**D13-15** 低 `MoovTests/PlaybackStoreTests.swift:209` 文档根目录自身经过 symlink（`/var` 与 `/private/var`）的 key 归一化没有测试；**D13-16** 低 `MoovTests/SubtitleTranscoderTests.swift:119` 缺失文件的断言只比文件名，结果对错都能过，转码副本还留在共享的 `tmp/Subtitles`。以上可信度均为已确认。

## 3 优先改进建议

按「先修会出错的行为，再做划算的可维护性改进」排序。

### 建议 1 拷贝回调遇到写入错误就放弃（D5-1）

```swift
// FileCopy.copy 的回调
// 改前
return Task.isCancelled ? COPYFILE_QUIT : COPYFILE_CONTINUE
// 改后：写入出错放弃，errno 原样留给下面的 ENOSPC / ENOENT 映射
if stage == COPYFILE_ERR { return COPYFILE_QUIT }
return Task.isCancelled ? COPYFILE_QUIT : COPYFILE_CONTINUE
```

收益：写满或掉线时抛出可读错误，不再无限转圈。范围：`FileCopy.swift` 一行，加 D13-5 的分块拷贝测试。UNKNOWN：写满的外置存储上的实际行为，以及 `COPYFILE_QUIT` 之后 errno 是否保持原来的错误（copyfile(3) 只写明 `COPYFILE_PROGRESS` 阶段会置 `ECANCELED`），需真机验证。

### 建议 2 导入任务不随页面消失（D12-1、D12-7、D11-2）

```swift
// LibraryFolderView.swift:125
// 改前
.navigationBarBackButtonHidden(isEditing)
// 改后：忙碌时同时关掉返回按钮和边缘右滑
.navigationBarBackButtonHidden(isEditing || busy != nil)
```

这一行挡不住「用 Moov 打开」替换路径，也救不了被祖先 `.disabled` 停用的取消按钮（子视图无法覆盖祖先的停用）。完整解法：把导入的 `Task`、进度和 `openings` 上移到 `LibraryView`，共用一张卡片，放在 `NavigationStack` 之外，只停用栈里的内容。

```swift
// LibraryView（示意，LibraryActivity 是新增类型）
@State private var activity: LibraryActivity?   // 导入或打开：持有 Task、进度、cancel
.overlay { if let activity { ProgressCard(title: activity.title, progress: activity.progress, onCancel: activity.cancel) } }
```

收益：取消始终可达，提示不丢，两张卡片不再叠。范围：先做一行，再做上移（`LibraryView`、`LibraryFolderView`、`ProgressCard`）；「取消」点击区域撑到 44 pt（D11-2）。

### 建议 3 结束后重载保留手选音轨，轻触不重载（D12-2、D12-3）

```swift
// PlayerModel.load(from:holdingTimeline:)
// 改前
engine.stop()
try await engine.load(url: file.url, startPosition: ..., options: options)
// 改后：stop() 会清掉当前音轨，先取值；首次加载为 nil，交给语言偏好
let keptAudio = activeAudioTrackID.map { Int32($0) }
engine.stop()
try await engine.load(url: file.url, startPosition: ..., options: options, audioSourceStreamIndex: keptAudio)

// PlaybackPolicy.reloadsAfterEnd：引擎把结尾前 0.5 s 当片尾（endOfMediaEpsilonSeconds），容差留 1 s
target < duration - endTolerance        // endTolerance 是新增常量，取 1
// PlayerModel.scrubEnded：没动过就不算一次跳转
if commit {
    if currentTime != scrubOrigin || didSeekWhileScrubbing { commitSeek(to: currentTime) }
} else { /* 取消分支不变 */ }
```

收益：换过音轨的用户结束后拖回、重播、重试不再丢音轨；结束后点进度条不再从头重播。引擎文档里 `activeAudioTrackIndex` 与 `audioSourceStreamIndex` 是同一编号。范围：`PlayerModel.swift` 三处、`PlaybackPolicy.swift` 一处，补 `PlaybackPolicyTests`。

### 建议 4 画中画期间不接受缩放（D9-1）

```swift
// PlayerModel.setPictureMode(_:)
// 改前
func setPictureMode(_ mode: PictureMode) {
    defaultFillPending = false
// 改后：与 pinchChanged、restoreDefaultPictureMode 同一个守卫
func setPictureMode(_ mode: PictureMode) {
    guard !pictureInPicture.isActive else { return }
    defaultFillPending = false
```

底栏按钮同时加 `.disabled(model.pictureInPicture.isActive)`，给出可见反馈。收益：不变量四个入口一致。范围：`PlayerModel.swift`、`PlayerBottomBar.swift` 各一处。

### 建议 5 真机反馈三项（D12-4、D12-5、D12-6）

音量键：观察 `AVAudioSession.outputVolume`，按键引起的变化也显示 Moov 自己的浮层。

```swift
// SystemVolume（keyObservation、handler、onOutputVolumeChange 均为新增）
keyObservation = AVAudioSession.sharedInstance().observe(\.outputVolume, options: [.new]) { _, change in
    guard let value = change.newValue else { return }
    Task { @MainActor in handler(Double(value)) }
}
// Coordinator：竖滑自己会更新浮层，只处理按键引起的变化（isVolumePanning 为新增标志）
volume.onOutputVolumeChange { [weak self] level in
    guard let self, !self.isVolumePanning else { return }
    model.showVolumeHUD(level); model.levelGestureEnded()
}
```

回前台方向：系统的竖排方向锁定开着时转动设备不会转屏，只能由 App 请求。回到前台时按视频方向再请求一次；`PlayerOrientation.request` 内部会和当前允许的方向取交集，锁定播放页时自动失效，不用再判断 `isLocked`：

```swift
// PlayerView.swift:65
.onChange(of: scenePhase) { _, newPhase in
    model.scenePhaseChanged(newPhase)
    if newPhase == .active, let aspect = model.videoAspect { PlayerOrientation.request(forAspect: aspect) }
}
```

自动画中画设置项：

```swift
// PlayerSettings：新增 Key.autoPictureInPicture = "player.autoPictureInPicture" 和 autoPictureInPicture()，默认值由所有者定，registerDefaults 里补上
// PictureInPictureController.rebuild()，pip.delegate = self 之后
pip.canStartPictureInPictureAutomaticallyFromInline = PlayerSettings.autoPictureInPicture()
// SettingsView：Background Audio 旁加 Toggle，补 zh-Hans 文案
```

收益：按键有反馈；回到 App 后按视频方向转回横屏；回桌面是否出画中画由用户决定。范围：音量键约 10 行；方向一处（`PlayerView.swift`）；设置项涉及 `Moov/Player/Core/PlayerSettings.swift`、`PictureInPictureController`、`Moov/Settings/SettingsView.swift`、`Localizable.xcstrings`。UNKNOWN：该属性是否就是自动弹出的触发源，软解路线的控制器由引擎创建，属性是否可设，要真机验证；回前台时 `scenePhase` 变成 `.active` 的那一刻场景能否接受方向请求，`PlayerOrientation` 已有最多 5 次重试，也在真机验证。

### 建议 6 VoiceOver 下锁定后解锁入口不消失（D11-1）

```swift
// PlayerModel.handleSingleTap：和 autoHides 一样，VoiceOver 下不自动隐藏
if isLocked {
    unlockHintVisible = true
    unlockHintTask?.cancel()
    guard !UIAccessibility.isVoiceOverRunning else { return }
    unlockHintTask = after(Self.unlockHintDuration) { [weak self] in self?.unlockHintVisible = false }
}
// PlayerView.swift:33：锁定时给手势层一个 Unlock 动作，hint 随状态切换
.accessibilityHint(model.isLocked ? Text("Locked. Double-tap to show the Unlock button.") : Text("Shows or hides the playback controls."))
.accessibilityActions { if model.isLocked { Button("Unlock", action: model.unlock) } }
```

收益：读屏用户锁定后能解锁，并听到自己处于锁定状态。范围：`PlayerModel.swift`、`PlayerView.swift`，补 zh-Hans 文案。

### 建议 7 给 LibraryFolderView 的加载与清理规则一个测试接缝（D4-1、D13-2、D13-4）

```swift
// 改前：reload、fillSearchPool、loadGeneration 都是 View 里的 @State 和私有方法
// 改后：只收加载、搜索、记录清理；文件操作不动
@MainActor @Observable final class LibraryListModel {
    private(set) var listing: FolderListing?
    private var loadGeneration = 0
    func reload() async { loadGeneration += 1; let generation = loadGeneration; ...; guard generation == loadGeneration else { return } }
}
```

收益：「过期加载被丢弃」「删除部分失败只清理已不存在的项」「搜索枚举失败」可以直接写测试，D10-2、D12-9 的修复也有落脚处。范围：新增一个 model 文件，`LibraryFolderView` 移走加载和搜索相关的状态与方法。同批补 `PlayerModel` 结束后 seek 的测试（D13-2），先覆盖建议 3 的两处。

## 4 潜在风险与权衡

下面是有代表性的不建议项。

| 改造 | 代价 | 结论 |
| --- | --- | --- |
| `PlayerModel` 改 Reducer 或 TCA 风格 | 引擎调用、计时器、播报与状态迁移交织很密，多出 Effect 层；`willSet` 时序、「`stop()` 之前先改 `phase`」这类顺序被藏进 effect | 不做，继续抽 `PlaybackPolicy` 这样的纯函数 |
| `isScrubbing`、`holdsTimeline`、`landingTarget` 合并成枚举；`seekableAtEnd` 并进 `Phase` | `isScrubbing` 被多个 View 观察，关联值每变一次它们全部失效；`phase ==` 十几处要跟着改 | 不做，给判断起个名字就拿到大部分收益 |
| `PlayerModel` 拆成 HUD、Controls、Timeline 多个 `@Observable` | `isLocked`、`phase`、`isScrubbing` 被各处共读，要跨对象同步；`@Observable` 按属性追踪，拆了没有性能收益 | 不做，缩放那 5 个字段抽成值类型也等补完 `PlayerModel` 测试再说 |
| 给文件操作加 `FileSystem` 协议、给 `PlaybackStore` 抽 protocol | 现在测试跑真实临时目录和内存 `ModelContainer`，能测出 `moveItem` 不覆盖、回滚这类真实语义，mock 会漏 | 不做 |
| 合并三套路径规范化（`canonicalPath`、`normalizedPath`、`relativePath`） | 语义有意不同：解析全部 symlink、纯字符串、只解析父目录，硬合并易出错 | 不做 |
| 全局 `AppError`，或 `throws` 改 `Result` | 现有约定已清楚，`Result` 只多 `get()` 和 `switch` 样板 | 不做 |
| `LibraryFolderView` 的 5 个呈现状态合成枚举；`busy`、`importTask`、`importProgress` 合成 `Activity` | 呈现方式各异，要写派生 `Binding`；进度每更新一次就重建关联值 | 不做，`cancelImport` 计算属性已表达「只有导入能取消」 |
| `PlayerGestureOverlay` 改 SwiftUI 手势组合 | 单击等双击失败、按触点区域分流、边缘带过滤，SwiftUI 手势表达不了；PRD 2.1 明确要 UIKit recognizer | 不做 |
| `@Query` 替代 `records` 快照；`PlaybackStore` 改 `@Observable` | 删除后 `body` 会读到已删除对象；每 5 秒保存会让栈里每个 `LibraryFolderView` 重读 | 不做 |
| 引入 `VersionedSchema` | 只有一个 model，唯一演进是加可选字段，轻量迁移够用 | 等出现轻量迁移处理不了的改动再加 |

其余不值得做的小项：`bottomControlsHeight` 挪出 `PlayerModel`（`PlayerModel.swift:69`）要把 `Binding` 穿过多层，代码更长；文件操作后「查在播、后台执行、同步记录」三处重复（`LibraryFolderView.swift:340`）等建议 7 做完再看；`Logger` subsystem 字面量重复 12 次只是风格；`SubtitleMatcherTests.swift:112` 临时目录搭建重复 12 遍只是测试代码。

尚未验证的项（UNKNOWN，括号内是解决条件）：
- `PictureInPictureController.rebuild()` 换承载对象时直接 `drop()`，不先 `stopPictureInPicture()`，窗口可能残留（真机在画中画期间切音轨，并用会触发软解升级的片源验证）。
- 引擎的 `sourceVideoWidth/Height` 是编码尺寸，没找到处理旋转元数据的代码，竖拍视频的 `videoAspect`、方向请求、默认填充未查实（用 iPhone 竖拍的原始 MOV 在真机验证）。
- 播放结束后在锁屏或控制中心按播放可能没反应，因为引擎把 `.ended` 当终态，远程命令不经过 `togglePlayPause` 的重播分支（真机验证）。
- 「用 Moov 打开」时 `moveFromInbox` 抛错，或进程在放入 `Documents/Inbox` 后被回收，Inbox 里的副本一直留着，`AppDelegate` 只清理 `Caches/Importing`（真机观察 Inbox 占用）。
- `MoveSheet.swift:95`、`SubtitlePanel.swift:113`、`AudioTrackPanel.swift:25` 的 `.foregroundStyle(.primary)` 可能盖掉禁用项的置灰，PRD 4.3 要求不可选文件夹置灰（模拟器里打开「移动到」查看渲染）。

## 5 符合 Apple 规范与项目规范的亮点

- `Moov/Player/Core/PlaybackPolicy.swift`、`ZoomPolicy.swift`、`ResumePolicy.swift`：不碰引擎的规则抽成纯函数，注释标明 PRD 章节，有边界值单测（`ResumePolicyTests` 的 4.9 与 5）。分层恰到好处，没有为抽象而抽象。
- `Moov/Library/LibraryView.swift:28`：在 `NavigationStack` 的 path `Binding` 的 setter 里过滤 `LibraryRoute.endingAtPlayer`，第二个播放页根本不会被创建，比事后 `onChange` 修正可靠，有 `LibraryRouteTests`。
- `Moov/Library/LibraryFiles.swift:218` `importFiles`：先整批拷到片库外的暂存目录，全部拷完才起名移入，失败撤回；`:456` `perform` 按相反顺序回滚。片库里不会留下截断的文件。
- `PlayerModel.swift:75`、`:429`、`:448`、`:515`：`loadGeneration` 覆盖加载、失败、前台重建三条异步路径；`leafSessionActive`（`:453`）保证字幕和画中画的 `sessionDidLoad` / `sessionWillEnd` 成对。
- `PlayerModel.swift:8`、`:140`：`init` 无副作用，订阅、读 record、开保存循环都在 `.task` 调用的 `start()` 里，对得上 SwiftUI 可能多次构造 `@State` 初值的行为。
- `PlayerModel.swift:12`、`:493`：引擎报错归一成 `Phase.failed(Failure)` 的 `fileMissing` / `unplayable`，细节只进日志；`Moov/Library/LibraryError.swift` 把片库拒绝的操作归一成一个 `LocalizedError`。
- `Moov/Library/Preview/MediaPreviewQueue.swift:3`：缩略图排队规则（请求方计数、暂停和过热两个开关、被打断放回队首）写成值类型，`MediaPreviewTests` 覆盖顺序、撤销、重新入队和节流。
- `Moov/Persistence/PlaybackSnapshot.swift:3` 配合 `LibraryFolderView.swift:20`：`@State` 里存值快照，不存 SwiftData 对象，删除后 `body` 不会读到已删除对象；`PlaybackStore.swift:80` `moved` 把字幕改名规则用闭包传入，存储层不知道字幕怎么命名。
- 无障碍：`Moov/Library/WatchProgressRing.swift:10` 用 `@ScaledMetric` 并封顶 30 pt；`VideoRow.swift:19` 在辅助功能字号下用 `AnyLayout` 切到 `VStack`；`PlayerScrubber.swift:55` 用 `accessibilityAdjustableAction` 绕开拖动状态机。
- 本地化：`Localizable.xcstrings` 152 个 key 全部有 zh-Hans 译文和译者注释，英文复数用 plural variations；格式化函数可注入语言（`App/LocalizedString.swift`），`HUDFormatTests`、`MediaInfoFormatterTests` 固定 zh-Hans 与 en 断言，结果不随模拟器语言变化。
- `Moov/Player/System/PlayerOrientation.swift:14`：方向请求用 `generation` 作废旧重试，锁定时与允许方向取交集，离开播放页先解锁再按设备方向转回；纯映射函数有 `PlayerOrientationTests`。
- 注释和配置：没有 TODO 或 FIXME，`shortcut:` 注释都写明限制和升级条件（`DirectoryEvents.swift:5`、`MediaCache.swift:8`）；`PlayerSettings.swift` 集中定义 key 和默认值并在启动时 `registerDefaults`；`project.yml` 注释解释了 Info.plist 键的取舍。
