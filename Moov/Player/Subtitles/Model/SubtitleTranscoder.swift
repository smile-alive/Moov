import Foundation
import OSLog

/// 把 CJK 多字节文本字幕转成 UTF-8，因为引擎会原样交给 libavcodec，
/// 而它会丢掉所有非 UTF-8 的字幕条。
enum SubtitleTranscoder {
    private static let log = Logger(subsystem: "dev.moov.app", category: "SubtitleTranscoder")

    // 用 Foundation 的 `.shiftJIS`（code page 932），不用 CoreFoundation 的，因为检测器只会返回前者。
    private static let encodings: [UInt] =
        [CFStringEncodings.GB_18030_2000, .big5, .EUC_KR]
        .map { CFStringConvertEncodingToNSStringEncoding(CFStringEncoding($0.rawValue)) }
        + [String.Encoding.shiftJIS.rawValue]

    static let directory = URL.temporaryDirectory.appending(path: "Subtitles", directoryHint: .isDirectory)

    static func playableURL(for url: URL) -> URL {
        guard url.pathExtension.lowercased() != "sup" else { return url }
        do {
            // shortcut: 在主 actor 上同步读取，文本字幕（远小于 1 MB）没问题；加载在这里卡顿时改到 actor 外。
            guard let text = utf8Text(from: try Data(contentsOf: url)) else { return url }
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            // 副本沿用原文件名，因为引擎靠扩展名判断格式。
            let copy = directory.appending(path: url.lastPathComponent)
            try Data(text.utf8).write(to: copy, options: .atomic)
            return copy
        } catch {
            log.error("subtitle transcode failed: \(error, privacy: .public)")
            return url
        }
    }

    /// `data` 不是这四种编码之一时返回 nil，由引擎自己读取。
    static func utf8Text(from data: Data) -> String? {
        guard String(data: data, encoding: .utf8) == nil else { return nil }
        var converted: NSString?
        var lossy: ObjCBool = false
        // 只作建议、不设为唯一候选，因为限定这四种时，Foundation 会把 Windows-1252 文件读成 GBK。
        let encoding = NSString.stringEncoding(
            for: data,
            encodingOptions: [.suggestedEncodingsKey: encodings, .allowLossyKey: false],
            convertedString: &converted,
            usedLossyConversion: &lossy)
        guard encodings.contains(encoding), !lossy.boolValue else { return nil }
        if let converted { return converted as String }
        // 末尾字符被截断的 UTF-8 文件仍然是 UTF-8。
        guard !(1...3).contains(where: { String(data: data.dropLast($0), encoding: .utf8) != nil }) else { return nil }
        // 只有一个非法字节时，检测器会报出编码但不返回文本，只用这个编码再读一次，允许有损。
        _ = NSString.stringEncoding(
            for: data,
            encodingOptions: [
                .suggestedEncodingsKey: [encoding], .useOnlySuggestedEncodingsKey: true, .allowLossyKey: true,
            ],
            convertedString: &converted,
            usedLossyConversion: &lossy)
        // 坏字节多于一个说明猜错了编码（奇数长度的 UTF-16 会被读成 GBK）。
        guard let text = converted as String?, text.unicodeScalars.count(where: { $0 == "\u{FFFD}" }) <= 1 else {
            log.error("subtitle detected as encoding \(encoding, privacy: .public) could not be decoded")
            return nil
        }
        return text
    }
}
