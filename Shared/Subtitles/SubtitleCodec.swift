import Foundation

/// 引擎没有公开判断位图字幕的方法。
nonisolated enum SubtitleCodec {
    private static let bitmapMarkers = ["pgs", "hdmv", "dvb_sub", "dvbsub", "dvd_sub", "dvdsub", "vobsub", "xsub"]

    static func isBitmap(_ codec: String) -> Bool {
        let name = codec.lowercased()
        return bitmapMarkers.contains { name.contains($0) }
    }

    /// 引擎把外挂 SSA 标为 `ass`，内嵌 SSA 则可能标为 `ssa`。
    static func isASS(_ codec: String) -> Bool {
        let name = codec.lowercased()
        return name == "ass" || name == "ssa"
    }

    static func label(_ codec: String) -> String {
        let name = codec.lowercased()
        if isASS(name) { return "ASS" }
        if name == "subrip" || name == "srt" { return "SRT" }
        if name == "webvtt" || name == "vtt" { return "WebVTT" }
        if name.contains("pgs") || name.contains("hdmv") { return "PGS" }
        if name.contains("dvd") || name.contains("vobsub") { return "VobSub" }
        if name.contains("dvb") { return "DVB" }
        return codec.uppercased()
    }
}
