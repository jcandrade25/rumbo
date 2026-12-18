import Combine
import Foundation
import RumboKit

/// The trip, shared by the iPhone and the car.
@MainActor
final class NavigationStore: ObservableObject {
    static let shared = NavigationStore()

    enum Phase { case idle, choosing, driving, arrived }

    /// The trip under way.
    struct Trip: Identifiable {
        let id = UUID()
        let place: Place
        /// The car drives by itself, to see a trip without moving.
        let rehearsed: Bool
        fileprivate(set) var guidance: Guidance
        fileprivate(set) var progress: TripProgress?
        fileprivate(set) var rerouting = false
        /// Off the route, so its turns mean nothing until the car is back on it or there is another one.
        fileprivate(set) var astray = false
        fileprivate var planner = VoicePlanner(), pace = ReroutePace(), parking: Parking
        /// Positions back on the route while another one is being looked for.
        fileprivate var back = 0
        fileprivate var logged: Int?

        var route: Route { guidance.route }

        /// What there is to do while no other route comes.
        fileprivate var meanwhile: String {
            if astray { return "Vuelve a la ruta" }
            return route.turnsAround(at: progress?.step, heading: guidance.heading) ? route.steps[0].action : "Sigo con la ruta de antes"
        }

        fileprivate mutating func follow(_ route: Route) {
            guidance = Guidance(route: route.facing(guidance.heading), heading: guidance.heading)
            planner = VoicePlanner()
            progress = nil
            rerouting = false
            astray = false
            logged = nil
        }
    }

    /// The routes to a place, the fastest first, to choose one.
    struct Offer: Identifiable {
        let id = UUID()
        let place: Place
        let routes: [Route]
        fileprivate(set) var selected = 0
    }

    /// The car has its own detail: there nobody may be asked to pick up the iPhone. Nil is nothing for the car.
    struct Notice: Equatable {
        var title: String
        var detail: String
        var inCar: String?
    }

    @Published private(set) var trip: Trip?
    /// The place whose routes are being looked for. The trip under way goes on meanwhile.
    @Published private(set) var asking: Place?
    @Published private(set) var offer: Offer?
    /// Where the last trip ended, until somebody has seen it.
    @Published private(set) var arrived: Place?
    @Published private(set) var fix: Fix?
    @Published private(set) var access = LocationSource.Access.unknown
    @Published private(set) var muted = Preferences.muted
    /// Something to tell, for a few seconds.
    @Published private(set) var notice: Notice?
    /// CarPlay is on, with this app in front or not.
    var carConnected = false
    let location = LocationSource()

    private var planning: Task<Void, Never>?
    private var detour: Task<Void, Never>?
    private var noticeEnd: Task<Void, Never>?
    private var clock: Timer?
    private var watchers: Set<ObjectIdentifier> = []
    /// Where the car was heading when it last moved. Standing still, the GPS does not tell.
    private var heading: (course: Double, time: Double)?

    var phase: Phase { offer != nil ? .choosing : trip != nil ? .driving : arrived != nil ? .arrived : .idle }
    var destination: Place? { offer?.place ?? trip?.place ?? arrived }
    var routes: [Route] { offer?.routes ?? trip.map { [$0.route] } ?? [] }
    var selected: Int { offer?.selected ?? 0 }
    var route: Route? { offer.map { $0.routes[$0.selected] } ?? trip?.route }
    var progress: TripProgress? { trip?.progress }
    var rerouting: Bool { trip?.rerouting == true }
    var astray: Bool { trip?.astray == true }
    var step: Step? { step(0) }
    var nextStep: Step? { step(1) }
    var arrival: Date? { progress.map { Date().addingTimeInterval($0.remainingTime) } }

    private func step(_ after: Int) -> Step? {
        guard let trip, let index = trip.progress?.step, trip.route.steps.indices.contains(index + after) else { return nil }
        return trip.route.steps[index + after]
    }

    private init() {
        location.onFix = { [weak self] in self?.received($0) }
        location.onAccess = { [weak self] in self?.changed($0) }
    }

    /// A screen comes to the front or leaves it. Without screens nor a trip, the position is not read.
    func watch(_ screen: AnyObject, _ on: Bool) {
        if on { watchers.insert(ObjectIdentifier(screen)) } else { watchers.remove(ObjectIdentifier(screen)) }
        location.watch(!watchers.isEmpty)
    }

