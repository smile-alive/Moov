import UniformTypeIdentifiers

enum ImportTypes {
    static let all = VideoFile.extensions.union(SubtitleMatcher.extensions).sorted()
        .compactMap { UTType(filenameExtension: $0) }
}
