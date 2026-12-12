# Moov App 图标图层

每个 SVG 都是 1024×1024、透明底、不带圆角蒙版、颜色 100% 不透明。圆角、背景、透明度和 Liquid Glass 效果都在 Icon Composer 里设置。

App 使用的是 simple，成品在 `Moov/AppIcon.icon`。其中 `icon.json` 按下表填写，`Assets/play.svg` 是 `simple/play.svg` 的副本。

`simple/play.svg` 的三角形和 `icon.json` 的配色是唯一来源，App 里还有下面几处从它们派生，改图标时一起改。`MoovTests/AppIconAssetTests.swift` 核对两边一致，漏改会测试失败。

| 派生位置 | 来源 |
| --- | --- |
| `Moov/AppIcon.icon/Assets/play.svg` | `simple/play.svg` 原样复制 |
| `Moov/Assets.xcassets/LaunchGlyph.imageset/play.svg` | `simple/play.svg` 的路径，宽高改为 240 |
| `Moov/Assets.xcassets/LaunchGlyph.imageset/play-dark.svg` | 同上，填色用 `icon.json` 的深色前景色 |
| `Moov/App/PlayGlyphShape.swift` | `simple/play.svg` 的三个顶点和圆角半径 |
| `Moov/Assets.xcassets/IconGradientTop` / `IconGradientBottom` | `icon.json` 浅色渐变的两端 |
| `Moov/Assets.xcassets/LaunchBackground` | `icon.json` 浅色和深色渐变各自两端的中间色 |

## simple（简化 · 单层）

| 图层 | 文件 | Icon Composer 设置 |
| --- | --- | --- |
| 背景 | 不导入 | 默认：从 `#7DB8FF` 到 `#4A86E8` 的上下渐变；深色：从 `#0E1A33` 到 `#05070D` |
| 前景 | `simple/play.svg` | Liquid Glass 开；不透明度约 90%；深色外观填色 `#6AA8FF` |

## oo（双圆）

| 图层 | 文件 | Icon Composer 设置 |
| --- | --- | --- |
| 背景 | 不导入 | 默认：从 `#FFFFFF` 到 `#E3EEFF` 的渐变；深色：从 `#0E1A33` 到 `#05070D` |
| 前景组 · 蓝圆 | `oo/1-circle-blue.svg` | 与珊瑚圆编为一组，组不透明度 85% 到 90%；深色外观 `#4A9DFF` |
| 前景组 · 珊瑚圆 | `oo/2-circle-coral.svg` | 同组；深色外观 `#FF8A6B` |
| 前景 · 三角 | `oo/3-play.svg` | 单独一层置顶，高光开 |

单色（tinted）和透明（clear）外观由系统根据图层自动生成。
