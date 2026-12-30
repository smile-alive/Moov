import Foundation

struct MoveRequest: Identifiable {
    let id = UUID()
    let items: [URL]
}
