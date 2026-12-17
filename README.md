<div align="center">

# Moov

**A native local video player for iPhone.**

Drop in almost any video file and press play without transcoding, accounts, or ads.

![iOS 26+](https://img.shields.io/badge/iOS-26%2B-black?logo=apple)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF)
[![License: MIT](https://img.shields.io/badge/License-MIT-green)](LICENSE)

English | [简体中文](README.zh-CN.md)

<img src="docs/images/library-en.png" width="260" alt="Library">&nbsp;&nbsp;<img src="docs/images/library-dark-en.png" width="260" alt="Library in dark mode">

<img src="docs/images/player-en.png" width="840" alt="Player gestures: tap to show controls, swipe sideways to scrub with preview, double-tap right to skip, swipe on the left for brightness">

</div>

## Why Moov

- **Plays what you have.** MKV, MP4, MOV, AVI, TS and WebM files with H.264, HEVC, AV1 or VP9 video play directly. When the hardware decoder can't handle a codec, Moov falls back to software decoding on its own.
- **Native iOS UI.** Uses SwiftUI and Apple's system components, with Liquid Glass controls, Dark Mode, Dynamic Type, and VoiceOver.
- **Local only.** No sign-in, no online services, and no online movie info lookup. Your files stay on your device.

## Features

### Playback

- Gestures: tap to show controls, double-tap to skip or pause, swipe horizontally to scrub, swipe vertically for brightness and volume, long-press for 2x speed, pinch to zoom from 0.5x to 5x with snapping to fit and fill.
- Save the current frame to Photos at full resolution.
- Playback speed from 0.5x to 2x.
- Switch audio tracks and view media info while playing.
- A rotate button switches between portrait and landscape, even with Portrait Orientation Lock on.
- Lock mode to avoid accidental touches.
- Resumes where you left off without asking.
- Picture in Picture, background audio, and controls on the Lock Screen and in Control Center.

### Subtitles

- Subtitles with the same name in the same folder load automatically; you can also pick any subtitle file while playing.
- Supports `.srt` `.ass` `.ssa` `.vtt` `.sup`.
- Follows the system caption style in Settings > Accessibility, or uses your own size and outline.

### Library

- Folder-based browsing with thumbnails, watch progress, sorting and search.
- "Continue Watching" at the top of the library.
- Create, rename, move and delete files and folders, one at a time or in bulk.
- View media info for any video.
- Import from the Files app, Finder over USB, the share sheet and AirDrop.

The interface supports English and Simplified Chinese and follows the system language.

## Install

Moov is not on the App Store. Build it with Xcode and install it on your own iPhone.

Requires Xcode 27, [XcodeGen](https://github.com/yonaskolb/XcodeGen), and an iPhone running iOS 26 or later.

```sh
git clone https://github.com/smile-alive/Moov.git
cd Moov
make generate
make device TEAM=<team id> DEVICE=<udid>
```

- `TEAM` is your Apple Developer team ID; a free Apple ID works. `DEVICE` is the UDID shown by `xcrun devicectl list devices`.
- Apps signed with a free Apple ID expire after 7 days; run `make device` again to reinstall.
- On first launch, trust your developer certificate in Settings > General > VPN & Device Management.

## Development

`Moov.xcodeproj` is generated from `project.yml` and is not checked in.

```sh
make generate    # generate the project with the pinned dependency versions
make test        # run unit tests on the simulator; SIMULATOR=<name> to change it
make lint        # check formatting and lint rules
make help        # list all commands
```

| Path | Contents |
| --- | --- |
| `Moov/App` | Entry point, localization helpers |
| `Moov/Library` | Library, import, file management |
| `Moov/Media` | Rules shared by the library and the player: file types, subtitle matching, resume threshold |
| `Moov/Player` | Player screen, gestures, controls, subtitles, audio tracks |
| `Moov/Persistence` | Playback progress and other metadata (SwiftData) |
| `Moov/Settings` | Settings screen |
| `MoovTests` | Unit tests (Swift Testing) |
| `docs/PRD.md` | Product rules (Chinese) |

## Acknowledgements

Moov plays video through [AetherEngine](https://github.com/superuser404notfound/AetherEngine), which is built on [FFmpeg](https://ffmpeg.org).

## License

Moov's own code is under the [MIT License](LICENSE). It links the following third-party components, each under its own license.

| Component | License | Linking |
| --- | --- | --- |
| [AetherEngine](https://github.com/superuser404notfound/AetherEngine/tree/7.80.0) 7.80.0 | LGPL-3.0 with App Store / DRM exception | Static |
| [FFmpeg](https://github.com/superuser404notfound/FFmpegBuild/tree/4.1.0), built by FFmpegBuild 4.1.0 | LGPL-2.1-or-later | Dynamic framework, embedded in the app's `Frameworks/` |
| libdovi | MIT | Static library, via [LibDovi](https://github.com/superuser404notfound/LibDovi) |
| Anime4K | MIT | Shaders compiled into AetherEngine |

- The AetherEngine source is the 7.80.0 tag linked above. Its license exception allows App Store distribution and does not extend to its own dependencies.
- FFmpeg must stay dynamically linked so users can replace it with their own build. License texts for each component are in FFmpegBuild's [LICENSES](https://github.com/superuser404notfound/FFmpegBuild/tree/4.1.0/LICENSES) folder.
- libdovi: Copyright (c) quietvoid and contributors, from [dovi_tool](https://github.com/quietvoid/dovi_tool).
- [Anime4K](https://github.com/bloc97/Anime4K): Copyright (c) 2019-2021 bloc97.

Screenshots use generated sample videos.
