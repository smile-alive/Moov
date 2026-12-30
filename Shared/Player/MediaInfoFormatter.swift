import AetherEngine
import Foundation

nonisolated enum MediaInfoFormatter {
    static func videoRows(
        containerFormat: String?,
        fileExtension: String,
        codecName: String?,
        width: Int,
        height: Int,
        videoFormat: VideoFormat,
        frameRate: Double?,
        bitrate: Int64,
        locale: Locale = .current
    ) -> [MediaInfoRow] {
        // 直接插入整数会给分辨率加上千位分隔符。
        let resolution = resolutionLabel(width: width, height: height).map {
            String(localized: "\(String(width)) × \(String(height)) (\($0))", in: locale)
        }
        return rows([
            (String(localized: "Container", in: locale), containerLabel(containerFormat, fileExtension: fileExtension)),
            (String(localized: "Resolution", in: locale), resolution),
            (String(localized: "Video Codec", in: locale), codecName.map(codecLabel)),
            ("HDR", hdrLabel(videoFormat)),
            (
                String(localized: "Frame Rate", in: locale),
                frameRate.flatMap { $0 > 0 ? "\(decimal($0, maxFraction: 3)) fps" : nil }
            ),
            (String(localized: "Video Bitrate", in: locale), bitrateLabel(bitrate)),
        ])
    }

    static func audioRows(
        codecName: String, channels: Int, sampleRate: Int, bitrate: Int64, locale: Locale = .current
    ) -> [MediaInfoRow] {
        rows([
            (String(localized: "Audio Codec", in: locale), codecName.isEmpty ? nil : codecName.uppercased()),
            (String(localized: "Channels", in: locale), channelLabel(channels, locale: locale)),
            (
                String(localized: "Sample Rate", in: locale),
                sampleRate > 0 ? "\(decimal(Double(sampleRate) / 1000, maxFraction: 1)) kHz" : nil
            ),
            (String(localized: "Audio Bitrate", in: locale), bitrateLabel(bitrate)),
        ])
    }

    static func audioTrackSummary(_ track: TrackInfo, locale: Locale = .current) -> String {
        var parts = [track.codec.uppercased()]
        if let channels = channelLabel(track.channels, locale: locale) { parts.append(channels) }
        if let language = TrackLabel.languageName(track.language, locale: locale) { parts.append(language) }
        return parts.joined(separator: " · ")
    }

    private static func rows(_ pairs: [(String, String?)]) -> [MediaInfoRow] {
        pairs.compactMap { label, value in value.map { MediaInfoRow(label: label, value: $0) } }
    }

    private static func decimal(_ value: Double, maxFraction: Int) -> String {
        value.formatted(
            .number.precision(.fractionLength(0...maxFraction)).grouping(.never).locale(
                Locale(identifier: "en_US_POSIX"))
        )
    }

    static func bitrateLabel(_ bitsPerSecond: Int64) -> String? {
        guard bitsPerSecond > 0 else { return nil }
        let value = Double(bitsPerSecond)
        return value >= 1_000_000
            ? "\(decimal(value / 1_000_000, maxFraction: 1)) Mbps"
            : "\(decimal(value / 1000, maxFraction: 0)) kbps"
    }

    static func channelLabel(_ channels: Int, locale: Locale = .current) -> String? {
        switch channels {
        case ...0: nil
        case 1: String(localized: "Mono", in: locale)
        case 2: String(localized: "Stereo", in: locale)
        case 6: "5.1"
        case 8: "7.1"
        default: String(localized: "\(channels) channels", in: locale)
        }
    }

    /// libavformat 的容器名可能对应多种格式，需用扩展名区分。
    static func containerLabel(_ containerFormat: String?, fileExtension: String) -> String? {
        let ext = fileExtension.lowercased()
        let extLabel = ext.isEmpty ? nil : ext.uppercased()
        guard let family = containerFormat?.split(separator: ",").first.map({ String($0).lowercased() }) else {
            return extLabel
        }
        switch family {
        case "matroska": return ext == "webm" ? "WebM" : "MKV"
        case "mov": return ["mov", "m4v"].contains(ext) ? ext.uppercased() : "MP4"
        case "mpegts": return ext == "m2ts" ? "M2TS" : "TS"
        case "avi": return "AVI"
        case "flv": return "FLV"
        case "asf": return "WMV"
        default: return extLabel ?? family.uppercased()
        }
    }

    /// 按长短边分别分档后取较高档，竖屏和裁去黑边的片源仍能匹配原分辨率。
    static func resolutionLabel(width: Int, height: Int) -> String? {
        guard width > 0, height > 0 else { return nil }
        switch (max(width, height), min(width, height)) {
        case (let long, let short) where long >= 3200 || short >= 2000: return "4K"
        case (let long, let short) where long >= 2400 || short >= 1400: return "1440p"
        case (let long, let short) where long >= 1700 || short >= 1000: return "1080p"
        case (let long, let short) where long >= 1200 || short >= 700: return "720p"
        case (_, let short): return "\(short)p"
        }
    }

    static func codecLabel(_ codecName: String) -> String {
        switch codecName.lowercased() {
        case "hevc", "h265": "HEVC"
        case "h264", "avc": "H.264"
        case "av1": "AV1"
        case "vp9": "VP9"
        case "vp8": "VP8"
        case "mpeg2video": "MPEG-2"
        case "mpeg4": "MPEG-4"
        case "vc1": "VC-1"
        default: codecName.uppercased()
        }
    }

    static func hdrLabel(_ format: VideoFormat) -> String? {
        switch format {
        case .sdr: nil
        case .hdr10: "HDR10"
        case .hdr10Plus: "HDR10+"
        case .dolbyVision: "Dolby Vision"
        case .hlg: "HLG"
        }
    }
}