    /// Where the iPhone is now. It waits a little for a good position, and then takes one that is not too bad.
    func position() async throws -> Coordinate {
        if access == .refused { throw Failure("Falta la ubicación", "Toca PERMITIR en el mapa", inCar: "Rumbo no tiene permiso") }
        for left in (0..<50).reversed() {
            if let fix, location.fresh, fix.accuracy <= (left > 0 ? 100 : 1000) { return fix.coordinate }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw access == .vague ? Failure("Ubicación aproximada", "Toca PERMITIR en el mapa", inCar: "Rumbo necesita la exacta") : Failure("No sé dónde estás", "Intenta en un momento")
    }

    private func changed(_ access: LocationSource.Access) { self.access = access }

    // MARK: Choosing a route

    func plan(to place: Place) {
        planning?.cancel()
        VoicePlayer.shared.prepare()
        arrived = nil
        asking = place
        planning = Task {
            do {
                let found = try await AppleRoutes.find(from: try await position(), to: place.coordinate, several: true)
                guard !Task.isCancelled else { return }
                asking = nil
                offer = Offer(place: place, routes: found)
                Diagnostics.log("ROUTES \(found.count), the first one with \(found[0].steps.count) turns in \(Int(found[0].distance)) m")
            } catch {
                guard !Task.isCancelled else { return }
                asking = nil
                tell(error)
            }
        }
    }

    func select(_ index: Int) {
        guard let offer, offer.routes.indices.contains(index), index != offer.selected else { return }
        self.offer?.selected = index
    }

    /// Leaves the search or the choice of a route. The trip under way, if there is one, goes on.
    func cancel() {
        planning?.cancel()
        asking = nil
        offer = nil
    }

    // MARK: The trip

    func start() {
        guard let offer else { return }
        let rehearsed = Preferences.rehearses || trip?.rehearsed == true, now = Date.timeIntervalSinceReferenceDate
        // Some minutes later it may have been parked the other way round. A rehearsal begins along its route.
        let course = heading.flatMap { !rehearsed && now - $0.time < 180 ? $0.course : nil }
        let chosen = offer.routes[offer.selected], route = chosen.facing(course)
        if Preferences.rehearses { Preferences.rehearses = false } // only for one trip
        cancel()
        detour?.cancel()
        arrived = nil
        trip = Trip(place: offer.place, rehearsed: rehearsed, guidance: Guidance(route: route, heading: course), parking: Parking(at: now))
        PlaceStore.shared.save(offer.place, as: .recent)
        if VoicePlayer.shared.speaksLines {
            VoicePlayer.shared.line(.start, after: "start")
        } else {
            VoicePlayer.shared.say("\(offer.place.name), \(Words.spoken(time: route.time))", after: "start")
        }
        if Demo.stage != nil {
            let road = Demo.shared.road(for: chosen, of: offer.routes)
            location.drive(road, from: Demo.shared.start(on: road, for: chosen), speed: Demo.shared.speed)
        } else if rehearsed {
            location.drive(route)
        }
        location.guide(true)
        lookAtTheClock()
        Diagnostics.log("TRIP starts")
        if rehearsed { tell("Viaje de ensayo", "La posición no es real") }
        if let fix { received(fix) }
    }

    /// Ends the trip by hand.
    func stop() {
        cancel()
        guard trip != nil else { return }
        end()
        VoicePlayer.shared.stop()
        Diagnostics.log("TRIP ends by hand")
    }

    /// Somebody has seen that it arrived.
    func finish() { arrived = nil }

    func toggleVoice() {
        Preferences.muted.toggle()
        muted = Preferences.muted
        if muted { VoicePlayer.shared.stop() }
    }

    func tell(_ title: String, _ detail: String, kept: Bool = false) { tell(Notice(title: title, detail: detail, inCar: detail), kept: kept) }

    func tell(_ error: any Error) {
        let failure = Failure(error)
        tell(Notice(title: failure.title, detail: failure.detail, inCar: failure.inCar))
    }

    /// `kept` waits until somebody has the map in front.
    func tell(_ new: Notice, kept: Bool = false) {
        notice = new
        noticeEnd?.cancel()
        noticeEnd = Task {
            while kept, watchers.isEmpty, !Task.isCancelled { try? await Task.sleep(for: .seconds(1)) }
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { notice = nil }
        }
    }

    /// Takes away what is being told.
    func hush() {
        noticeEnd?.cancel()
        notice = nil
    }

    private func end() {
        detour?.cancel()
        clock?.invalidate()
        trip = nil
        location.guide(false)
        location.stopPretending()
    }

    /// In a car park the GPS may say nothing more, so the trip that nobody ended is looked for with a clock.
    private func lookAtTheClock() {
        clock?.invalidate()
        let timer = Timer(timeInterval: 15, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.endIfParked() } }
        RunLoop.main.add(timer, forMode: .common)
        clock = timer
    }

