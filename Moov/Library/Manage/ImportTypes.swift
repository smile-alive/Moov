import UniformTypeIdentifiers

/// 片库「导入」允许选的文件类型：全部视频和字幕扩展名。系统没有内置的视频类型由 Info.plist 的
/// `UTImportedTypeDeclarations` 声明；字幕没有声明，`UTType(filenameExtension:)` 给出动态类型。
enum ImportTypes {
    static let all = VideoFile.extensions.union(SubtitleMatcher.extensions).sorted()
        .compactMap { UTType(filenameExtension: $0) }
}
