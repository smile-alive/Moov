import Foundation
import OSLog

/// libavcodec 会丢弃非 UTF-8 的字幕条。
nonisolated enum SubtitleTranscoder {
    private static let log = Logger(subsystem: "app.moov.Moov", category: "SubtitleTranscoder")

    // 检测器返回的是 Foundation 的 `.shiftJIS` 编码值。
    private static let encodings: [UInt] =
        [CFStringEncodings.GB_18030_2000, .big5, .EUC_KR]
        .map { CFStringConvertEncodingToNSStringEncoding(CFStringEncoding($0.rawValue)) }
        + [String.Encoding.shiftJIS.rawValue]

    static let directory = URL.temporaryDirectory.appending(path: "Subtitles", directoryHint: .isDirectory)

    static func playableURL(for url: URL) -> URL {
        guard url.pathExtension.lowercased() != "sup" else { return url }
        do {
            // 文本字幕通常不到 1 MB。若同步读取拖慢加载，将读取移出 MainActor。
            guard let text = utf8Text(from: try Data(contentsOf: url)) else { return url }
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            // 引擎靠扩展名识别字幕格式。
            let copy = directory.appending(path: url.lastPathComponent)
            try Data(text.utf8).write(to: copy, options: .atomic)
            return copy
        } catch {
            log.error("subtitle transcode failed: \(error, privacy: .public)")
            return url
        }
    }

    static func utf8Text(from data: Data) -> String? {
        guard String(data: data, encoding: .utf8) == nil else { return nil }
        var converted: NSString?
        var lossy: ObjCBool = false
        // 限定候选编码会让 Foundation 把 Windows-1252 误判为 GBK。
        let encoding = NSString.stringEncoding(
            for: data,
            encodingOptions: [.suggestedEncodingsKey: encodings, .allowLossyKey: false],
            convertedString: &converted,
            usedLossyConversion: &lossy)
        guard encodings.contains(encoding), !lossy.boolValue else { return nil }
        if let converted { return converted as String }
        // 末尾截断的 UTF-8 字符最多残留 3 个字节。
        guard !(1...3).contains(where: { String(data: data.dropLast($0), encoding: .utf8) != nil }) else { return nil }
        // 遇到非法字节时，检测器可能只返回编码。用该编码重试，允许替换坏字符。
        _ = NSString.stringEncoding(
            for: data,
            encodingOptions: [
                .suggestedEncodingsKey: [encoding], .useOnlySuggestedEncodingsKey: true, .allowLossyKey: true,
            ],
            convertedString: &converted,
            usedLossyConversion: &lossy)
        // 多个替换字符可能说明编码误判，例如把奇数长度的 UTF-16 当成 GBK。
        guard let text = converted as String?, text.unicodeScalars.count(where: { $0 == "\u{FFFD}" }) <= 1 else {
            log.error("subtitle detected as encoding \(encoding, privacy: .public) could not be decoded")
            return nil
        }
        return text
    }
}
