import AetherEngine
import Foundation

/// 片库行要显示的媒体信息，探测一次后随缩略图落盘缓存。探测失败时各项都是未知值。
struct MediaInfo: Codable, Equatable {
    /// 秒；0 表示未知。
    var duration: Double
    /// libavformat 的容器名，见 `MediaInfoFormatter.containerLabel`。
    var containerFormat: String?
    var width: Int
    var height: Int
    var isHDR: Bool
    /// libavcodec 的编码名，见 `MediaInfoFormatter.codecLabel`。
    var videoCodec: String? = nil
    /// HDR 种类标签（"HDR10"、"Dolby Vision"），SDR 时为 nil。
    var hdrFormat: String? = nil

    static let unknown = MediaInfo(duration: 0, containerFormat: nil, width: 0, height: 0, isHDR: false)

    /// 视频行副标题，如 "2:43:52 · MKV · 4K HDR"。未知的部分省略；还没探测时只有按扩展名推出的容器。
    static func summary(_ info: MediaInfo?, fileExtension: String) -> String {
        var parts: [String] = []
        if let info, info.duration > 0 { parts.append(TimeFormat.clock(info.duration)) }
        if let container = MediaInfoFormatter.containerLabel(info?.containerFormat, fileExtension: fileExtension) {
            parts.append(container)
        }
        if let info, let resolution = MediaInfoFormatter.resolutionLabel(width: info.width, height: info.height) {
            parts.append(info.isHDR ? "\(resolution) HDR" : resolution)
        }
        return parts.joined(separator: " · ")
    }

    /// 长按预览的详情，如 "2:43:52 · 4K HEVC HDR10 · 58.2 GB · 2 subtitles"。未知的部分省略。
    static func detail(_ info: MediaInfo?, size: Int64, subtitleCount: Int?, locale: Locale = .current) -> String {
        var parts: [String] = []
        if let info, info.duration > 0 { parts.append(TimeFormat.clock(info.duration)) }
        let video = [
            info.flatMap { MediaInfoFormatter.resolutionLabel(width: $0.width, height: $0.height) },
            info?.videoCodec.map(MediaInfoFormatter.codecLabel),
            info?.hdrFormat,
        ].compactMap(\.self)
        if !video.isEmpty { parts.append(video.joined(separator: " ")) }
        if size > 0 { parts.append(size.formatted(.byteCount(style: .file).locale(locale))) }
        if let subtitleCount, subtitleCount > 0 {
            parts.append(String(localized: "\(subtitleCount) subtitles", in: locale))
        }
        return parts.joined(separator: " · ")
    }
}

extension MediaInfo {
    init(probe: SourceProbe) {
        self.init(
            duration: probe.durationSeconds.isFinite ? max(probe.durationSeconds, 0) : 0,
            containerFormat: probe.containerFormat,
            width: Int(probe.videoWidth),
            height: Int(probe.videoHeight),
            isHDR: probe.videoFormat != .sdr,
            videoCodec: probe.videoCodecName,
            hdrFormat: MediaInfoFormatter.hdrLabel(probe.videoFormat))
    }
}
