<div align="center">

<img src="docs/images/icon.png" width="128" alt="Moov app icon">

# Moov

**A native local video player for iPhone and iPad.**

![iOS 27.2+](https://img.shields.io/badge/iOS-27.2%2B-black?logo=apple)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF)
[![License: MIT](https://img.shields.io/badge/License-MIT-green)](LICENSE)

English | [简体中文](README.zh-CN.md)

<img src="docs/images/library-en.png" width="260" alt="Library">&nbsp;&nbsp;<img src="docs/images/library-dark-en.png" width="260" alt="Library in dark mode">

<img src="docs/images/player-en.png" width="780" alt="Player controls on iPhone">

</div>

## Features

### Supported formats

| Type | Formats |
| --- | --- |
| Files | MKV, MP4, M4V, MOV, AVI, TS, M2TS, WebM, FLV, WMV |
| Video codecs | H.264, HEVC, AV1, VP9 |
| Subtitles | `.srt` `.ass` `.ssa` `.vtt` `.sup` |

Hardware decoding is used when available, with software decoding for other codecs.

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

- Xcode 27.2
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)
- An Apple Development certificate. A free Apple ID works.
- A device running iOS 27.2 or iPadOS 27.2 or later

Set these in your shell profile:

```sh
export APP_TEAM_ID=<team id>
export APP_DEVICE_ID=<device udid>
export APP_BUNDLE_PREFIX=<prefix>
```

- `APP_TEAM_ID`: the OU field printed by `security find-certificate -c "Apple Development" -p | openssl x509 -noout -subject`.
- `APP_DEVICE_ID`: device UDID, listed by `xcrun devicectl list devices`.
- `APP_BUNDLE_PREFIX`: first part of the bundle ID, `app` by default. An iOS bundle ID can belong to only one Apple account, so use your own, such as `com.example`.

```sh
git clone https://github.com/smile-alive/Moov.git
cd Moov
make device    # build and install on the iPhone or iPad
```

- Before the first launch, trust the developer certificate in Settings > General > VPN & Device Management.
- Apps signed with a free Apple ID expire after 7 days. Run `make device` again to renew.

The simulator needs no Team ID: `make run IOS_SIM="<simulator name>"`.

## Development

`Moov.xcodeproj` is generated from `project.yml` and is not checked in.

```sh
make hooks       # run make lint before every commit
make generate    # generate the project with the pinned dependency versions
make check       # lint, tests and build
make screenshots # retake the README screenshots with Samples
make help        # list all commands
```

Xcode does not read the variables above. Signed builds go through `make`.

| Path | Contents |
| --- | --- |
| `Shared` | File operations, playback records, subtitle and playback rules, localization and icon. No UIKit |
| `iOS` | iPhone and iPad app: library, player and settings |
| `iOSTests` | Unit tests (Swift Testing) |
| `iOSScreenshots` | README screenshot script (XCUITest) |
| `Samples` | Generated sample videos and subtitles for screenshots and playback tests |
| `docs/prd.md` | Product requirements (Chinese) |
| `docs/dev-plan.md` | Implementation notes (Chinese) |

## License

Playback uses [AetherEngine](https://github.com/superuser404notfound/AetherEngine), which is built on [FFmpeg](https://ffmpeg.org).

Moov's code is under the [MIT License](LICENSE). Third-party components use their own licenses:

| Component | License | Linking |
| --- | --- | --- |
| [AetherEngine](https://github.com/superuser404notfound/AetherEngine/tree/7.87.0) 7.87.0 | LGPL-3.0 with App Store / DRM exception | Static |
| [FFmpeg](https://github.com/superuser404notfound/FFmpegBuild/tree/4.4.0), built by FFmpegBuild 4.4.0 | LGPL-2.1-or-later | Dynamic framework, embedded in the app's `Frameworks/` |
| libdovi | MIT | Static library, via [LibDovi](https://github.com/superuser404notfound/LibDovi) |
| Anime4K | MIT | Shaders compiled into AetherEngine |

- AetherEngine: the source is linked in the table. Its license exception allows App Store distribution but does not cover its dependencies.
- FFmpeg: must stay dynamically linked so users can replace it with their own build. License texts are in FFmpegBuild's [LICENSES](https://github.com/superuser404notfound/FFmpegBuild/tree/4.4.0/LICENSES) folder.
- libdovi: Copyright (c) quietvoid and contributors, from [dovi_tool](https://github.com/quietvoid/dovi_tool).
- [Anime4K](https://github.com/bloc97/Anime4K): Copyright (c) 2019-2021 bloc97.

Screenshots use generated sample videos.
