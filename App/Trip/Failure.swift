import MapKit

/// Something that did not go well, told to whoever drives: what happened, and what about it.
struct Failure: Error {
    let title: String
    let detail: String
    /// The detail for the car: there nobody may be asked to pick up the iPhone.
    let inCar: String

    init(_ title: String, _ detail: String, inCar: String? = nil) {
        self.title = title
        self.detail = detail
        self.inCar = inCar ?? detail
    }

    static let offline = Failure("Sin conexión", "No puedo buscar ahora")
    static let noRoute = Failure("No hay ruta", "Apple no encontró cómo llegar")

    /// What went wrong, whoever says it.
    init(_ error: any Error) {
        if let failure = error as? Failure { self = failure; return }
        // Apple has one error for many things, also for a place without roads. The reason that comes inside tells them apart.
        let inside = error as NSError, reason = inside.userInfo["MKDirectionsErrorCode"] as? Int ?? 0
        Diagnostics.log("REFUSED \(inside.domain) \(inside.code), reason \(reason)")
        if inside.domain == NSURLErrorDomain || [2, 22].contains(reason) {
            self = .offline
        } else if [1, 4, 5, 6, 7, 8, 9, 14, 16].contains(reason) {
            self = .noRoute
        } else if let apple = error as? MKError {
            self = apple.code == .loadingThrottled ? Failure("Espera un momento", "Van muchas búsquedas seguidas") : Failure("Apple no contestó", "Intenta en un momento")
        } else {
            self = Failure("Algo falló", "Intenta otra vez")
        }
    }
}

/// Asks once more when the connection dropped in the middle, as Apple advises (Technical Q&A QA1941).
@MainActor
func insisting<T>(_ question: @MainActor () async throws -> T) async throws -> T {
    do {
        return try await question()
    } catch let error as NSError where error.domain == NSURLErrorDomain && error.code == NSURLErrorNetworkConnectionLost {
        Diagnostics.log("ASKED again")
        return try await question()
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
