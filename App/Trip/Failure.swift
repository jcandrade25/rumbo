import Foundation

/// Something that did not work, in words for whoever drives.
struct Failure: Error {
    let text: String
    /// In the car nobody may be asked to pick up the iPhone.
    let inCar: String

    init(_ text: String, inCar: String? = nil) {
        self.text = text
        self.inCar = inCar ?? text
    }
}

/// Gives up on an answer that takes too long, without waiting for it.
@MainActor
func within<T: Sendable>(_ seconds: Double, else failure: Failure, _ work: @escaping @MainActor () async throws -> T) async throws -> T {
    var waiting: CheckedContinuation<T, any Error>?
    func answer(_ result: Result<T, any Error>) {
        waiting?.resume(with: result)
        waiting = nil
    }
    return try await withCheckedThrowingContinuation { continuation in
        waiting = continuation
        Task {
            do { answer(.success(try await work())) } catch { answer(.failure(error)) }
        }
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            answer(.failure(failure))
        }
    }
}
