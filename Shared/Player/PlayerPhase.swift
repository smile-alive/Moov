enum PlayerPhase: Equatable {
    enum Failure: Equatable { case fileMissing, unplayable }

    case idle, loading, ready, ended
    case failed(Failure)
}

enum SkipDirection { case backward, forward }
