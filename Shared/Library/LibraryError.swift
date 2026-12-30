import Foundation

nonisolated enum LibraryError: Error, Equatable {
    case importInterrupted
    case invalidName
    case nameTaken(URL)
    case moveIntoItself(URL)
    case conflict([URL])
    case playing(URL)
}

nonisolated extension LibraryError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .importInterrupted:
            String(localized: "Copying was interrupted in the background. Try again.")
        case .invalidName: String(localized: "Names can't be empty, contain “/”, or start with “.”.")
        case .nameTaken(let url): String(localized: "“\(DisplayName.truncated(url.lastPathComponent))” already exists.")
        case .moveIntoItself: String(localized: "Can't move a folder into itself or a subfolder.")
        case .conflict: String(localized: "An item with the same name already exists in the destination.")
        case .playing(let url):
            String(
                localized:
                    "Can't modify “\(DisplayName.truncated(url.lastPathComponent))” while it's playing."
            )
        }
    }
}
