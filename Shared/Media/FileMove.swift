import Foundation

nonisolated struct FileMove: Hashable, Sendable {
    let from: URL
    let to: URL
}
