import Foundation

enum LibraryError: Error, Equatable {
    case importInterrupted
    case invalidName
    case nameTaken(URL)
    case moveIntoItself(URL)
    case conflict([URL])
    case playing(URL)
    case changedSinceConfirmation
}

extension LibraryError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .importInterrupted:
            String(localized: "The system stopped Moov in the background before the files finished copying. Try again.")
        case .invalidName: String(localized: "Names can't be empty, contain “/”, or start with “.”.")
        case .nameTaken(let url): String(localized: "“\(DisplayName.truncated(url.lastPathComponent))” already exists.")
        case .moveIntoItself: String(localized: "A folder can't be moved into itself or one of its subfolders.")
        case .conflict: String(localized: "An item with the same name already exists in the destination.")
        case .playing(let url):
            String(
                localized:
                    "“\(DisplayName.truncated(url.lastPathComponent))” is playing and can't be deleted, moved, or renamed."
            )
        case .changedSinceConfirmation:
            String(localized: "These items changed after you confirmed. Nothing was deleted. Try again.")
        }
    }
}
