import AetherEngine
import Foundation

/// 引擎没有上报的值不生成行。
enum MediaInfoFormatter {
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
        // 数字先转成文本再插值，因为直接插值整数会带上 locale 的分组符（"3,840"）。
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

    /// 音轨列表里一条音轨的说明，如 "AAC · 立体声 · 英语"。
    static func audioTrackSummary(_ track: TrackInfo, locale: Locale = .current) -> String {
        var parts = [track.codec.uppercased()]
        if let channels = channelLabel(track.channels, locale: locale) { parts.append(channels) }
        if let language = TrackLabel.languageName(track.language, locale: locale) { parts.append(language) }
        return parts.joined(separator: " · ")
    }

    private static func rows(_ pairs: [(String, String?)]) -> [MediaInfoRow] {
        pairs.compactMap { label, value in value.map { MediaInfoRow(label: label, value: $0) } }
    }

    /// 固定 locale，数字写法不随设备地区变化。
    private static func decimal(_ value: Double, maxFraction: Int) -> String {
        value.formatted(
            .number.precision(.fractionLength(0...maxFraction)).grouping(.never).locale(
                Locale(identifier: "en_US_POSIX"))
        )
    }

    /// 单位是 bit/s；0 表示容器没有声明码率。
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

    /// `containerFormat` 是 libavformat 的名字（"matroska,webm"、"mov,mp4,m4a,3gp,3g2,mj2"、"mpegts"）。
    /// 一个族对应多个扩展名时，按扩展名选标签。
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

    /// 长边和短边各算一档，取较高的一档，所以裁成 3840×1608 的宽银幕片子仍然显示 4K。
    /// 竖屏片源按长短边当横屏分档：1080×1920 是 1080p。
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

    /// `codecName` 是 libavcodec 的名字（"hevc"、"h264"、"av1"）。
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
