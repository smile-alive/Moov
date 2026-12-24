<div align="center">

<img src="docs/images/icon.png" width="128" alt="Moov app icon">

# Moov

**A native local video player for iPhone and iPad.**

![iOS 26+](https://img.shields.io/badge/iOS-26%2B-black?logo=apple)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF)
[![License: MIT](https://img.shields.io/badge/License-MIT-green)](LICENSE)

English | [简体中文](README.zh-CN.md)

<img src="docs/images/library-en.png" width="260" alt="Library">&nbsp;&nbsp;<img src="docs/images/library-dark-en.png" width="260" alt="Library in dark mode">

<img src="docs/images/player-en.png" width="780" alt="Player controls on iPhone">

</div>

## Supported formats

| Type | Formats |
| --- | --- |
| Files | MKV, MP4, MOV, AVI, TS, WebM |
| Video codecs | H.264, HEVC, AV1, VP9 |
| Subtitles | `.srt` `.ass` `.ssa` `.vtt` `.sup` |

Hardware decoding is used when available, with software decoding for other codecs.

## Features

### Playback

- Swipe for position, brightness and volume, double-tap to skip, long-press for 2x speed, pinch to zoom
- Playback speed from 0.5x to 2x, resume, and audio track selection
- Picture in Picture, background playback, and Lock Screen and Control Center controls
- Screenshots at the video's original resolution
- Control lock and screen rotation
- Keyboard shortcuts

### Subtitles

- Load subtitles with the same name from the same folder, or choose a file
- Use the system caption style, or set the size and outline
- Adjust subtitle timing

### Library

- Browse by folder, with search, sorting and Continue Watching
- Create folders, and rename, move and delete files, one at a time or in bulk
- Import from the Files app, Finder, the share sheet and AirDrop
- View media info such as codecs, resolution and audio tracks

### System

- iPhone, iPad and iPhone Duo layouts
- Dark Mode, Dynamic Type and VoiceOver
- English and Simplified Chinese
- Videos are stored on the device, with no account required

## Install

Moov is not on the App Store and must be built from source.

Requirements:

- Xcode 27
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)
- A device running iOS 26 or iPadOS 26 or later

```sh
git clone https://github.com/smile-alive/Moov.git
cd Moov
make generate
make device TEAM=<team id> DEVICE=<udid>
```

- `TEAM`: Apple Developer team ID. A free Apple ID works.
- `DEVICE`: device UDID, listed by `xcrun devicectl list devices`.
- Before the first launch, trust the developer certificate in Settings > General > VPN & Device Management.
- Apps signed with a free Apple ID expire after 7 days. Run `make device` again to renew.

## Development

`Moov.xcodeproj` is generated from `project.yml` and is not checked in.

```sh
make generate    # generate the project with the pinned dependency versions
make test        # run unit tests on the simulator; set SIMULATOR=<name> to choose one
make lint        # check formatting and lint rules
make screenshots # retake the README screenshots with Samples
make help        # list all commands
```

| Path | Contents |
| --- | --- |
| `Moov/App` | Entry point, app delegate |
| `Moov/Library` | Library, import, file management |
| `Moov/Media` | Rules shared by the library and the player: file types, subtitle matching, resume conditions |
| `Moov/Player` | Player screen, gestures, controls, subtitles, audio tracks |
| `Moov/Persistence` | Playback progress and other metadata (SwiftData) |
| `Moov/Settings` | Settings screen |
| `Moov/Shared` | Navigation route and helpers used by several features |
| `MoovTests` | Unit tests (Swift Testing) |
| `MoovScreenshots` | README screenshot script (XCUITest) |
| `Samples` | Generated sample videos and subtitles for screenshots and playback tests |
| `docs/PRD.md` | Product rules (Chinese) |

## Acknowledgements

Playback uses [AetherEngine](https://github.com/superuser404notfound/AetherEngine), which is built on [FFmpeg](https://ffmpeg.org).

## License

Moov's code is under the [MIT License](LICENSE). Third-party components use their own licenses:

| Component | License | Linking |
| --- | --- | --- |
| [AetherEngine](https://github.com/superuser404notfound/AetherEngine/tree/7.86.0) 7.86.0 | LGPL-3.0 with App Store / DRM exception | Static |
| [FFmpeg](https://github.com/superuser404notfound/FFmpegBuild/tree/4.2.2), built by FFmpegBuild 4.2.2 | LGPL-2.1-or-later | Dynamic framework, embedded in the app's `Frameworks/` |
| libdovi | MIT | Static library, via [LibDovi](https://github.com/superuser404notfound/LibDovi) |
| Anime4K | MIT | Shaders compiled into AetherEngine |

- AetherEngine: the source is linked in the table. Its license exception allows App Store distribution but does not cover its dependencies.
- FFmpeg: must stay dynamically linked so users can replace it with their own build. License texts are in FFmpegBuild's [LICENSES](https://github.com/superuser404notfound/FFmpegBuild/tree/4.2.2/LICENSES) folder.
- libdovi: Copyright (c) quietvoid and contributors, from [dovi_tool](https://github.com/quietvoid/dovi_tool).
- [Anime4K](https://github.com/bloc97/Anime4K): Copyright (c) 2019-2021 bloc97.

Screenshots use generated sample videos.
