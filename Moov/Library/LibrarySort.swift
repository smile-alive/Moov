import Foundation

enum LibrarySort: String, CaseIterable, Identifiable {
    case name
    case dateAdded
    case recentlyPlayed

    static let storageKey = "library.sort"

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .name: "Name"
        case .dateAdded: "Date Added"
        case .recentlyPlayed: "Recently Played"
        }
    }

    func sorted(_ videos: [LibraryVideo], lastPlayed: [String: Date] = [:]) -> [LibraryVideo] {
        func byName(_ a: LibraryVideo, _ b: LibraryVideo) -> Bool {
            a.file.url.lastPathComponent.localizedStandardCompare(b.file.url.lastPathComponent) == .orderedAscending
        }
        return switch self {
        case .name:
            videos.sorted(by: byName)
        case .dateAdded:
            videos.sorted { $0.added == $1.added ? byName($0, $1) : $0.added > $1.added }
        case .recentlyPlayed:
            videos.sorted { a, b in
                switch (lastPlayed[a.relativePath], lastPlayed[b.relativePath]) {
                case (let x?, let y?) where x != y: x > y
                case (_?, nil): true
                case (nil, _?): false
                default: byName(a, b)
                }
            }
        }
    }
}
