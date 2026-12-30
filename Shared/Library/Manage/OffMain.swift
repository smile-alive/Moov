import Foundation

enum OffMain {
    @concurrent static func run<T: Sendable>(_ work: @Sendable () throws -> T) async throws -> T {
        try work()
    }
}
