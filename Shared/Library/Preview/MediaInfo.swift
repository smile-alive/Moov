import AetherEngine
import Foundation

nonisolated struct MediaInfo: Codable, Equatable {
    /// 秒；0 表示未知。
    var duration: Double
    var containerFormat: String?
    var width: Int
    var height: Int
    var isHDR: Bool
    var videoCodec: String? = nil
    var hdrFormat: String? = nil
    /// 文件自带的起始时间戳，秒。
    var startTime: Double = 0
    /// 顺时针旋转角度。
    var rotation: Int = 0

    static let unknown = MediaInfo(duration: 0, containerFormat: nil, width: 0, height: 0, isHDR: false)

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

nonisolated extension MediaInfo {
    init(probe: SourceProbe, startTime: Double, rotation: Int) {
        self.init(
            duration: probe.durationSeconds.isFinite ? max(probe.durationSeconds, 0) : 0,
            containerFormat: probe.containerFormat,
            width: Int(probe.videoWidth),
            height: Int(probe.videoHeight),
            isHDR: probe.videoFormat != .sdr,
            videoCodec: probe.videoCodecName,
            hdrFormat: MediaInfoFormatter.hdrLabel(probe.videoFormat),
            startTime: startTime,
            rotation: rotation)
    }
}
