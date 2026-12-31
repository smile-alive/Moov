import AetherEngine
import Foundation
import Testing

@testable import Moov

struct MediaInfoFormatterTests {
    private let english = Locale(identifier: "en")
    private let chinese = Locale(identifier: "zh-Hans")

    @Test func buildsFullVideoRows() {
        func rows(_ locale: Locale) -> [MediaInfoRow] {
            MediaInfoFormatter.videoRows(
                containerFormat: "matroska,webm", fileExtension: "mkv", codecName: "hevc",
                width: 3840, height: 2160, videoFormat: .hdr10, frameRate: 23.976, bitrate: 12_440_000, locale: locale
            )
        }
        #expect(
            rows(english).map(\.label) == [
                "Container", "Resolution", "Video Codec", "HDR", "Frame Rate", "Video Bitrate",
            ])
        #expect(rows(english).map(\.value) == ["MKV", "3840 × 2160 (4K)", "HEVC", "HDR10", "23.976 fps", "12.4 Mbps"])
        #expect(rows(chinese).map(\.label) == ["容器", "分辨率", "视频编码", "HDR", "帧率", "视频码率"])
        #expect(rows(chinese).map(\.value) == ["MKV", "3840 × 2160（4K）", "HEVC", "HDR10", "23.976 fps", "12.4 Mbps"])
    }

    @Test func omitsRowsTheSourceDoesNotReport() {
        let rows = MediaInfoFormatter.videoRows(
            containerFormat: nil, fileExtension: "avi", codecName: nil,
            width: 0, height: 0, videoFormat: .sdr, frameRate: nil, bitrate: 0, locale: english
        )
        #expect(rows == [MediaInfoRow(label: "Container", value: "AVI")])
    }

    @Test func buildsAudioRows() {
        let full = MediaInfoFormatter.audioRows(
            codecName: "eac3", channels: 6, sampleRate: 48_000, bitrate: 640_000, locale: chinese)
        #expect(full.map(\.label) == ["音频编码", "声道", "采样率", "音频码率"])
        #expect(full.map(\.value) == ["EAC3", "5.1", "48 kHz", "640 kbps"])
        let sparse = MediaInfoFormatter.audioRows(
            codecName: "flac", channels: 2, sampleRate: 44_100, bitrate: 0, locale: english)
        #expect(sparse.map(\.label) == ["Audio Codec", "Channels", "Sample Rate"])
        #expect(sparse.map(\.value) == ["FLAC", "Stereo", "44.1 kHz"])
    }

    @Test func namesChannelLayouts() {
        #expect(MediaInfoFormatter.channelLabel(1, locale: english) == "Mono")
        #expect(MediaInfoFormatter.channelLabel(1, locale: chinese) == "单声道")
        #expect(MediaInfoFormatter.channelLabel(2, locale: chinese) == "立体声")
        #expect(MediaInfoFormatter.channelLabel(4, locale: english) == "4 channels")
        #expect(MediaInfoFormatter.channelLabel(4, locale: chinese) == "4 声道")
        #expect(MediaInfoFormatter.channelLabel(0, locale: english) == nil)
    }

    @Test func mapsContainerFamilies() {
        #expect(MediaInfoFormatter.containerLabel("matroska,webm", fileExtension: "webm") == "WebM")
        #expect(MediaInfoFormatter.containerLabel("mov,mp4,m4a,3gp,3g2,mj2", fileExtension: "mov") == "MOV")
        #expect(MediaInfoFormatter.containerLabel("mpegts", fileExtension: "m2ts") == "M2TS")
        #expect(MediaInfoFormatter.containerLabel("mpegts", fileExtension: "ts") == "TS")
        #expect(MediaInfoFormatter.containerLabel(nil, fileExtension: "mkv") == "MKV")
        #expect(MediaInfoFormatter.containerLabel("ogg", fileExtension: "") == "OGG")
    }

    @Test func labelsResolutionByEitherAxis() {
        #expect(MediaInfoFormatter.resolutionLabel(width: 3840, height: 1608) == "4K")
        #expect(MediaInfoFormatter.resolutionLabel(width: 2560, height: 1440) == "1440p")
        #expect(MediaInfoFormatter.resolutionLabel(width: 1920, height: 800) == "1080p")
        #expect(MediaInfoFormatter.resolutionLabel(width: 1280, height: 720) == "720p")
        #expect(MediaInfoFormatter.resolutionLabel(width: 720, height: 480) == "480p")
        #expect(MediaInfoFormatter.resolutionLabel(width: 0, height: 0) == nil)
    }

    @Test func labelsPortraitSourcesLikeLandscape() {
        #expect(MediaInfoFormatter.resolutionLabel(width: 1080, height: 1920) == "1080p")
        #expect(MediaInfoFormatter.resolutionLabel(width: 720, height: 1280) == "720p")
        #expect(MediaInfoFormatter.resolutionLabel(width: 480, height: 854) == "480p")
    }

    @Test func namesTrackLanguages() {
        #expect(TrackLabel.languageName("en", locale: english) == "English")
        #expect(TrackLabel.languageName("en", locale: chinese) == "英语")
        #expect(TrackLabel.languageName("und", locale: english) == nil)
        #expect(TrackLabel.languageName("", locale: english) == nil)
        #expect(TrackLabel.languageName(nil, locale: english) == nil)
    }

    @Test func describesSubtitleAndAudioTracks() {
        #expect(
            TrackLabel.subtitleDetail(isExternal: false, language: "en", codec: "subrip", locale: chinese)
                == "内嵌 · 英语 · SRT")
        #expect(
            TrackLabel.subtitleDetail(isExternal: true, language: "und", codec: "ass", locale: english)
                == "External · ASS")
        let track = TrackInfo(id: 1, name: "English", codec: "aac", language: "en", channels: 2, isDefault: true)
        #expect(MediaInfoFormatter.audioTrackSummary(track, locale: chinese) == "AAC · 立体声 · 英语")
        #expect(MediaInfoFormatter.audioTrackSummary(track, locale: english) == "AAC · Stereo · English")
    }

    @Test func namesUntitledTracks() {
        func track(_ id: Int, _ name: String, language: String? = nil, isExternal: Bool = false) -> TrackInfo {
            TrackInfo(id: id, name: name, codec: "aac", language: language, isDefault: false, isExternal: isExternal)
        }
        let tracks = [
            track(9, "movie.srt", isExternal: true),
            track(1, "UND (aac)", language: "und"),
            track(2, "Track 2 (aac)"),
            track(3, "Track 3 (aac)", language: ""),
            track(4, "Commentary"),
            track(5, "Closed Captions"),
            track(6, "ENG (aac)", language: "eng"),
            track(7, "Director", language: "eng"),
            track(8, "CHI (aac)", language: "chi"),
            track(10, "ZHO (aac)", language: "zho"),
        ]
        #expect(
            tracks.map { TrackLabel.audioTitle($0, in: tracks, locale: english) } == [
                "movie.srt", "Audio Track 1", "Audio Track 2", "Audio Track 3", "Commentary", "Closed Captions",
                "English", "Director", "Chinese 1", "Chinese 2",
            ])
        #expect(TrackLabel.subtitleTitle(tracks[6], in: tracks, locale: chinese) == "英语")
        #expect(TrackLabel.audioTitle(tracks[9], in: tracks, locale: chinese) == "中文 2")
        #expect(TrackLabel.audioTitle(tracks[2], in: tracks, locale: chinese) == "音轨 2")
        #expect(TrackLabel.subtitleTitle(tracks[1], in: tracks, locale: english) == "Subtitle Track 1")
        #expect(TrackLabel.subtitleTitle(tracks[1], in: tracks, locale: chinese) == "字幕 1")
    }

    @Test func labelsCodecsAndHDR() {
        #expect(MediaInfoFormatter.codecLabel("av1") == "AV1")
        #expect(MediaInfoFormatter.codecLabel("mpeg2video") == "MPEG-2")
        #expect(MediaInfoFormatter.codecLabel("prores") == "PRORES")
        #expect(MediaInfoFormatter.hdrLabel(.dolbyVision) == "Dolby Vision")
        #expect(MediaInfoFormatter.hdrLabel(.hdr10Plus) == "HDR10+")
        #expect(MediaInfoFormatter.hdrLabel(.hlg) == "HLG")
    }
}