    private func endIfParked() {
        guard let trip else { return }
        let left = trip.progress?.remaining ?? trip.route.length
        guard trip.parking.isOver(at: Date.timeIntervalSinceReferenceDate, left: left, inCar: carConnected, watched: !watchers.isEmpty) else { return }
        cancel()
        end()
        // Without a word: the iPhone may be in a pocket by now. Whoever opens the app later sees what happened.
        if left <= Parking.near { arrived = trip.place } else { tell("Cerré el viaje", "El carro llevaba rato quieto", kept: true) }
        Diagnostics.log("TRIP ends parked, \(Int(left)) m before the end")
    }

    private func received(_ fix: Fix) {
        self.fix = fix
        if trip?.rehearsed != true, fix.speed > 2, let course = fix.course { heading = (course, fix.time) } // faster than somebody on foot
        guard var trip else { return }
        let progress = trip.guidance.update(with: fix)
        trip.progress = progress
        trip.parking.saw(speed: fix.speed, at: fix.time)
        if progress.status == .onRoute {
            trip.astray = false
            if fix.speed > 2.5 { trip.pace.follows(at: fix.time) }
            if trip.rerouting {
                trip.back += 1
                if trip.back > 1 { // it came back by itself
                    detour?.cancel()
                    trip.rerouting = false
                }
            }
        }
        switch progress.status {
        case .unclear:
            break
        case .arrived:
            return arrive(at: trip.place)
        case .lost:
            // Told to turn around, that is still what there is to do.
            trip.astray = !trip.route.turnsAround(at: progress.step, heading: trip.guidance.heading)
            guard !trip.rerouting else { break }
            let ask = trip.pace.ask(at: fix.time)
            guard ask.now else { break }
            Diagnostics.log("LOST \(Int(progress.awayFromRoute)) m away, gps \(Int(fix.accuracy)) m")
            trip.rerouting = true
            trip.back = 0
            reroute(to: trip.place, from: fix, tells: ask.first)
        case .onRoute, .leaving:
            guard !trip.rerouting, !trip.astray else { break }
            if progress.step != trip.logged {
                trip.logged = progress.step
                Diagnostics.log("TURN \(progress.step ?? -1) of \(trip.route.steps.count) in \(Int(progress.toStep)) m, gps \(Int(fix.accuracy)) m")
            }
            if let call = trip.planner.call(route: trip.route, progress: progress, speed: fix.speed) {
                let voice = VoicePlayer.shared
                if !voice.speaksLines {
                    voice.say(call.text, after: call.moment == .now ? "turn" : nil, urgent: call.moment == .now)
                } else if call.moment == .now { // a voice of the game only says the turn itself; a roundabout, only its sound
                    if let line = call.voiceLine { voice.line(line, after: "turn", urgent: true) } else { voice.play("turn") }
                }
            }
        }
        self.trip = trip
    }

    /// `tells` is false when the car goes on losing its route: once is enough to know.
    private func reroute(to place: Place, from fix: Fix, tells: Bool) {
        if tells {
            if VoicePlayer.shared.speaksLines { VoicePlayer.shared.line(.wrongway, after: "reroute") } else { VoicePlayer.shared.play("reroute") }
        }
        detour?.cancel()
        detour = Task {
            do {
                try Demo.shared.refuse()
                let found = try await AppleRoutes.find(from: fix.coordinate, to: place.coordinate, several: false)
                guard !Task.isCancelled, trip != nil else { return }
                trip?.follow(found[0])
                Diagnostics.log("REROUTED")
                if let last = self.fix { received(last) }
            } catch {
                guard !Task.isCancelled, let trip else { return }
                self.trip?.rerouting = false
                guard tells else { return }
                let title = Failure(error).title, detail = trip.meanwhile
                tell(title, detail)
                // Nobody may be looking. A voice of the game has no line for it: it stays on the screen.
                if !VoicePlayer.shared.speaksLines { VoicePlayer.shared.say("\(title). \(detail)") }
            }
        }
    }

    private func arrive(at place: Place) {
        end()
        arrived = place
        if VoicePlayer.shared.speaksLines { VoicePlayer.shared.line(.arrive, after: "arrive") } else { VoicePlayer.shared.say("Llegaste", after: "arrive") }
        Diagnostics.log("ARRIVED")
    }
}
