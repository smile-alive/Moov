import Foundation

/// 引擎自带的位图判断是 internal 的，这里重复实现一份。
enum SubtitleCodec {
    private static let bitmapMarkers = ["pgs", "hdmv", "dvb_sub", "dvbsub", "dvd_sub", "dvdsub", "vobsub", "xsub"]

    static func isBitmap(_ codec: String) -> Bool {
        let name = codec.lowercased()
        return bitmapMarkers.contains { name.contains($0) }
    }

    /// 外挂的 ASS 和 SSA 文件都报 "ass"，内嵌的 SSA 轨道可能报 "ssa"。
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
