import Combine
import Foundation
import RumboKit
import UIKit

/// The trip, shared by the iPhone and the car.
@MainActor
final class NavigationStore: ObservableObject {
    static let shared = NavigationStore()

    enum Phase { case idle, planning, choosing, driving, arrived }
    enum Event { case chosen, started, rerouting, rerouted, rerouteFailed, arrived, ended }

    @Published private(set) var phase = Phase.idle
    @Published private(set) var destination: Place?
    /// The fastest first.
    @Published private(set) var routes: [Route] = []
    @Published private(set) var selected = 0
    @Published private(set) var progress: TripProgress?
    @Published private(set) var rerouting = false
    @Published private(set) var fix: Fix?
    @Published private(set) var access = LocationSource.Access.unknown
    @Published private(set) var muted = Preferences.muted
    /// Something to tell, for a few seconds.
    @Published private(set) var notice: String?
    let events = PassthroughSubject<Event, Never>()
    let location = LocationSource()

    private var guidance: Guidance?
    private var planner = VoicePlanner()
    private var ticket = 0
    private var nextReroute = Date.distantPast
    private var noticeEnd: Task<Void, Never>?
    private var watchers: Set<ObjectIdentifier> = []
    private var lastStep: Int?

    var route: Route? { routes.indices.contains(selected) ? routes[selected] : nil }
    var step: Step? {
        guard let route, let index = progress?.step, route.steps.indices.contains(index) else { return nil }
        return route.steps[index]
    }
    var nextStep: Step? {
        guard let route, let index = progress?.step, route.steps.indices.contains(index + 1) else { return nil }
        return route.steps[index + 1]
    }
    var arrival: Date? { progress.map { Date().addingTimeInterval($0.remainingTime) } }

    private init() {
        location.onFix = { [weak self] in self?.received($0) }
        location.onAccess = { [weak self] in self?.changed($0) }
    }

    /// A screen comes to the front or leaves it. Without screens nor a trip, the position is not read.
    func watch(_ screen: AnyObject, _ on: Bool) {
        if on { watchers.insert(ObjectIdentifier(screen)) } else { watchers.remove(ObjectIdentifier(screen)) }
        location.watch(!watchers.isEmpty)
    }

    // MARK: Planning

    func plan(to place: Place) {
        guard let here = fix?.coordinate else {
            tell(access == .refused ? "Falta el permiso de ubicación: Ajustes, Rumbo, Ubicación" : "Todavía no sé dónde estás. Intenta en un momento")
            return
        }
        if phase == .driving { stop() }
        ticket += 1
        let mine = ticket
        destination = place
        routes = []
        selected = 0
        phase = .planning
        Task {
            do {
                let found = try await AppleRoutes.find(from: here, to: place.coordinate, several: true)
                guard mine == ticket, phase == .planning else { return }
                routes = found
                phase = .choosing
                Diagnostics.log("ROUTES \(found.count), the first one with \(found[0].steps.count) turns in \(Int(found[0].distance)) m")
                events.send(.chosen)
            } catch {
                guard mine == ticket, phase == .planning else { return }
                clear()
                tell((error as? AppleRoutes.Failure)?.text ?? "No se pudo buscar la ruta")
            }
        }
    }

    func select(_ index: Int) {
        guard phase == .choosing, routes.indices.contains(index), index != selected else { return }
        selected = index
    }

    func start() {
        guard phase == .choosing, let route, let destination else { return }
        routes = [route]
        selected = 0
        phase = .driving
        follow(route)
        PlaceStore.shared.save(destination, as: .recent)
        if Preferences.rehearses || Demo.stage != nil { location.drive(route, from: Demo.shared.start(on: route), speed: Demo.shared.speed) }
        location.guide(true)
        VoicePlayer.shared.say("\(destination.name), \(Words.spoken(time: route.time))", after: "start")
        Diagnostics.log("TRIP starts")
        events.send(.started)
        if let fix { received(fix) }
    }

    /// Ends the trip, or leaves the choice of route.
    func stop() {
        let driving = phase == .driving
        ticket += 1
        clear()
        guard driving else { return }
        location.guide(false)
        location.stopPretending()
        VoicePlayer.shared.stop()
        Diagnostics.log("TRIP ends by hand")
        events.send(.ended)
    }

    /// Leaves the screen that says it arrived.
    func finish() {
        if phase == .arrived { clear() }
    }

    func toggleVoice() {
        Preferences.muted.toggle()
        muted = Preferences.muted
        if muted { VoicePlayer.shared.stop() }
    }

    func tell(_ text: String) {
        notice = text
        noticeEnd?.cancel()
        noticeEnd = Task {
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { notice = nil }
        }
    }

    private func clear() {
        phase = .idle
        destination = nil
        routes = []
        selected = 0
        progress = nil
        guidance = nil
        rerouting = false
        lastStep = nil
    }

    // MARK: Driving

    private func follow(_ route: Route) {
        guidance = Guidance(route: route)
        planner = VoicePlanner()
        progress = nil
        lastStep = nil
    }

    private func changed(_ access: LocationSource.Access) {
        self.access = access
        if access == .vague { tell("Activa la ubicación exacta: Ajustes, Rumbo, Ubicación") }
    }

    private func received(_ fix: Fix) {
        self.fix = fix
        guard phase == .driving, let route, var guide = guidance else { return }
        let now = guide.update(with: fix)
        guidance = guide
        progress = now
        switch now.status {
        case .arrived:
            arrive()
        case .lost:
            reroute(from: fix)
        case .onRoute, .leaving:
            guard !rerouting else { return }
            if now.step != lastStep {
                lastStep = now.step
                Diagnostics.log("TURN \(now.step ?? -1) of \(route.steps.count) in \(Int(now.toStep)) m, gps \(Int(fix.accuracy)) m")
            }
            if let call = planner.call(route: route, progress: now, speed: fix.speed) {
                VoicePlayer.shared.say(call.text, after: call.moment == .now ? "turn" : nil, urgent: call.moment == .now)
            }
        }
    }

    private func reroute(from fix: Fix) {
        guard !rerouting, Date() > nextReroute, let destination else { return }
        rerouting = true
        ticket += 1
        let mine = ticket
        Diagnostics.log("LOST \(Int(progress?.awayFromRoute ?? 0)) m away, gps \(Int(fix.accuracy)) m")
        VoicePlayer.shared.play("reroute")
        events.send(.rerouting)
        Task {
            do {
                let found = try await AppleRoutes.find(from: fix.coordinate, to: destination.coordinate, several: false)
                guard mine == ticket, phase == .driving else { return }
                rerouting = false
                routes = [found[0]]
                follow(found[0])
                Diagnostics.log("REROUTED")
                events.send(.rerouted)
                if let last = self.fix { received(last) }
            } catch {
                guard mine == ticket, phase == .driving else { return }
                rerouting = false
                nextReroute = Date().addingTimeInterval(8)
                tell("\((error as? AppleRoutes.Failure)?.text ?? "No se pudo recalcular"). Sigo con la ruta de antes")
                events.send(.rerouteFailed)
            }
        }
    }

    private func arrive() {
        phase = .arrived
        guidance = nil
        location.guide(false)
        location.stopPretending()
        VoicePlayer.shared.say("Llegaste", after: "arrive")
        Diagnostics.log("ARRIVED")
        events.send(.arrived)
    }
}
