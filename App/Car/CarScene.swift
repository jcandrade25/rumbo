import CarPlay
import Combine
import MapKit
import RumboKit
import UIKit

/// The screen of the car: the map, and over it the cards and buttons that Apple draws.
@MainActor
final class CarScene: UIResponder, CPTemplateApplicationSceneDelegate {
    private var controller: CPInterfaceController?
    private var map: GameMapView?
    private var base: CPMapTemplate?
    private var session: CPNavigationSession?
    private var subscriptions: Set<AnyCancellable> = []
    private var store: NavigationStore { .shared }

    /// What the screen shows now, to change only what is different.
    private struct Shown {
        var offer: UUID?, trip: UUID?, turn = "", paused: String?, message: Message?, buttons = "", leaving = false
    }
    private var shown = Shown()
    private var panning = false, pinching = false
    private var telling: Task<Void, Never>?, looking: Task<Void, Never>?
    /// What the search found, and why when it found nothing.
    private var found: [Place] = [], nothing = ""

    func templateApplicationScene(_ scene: CPTemplateApplicationScene, didConnect interfaceController: CPInterfaceController, to window: CPWindow) {
        Diagnostics.log("CAR connected, \(Int(window.bounds.width))x\(Int(window.bounds.height)) at \(window.screen.scale)x")
        controller = interfaceController
        interfaceController.delegate = self
        store.carConnected = true
        store.finish() // where it arrived before is not for the car
        let map = GameMapView(.car, in: scene), root = UIViewController()
        map.screenStyle = scene.contentStyle
        root.view = map
        window.rootViewController = root
        self.map = map

        let base = CPMapTemplate()
        base.mapDelegate = self
        base.automaticallyHidesNavigationBar = false // with a knob, what hides is hard to find
        base.guidanceBackgroundColor = Theme.navy
        base.tripEstimateStyle = .dark
        self.base = base
        setButtons()
        interfaceController.setRootTemplate(base, animated: false) { [weak self] done, error in
            self?.answer("the map")(done, error)
            // Before this there is no map template to show anything on.
            if done, self?.base === base { self?.listen() }
        }
    }

    private func listen() {
        guard let map else { return }
        store.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.refresh() }.store(in: &subscriptions)
        map.$following.removeDuplicates().receive(on: DispatchQueue.main).sink { [weak self] _ in self?.setButtons() }.store(in: &subscriptions)
        map.$snapped.map { $0?.id }.removeDuplicates().receive(on: DispatchQueue.main).sink { [weak self] _ in self?.setButtons() }.store(in: &subscriptions)
        refresh()
        Demo.shared.carReady(self)
    }

    func templateApplicationScene(_ scene: CPTemplateApplicationScene, didDisconnect interfaceController: CPInterfaceController, from window: CPWindow) {
        Diagnostics.log("CAR disconnected")
        subscriptions = []
        looking?.cancel()
        telling?.cancel()
        session?.cancelTrip() // the trip goes on, on the iPhone
        session = nil
        map?.removeFromSuperview()
        map = nil
        base = nil
        controller = nil
        shown = Shown()
        (panning, pinching) = (false, false)
        store.carConnected = false
        store.finish() // if it arrived, it was said here
    }

    func contentStyleDidChange(_ contentStyle: UIUserInterfaceStyle) { map?.screenStyle = contentStyle }

    /// Without somebody to tell, CarPlay closes the whole app when an order fails.
    private func answer(_ order: String) -> (Bool, (any Error)?) -> Void {
        { done, error in if !done || error != nil { Diagnostics.log("CAR refused \(order): \(error?.localizedDescription ?? "no reason")") } }
    }

    private func open(_ template: CPTemplate, _ name: String) {
        controller?.pushTemplate(template, animated: true, completion: answer(name))
    }

    private func closeLists() {
        guard let controller, controller.templates.count > 1 else { return }
        controller.popToRootTemplate(animated: true, completion: answer("to go back to the map"))
    }

    // MARK: Buttons

    /// Pixels to a point on this screen. CarPlay counts the pixels of a picture: with more of them the turn would be too
    /// wide, and would push its words off the card.
    private var scale: CGFloat { max(controller?.carTraitCollection.displayScale ?? 2, 1) }

    private func badge(_ name: String) -> UIImage { MarkerArt.badge(name, scale: scale) }

    private func setButtons() {
        guard let base, let map else { return }
        let rehearsed = store.trip?.rehearsed, snapped = map.snapped
        let now = "\(panning) \(leaving) \(String(describing: rehearsed)) \(store.muted) \(map.following) \(snapped?.id.uuidString ?? "")"
        guard now != shown.buttons else { return }
        shown.buttons = now

        func word(_ title: String, _ action: @escaping (CarScene) -> Void) -> CPBarButton {
            CPBarButton(title: title) { [weak self] _ in if let self { action(self) } }
        }
        func button(_ name: String, _ action: @escaping (CarScene) -> Void) -> CPMapButton {
            let button = CPMapButton { [weak self] _ in if let self { action(self) } }
            button.image = MarkerArt.plain(name, side: 24, scale: scale)
            return button
        }
        if panning {
            base.leadingNavigationBarButtons = [word("Listo") { $0.base?.dismissPanningInterface(animated: true) }]
            // Stuck to a place: the way there.
            base.trailingNavigationBarButtons = snapped == nil ? [] : [word("Ir") { $0.goToSnapped() }]
            return
        }
        if leaving {
            base.leadingNavigationBarButtons = [word("Cancelar") { $0.store.cancel() }]
            base.trailingNavigationBarButtons = []
        } else {
            let places = word("Lugares") { $0.showPlaces() }, search = word("Buscar") { $0.showSearch() }
            // On the way, the car may not let anybody type: fuel and food are in the places.
            base.leadingNavigationBarButtons = rehearsed == nil ? [places] : [word(rehearsed == true ? "Terminar ensayo" : "Terminar") { $0.store.stop() }]
            base.trailingNavigationBarButtons = rehearsed == nil ? [search] : [search, places]
        }
        // The first one moves the map; once it has been moved, it goes back to the car.
        let place = map.following ? button("pan") { $0.base?.showPanningInterface(animated: true) } : button("me") { $0.map?.recenter() }
        base.mapButtons = [place, button("add") { $0.map?.zoom(by: 0.8) }, button("minus") { $0.map?.zoom(by: -0.8) },
                           button(store.muted ? "mute" : "voice") { $0.store.toggleVoice() }]
    }

    // MARK: What the trip does

    /// The driver is choosing where to go, and that takes the place of the card of the turn.
    private var leaving: Bool { store.asking != nil || store.offer != nil }

    private func refresh() {
        guard let base else { return }
        let back = shown.leaving && !leaving
        shown.leaving = leaving
        if store.offer?.id != shown.offer {
            shown.offer = store.offer?.id
            if let offer = store.offer { show(offer, on: base) } else { base.hideTripPreviews() }
        }
        if store.trip?.id != shown.trip {
            shown.trip = store.trip?.id
            shown.turn = ""
            shown.paused = nil
            if store.arrived == nil { session?.cancelTrip() } else { session?.finishTrip() }
            session = store.trip.map { base.startNavigationSession(for: trip(to: $0.place, by: [$0.route])) }
        }
        guide(on: base, again: back)
        tell()
        setButtons()
    }

    private func trip(to place: Place, by routes: [Route]) -> CPTrip {
        func item(_ place: Coordinate, _ name: String) -> MKMapItem {
            let item = MKMapItem(placemark: MKPlacemark(coordinate: place.location))
            item.name = name
            return item
        }
        let choices = routes.enumerated().map { index, route in
            var names = route.name.isEmpty ? [Words.distance(route.distance)] : Words.through(route.name)
            // When none of them fits CarPlay cuts the longest, and "Por la Aveni…" may be any route. It has 114 points and
            // measures a little wider than here: "Conexión Norte" fitted here and not there.
            if !names.contains(where: { Self.lines($0, .systemFont(ofSize: 16), width: 108).count == 1 }) { names = names.suffix(1) }
            let more = [Words.distance(route.distance)] + (route.hasTolls ? ["con peajes"] : []) + (index == 0 && routes.count > 1 ? ["la más rápida"] : [])
            let choice = CPRouteChoice(summaryVariants: names, additionalInformationVariants: [more.joined(separator: ", "), Words.distance(route.distance)],
                                       selectionSummaryVariants: [Words.time(route.time)])
            choice.userInfo = index
            return choice
        }
        return CPTrip(origin: item(routes.first?.line.first ?? place.coordinate, "Aquí"), destination: item(place.coordinate, place.name), routeChoices: choices)
    }

    private func show(_ offer: NavigationStore.Offer, on base: CPMapTemplate) {
        closeLists()
        let trip = trip(to: offer.place, by: offer.routes), first = offer.routes[offer.selected]
        base.showRouteChoicesPreview(for: trip, textConfiguration: CPTripPreviewTextConfiguration(startButtonTitle: "Ir", additionalRoutesButtonTitle: "Más rutas", overviewButtonTitle: "Ver ruta"))
        base.update(CPTravelEstimates(distanceRemaining: Self.measure(first.distance), timeRemaining: first.time), for: trip, with: .default)
    }

    /// Tells CarPlay the next turns. It measures their card when they come, and what covers the map or takes its place makes
    /// it measure wrong: the card then stays without some of its words until the next turn. `again` has it measured once
    /// more, with the same turns: with new ones a new card would come in moving.
    private func guide(on base: CPMapTemplate, again: Bool = false) {
        guard let session, let trip = store.trip else { return }
        if trip.rerouting || trip.astray {
            let why = trip.rerouting ? "Buscando otra ruta" : "Fuera de la ruta"
            if why != shown.paused { session.pauseTrip(for: trip.rerouting ? .rerouting : .proceedToRoute, description: why) }
            shown.paused = why
            return
        }
        let route = trip.route, index = trip.progress?.step ?? 0, now = "\(route.id) \(index)"
        guard route.steps.indices.contains(index) else { return }
        if now != shown.turn || shown.paused != nil {
            shown.turn = now
            shown.paused = nil
            let step = route.steps[index], low = (map?.bounds.height ?? 0) < 300
            let after = route.steps.indices.contains(index + 1) && route.steps[index + 1].at - step.at < 500 ? route.steps[index + 1] : nil
            func lines(_ words: String) -> [String] { Self.lines(words, .systemFont(ofSize: 14, weight: .semibold), width: 134) }
            // On a low screen a tall card takes the place of the arrival: three lines of words, or two with the turn after
            // it, which has a small one for itself.
            let first = turn(step, in: trip, low: low) { lines($0).count <= (low && after != nil ? 2 : 3) }
            // On the others the arrow goes beside the words, and CarPlay leaves it the width that they do not take: for
            // some names, none. In lines of their own they leave it whole.
            first.attributedInstructionVariants = first.instructionVariants.map { NSAttributedString(string: lines($0).joined(separator: "\n")) }
            let second = after.map { turn($0, in: trip, low: low) { !low || Self.lines($0, .systemFont(ofSize: 12), width: 120).count == 1 } }
            session.upcomingManeuvers = [first] + [second].compactMap { $0 }
        } else if again {
            session.upcomingManeuvers = session.upcomingManeuvers
        }
        guard let progress = trip.progress else { return }
        if let turn = session.upcomingManeuvers.first { session.updateEstimates(estimates(to: route.steps[index], in: trip), for: turn) }
        base.update(CPTravelEstimates(distanceRemaining: Self.measure(progress.remaining), timeRemaining: progress.remainingTime), for: session.trip, with: .default)
    }

    /// How far from here a turn is.
    private func estimates(to step: Step, in trip: NavigationStore.Trip) -> CPTravelEstimates {
        let left = trip.progress?.remaining ?? trip.route.distance, time = trip.progress?.remainingTime ?? trip.route.time
        let metres = max(step.at - (trip.progress?.driven ?? 0), 0)
        return CPTravelEstimates(distanceRemaining: Self.measure(metres), timeRemaining: left > 0 ? time * metres / left : 0)
    }

    // MARK: Alerts

    private enum Message: Equatable { case notice(String, String), looking(Place), arrived(Place) }

    /// Tells over the map what there is to tell. CarPlay takes one alert at a time, and none while there is another, so
    /// each waits until the one before has gone.
    private func tell() {
        let notice = store.notice.flatMap { notice in notice.inCar.map { Message.notice(notice.title, $0) } }
        let now = notice ?? store.asking.map(Message.looking) ?? store.arrived.map(Message.arrived)
        guard now != shown.message else { return }
        shown.message = now
        let before = telling
        before?.cancel()
        telling = Task {
            await before?.value
            // Mostly Apple answers at once, and then there is nothing to wait for.
            if case .looking = now { try? await Task.sleep(for: .milliseconds(700)) }
            guard !Task.isCancelled, let base else { return }
            if base.currentNavigationAlert != nil {
                _ = try? await within(2, else: .offline) { await base.dismissNavigationAlert(animated: false) }
            }
            if !Task.isCancelled, let now { base.present(navigationAlert: alert(now), animated: true) }
        }
    }

    private func alert(_ message: Message) -> CPNavigationAlert {
        let title: String, detail: String, picture: String, button: String, seconds: TimeInterval
        switch message {
        case .notice(let words, let more): (title, detail, picture, button, seconds) = (words, more, "warning", "Listo", 0)
        case .looking(let place): (title, detail, picture, button, seconds) = ("Buscando la ruta", place.name, "route", "Cancelar", 0)
        case .arrived(let place): (title, detail, picture, button, seconds) = ("¡Llegaste!", place.name, "arrive", "Listo", 10)
        }
        // With zero it stays until what it tells is over.
        return CPNavigationAlert(titleVariants: [title], subtitleVariants: [detail], image: badge(picture),
                                 primaryAction: CPAlertAction(title: button, style: .default) { [weak self] _ in self?.heard(message) }, secondaryAction: nil, duration: seconds)
    }

    private func heard(_ message: Message) {
        switch message {
        case .notice: store.hush()
        case .looking: store.cancel()
        case .arrived: store.finish()
        }
    }

    private static func lines(_ words: String, _ font: UIFont, width: Double) -> [String] {
        Words.lines(words, width: width) { ($0 as NSString).size(withAttributes: [.font: font]).width }
    }

    private func turn(_ step: Step, in trip: NavigationStore.Trip, low: Bool, that fits: (String) -> Bool) -> CPManeuver {
        let turn = CPManeuver(), picture = TurnArt.tile(step, on: trip.route, side: 50, scale: scale)
        turn.instructionVariants = step.variants(that: fits)
        turn.dashboardInstructionVariants = step.variants()
        turn.notificationInstructionVariants = step.variants()
        turn.symbolImage = low ? TurnArt.tile(step, on: trip.route, side: 34, scale: scale) : picture
        turn.dashboardSymbolImage = picture
        turn.notificationSymbolImage = picture
        turn.cardBackgroundColor = Theme.navy
        // Without it CarPlay writes the words where the distance goes, and the distance then takes their place.
        turn.initialTravelEstimates = estimates(to: step, in: trip)
        return turn
    }

    /// Round, as it is said: "320 m", "1,2 km".
    private static func measure(_ metres: Double) -> Measurement<UnitLength> {
        let tens = (metres / 10).rounded() * 10
        if tens < 1000 { return Measurement(value: tens, unit: .meters) }
        return Measurement(value: metres < 9950 ? (metres / 100).rounded() / 10 : (metres / 1000).rounded(), unit: .kilometers)
    }

    // MARK: Places

    private func go(to place: Place) {
        closeLists()
        store.plan(to: place)
    }

    /// «Ir» with the cursor stuck to a place: «Mover» closes and the way there comes, as from the places.
    private func goToSnapped() {
        guard let place = map?.snapped else { return }
        base?.dismissPanningInterface(animated: true)
        go(to: place)
    }

    private func item(_ place: Place) -> CPListItem {
        let away = store.fix.map { Words.distance(Geometry.distance($0.coordinate, place.coordinate)) }
        let detail = [away ?? "", place.detail].filter { !$0.isEmpty }.joined(separator: " · ")
        let item = CPListItem(text: place.name, detailText: detail, image: badge(place.picture))
        item.userInfo = place
        item.handler = { [weak self] _, done in
            self?.go(to: place)
            done()
        }
        return item
    }

    func showPlaces() {
        let book = PlaceStore.shared.book
        let saved = ([book.home, book.work].compactMap { $0 } + book.marks.prefix(6)).map(Place.init)
        let near = Kind.allCases.map { kind in
            let item = CPListItem(text: kind.title, detailText: nil, image: badge(kind.rawValue))
            item.accessoryType = .disclosureIndicator
            item.handler = { [weak self] _, done in
                Task { [weak self] in // the row shows that it is looking until it is done
                    await self?.showNearby(kind)
                    done()
                }
            }
            return item
        }
        var sections = [CPListSection(items: near, header: "Cerca", sectionIndexTitle: nil)]
        // On the way, what is near matters most, and some screens show two rows.
        if !saved.isEmpty { sections.insert(CPListSection(items: saved.map(item), header: "Guardados", sectionIndexTitle: nil), at: store.trip == nil ? 0 : 1) }
        if !book.recents.isEmpty {
            sections.append(CPListSection(items: book.recents.prefix(8).map { item(Place($0)) }, header: "Últimos destinos", sectionIndexTitle: nil))
        }
        open(CPListTemplate(title: "Lugares", sections: sections), "the places")
    }

    private func showNearby(_ kind: Kind) async {
        let before = controller?.topTemplate
        var places: [Place] = [], why = "No hay nada cerca", more: String?
        do {
            places = try await PlaceSearch.nearby(kind, try await store.position())
        } catch {
            let failure = Failure(error)
            (why, more) = (failure.title, failure.inCar)
        }
        // Meanwhile the driver may have gone back to the map.
        if controller?.topTemplate === before { open(list(kind.title, of: places, or: why, more), "what is near") }
    }

    /// With its rows from the beginning: in a list that fills later the knob stays on the arrow that goes back, and the
    /// first press leaves.
    private func list(_ title: String, of places: [Place], or why: String, _ more: String? = nil) -> CPListTemplate {
        let list = CPListTemplate(title: title, sections: places.isEmpty ? [] : [CPListSection(items: places.prefix(12).map(item))])
        list.emptyViewTitleVariants = [why]
        if let more { list.emptyViewSubtitleVariants = [more] }
        return list
    }

    private func showSearch() {
        let search = CPSearchTemplate()
        search.delegate = self
        (found, nothing) = ([], "Escribe un lugar")
        open(search, "the search")
    }

    /// Opens a list by itself, for the pictures.
    func show(_ stage: String) {
        switch stage {
        case "places": showPlaces()
        case "fuel", "sea": Task { await showNearby(.fuel) }
        case "search": showSearch()
        case "snap":
            base?.showPanningInterface(animated: true)
            // «Mover» may change what the map leaves free, and that frames the car again: the cursor goes after it.
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(1.5))
                self?.map?.showDemoSnap()
            }
        default: break
        }
    }
}

extension CarScene: CPInterfaceControllerDelegate {
    func templateDidAppear(_ template: CPTemplate, animated: Bool) {
        guard template === base, let base, !leaving else { return }
        guide(on: base, again: true)
    }
}

extension CarScene: CPMapTemplateDelegate {
    func mapTemplate(_ mapTemplate: CPMapTemplate, selectedPreviewFor trip: CPTrip, using routeChoice: CPRouteChoice) {
        guard let index = routeChoice.userInfo as? Int, let offer = store.offer, offer.routes.indices.contains(index) else { return }
        store.select(index)
        let route = offer.routes[index]
        mapTemplate.update(CPTravelEstimates(distanceRemaining: Self.measure(route.distance), timeRemaining: route.time), for: trip, with: .default)
    }

    func mapTemplate(_ mapTemplate: CPMapTemplate, startedTrip trip: CPTrip, using routeChoice: CPRouteChoice) {
        if let index = routeChoice.userInfo as? Int { store.select(index) }
        store.start()
    }

    func mapTemplateDidCancelNavigation(_ mapTemplate: CPMapTemplate) { store.stop() }

    func mapTemplate(_ mapTemplate: CPMapTemplate, displayStyleFor maneuver: CPManeuver) -> CPManeuverDisplayStyle { .leadingSymbol }

    // With another app in front, the turn comes as a notification, and again when it is near.
    func mapTemplate(_ mapTemplate: CPMapTemplate, shouldShowNotificationFor maneuver: CPManeuver) -> Bool { true }

    func mapTemplate(_ mapTemplate: CPMapTemplate, shouldUpdateNotificationFor maneuver: CPManeuver, with travelEstimates: CPTravelEstimates) -> Bool {
        travelEstimates.distanceRemaining.converted(to: .meters).value <= 400
    }

    func mapTemplate(_ mapTemplate: CPMapTemplate, shouldShowNotificationFor navigationAlert: CPNavigationAlert) -> Bool {
        if case .looking = shown.message { return false }
        return true
    }

    func mapTemplate(_ mapTemplate: CPMapTemplate, didDismiss navigationAlert: CPNavigationAlert, dismissalContext: CPNavigationAlert.DismissalContext) {
        if dismissalContext == .timeout, case .arrived = shown.message { store.finish() }
    }

    // With the knob.
    func mapTemplateDidShowPanningInterface(_ mapTemplate: CPMapTemplate) {
        panning = true
        map?.browsing = true
        setButtons()
    }

    func mapTemplateDidDismissPanningInterface(_ mapTemplate: CPMapTemplate) {
        panning = false
        map?.browsing = false
        setButtons()
    }

    func mapTemplate(_ mapTemplate: CPMapTemplate, panWith direction: CPMapTemplate.PanDirection) {
        guard let map else { return }
        var move = CGVector.zero
        if direction.contains(.left) { move.dx -= map.bounds.width / 3 }
        if direction.contains(.right) { move.dx += map.bounds.width / 3 }
        if direction.contains(.up) { move.dy -= map.bounds.height / 3 }
        if direction.contains(.down) { move.dy += map.bounds.height / 3 }
        map.step(by: move)
    }

    // With a finger. CarPlay tells how far it went since the last time, whatever the word translation says.
    func mapTemplateDidBeginPanGesture(_ mapTemplate: CPMapTemplate) { map?.unsnap() }

    func mapTemplate(_ mapTemplate: CPMapTemplate, didUpdatePanGestureWithTranslation translation: CGPoint, velocity: CGPoint) {
        map?.pan(by: CGVector(dx: -translation.x, dy: -translation.y), animated: false)
    }

    func mapTemplate(_ mapTemplate: CPMapTemplate, didEndPanGestureWithVelocity velocity: CGPoint) { map?.snapHere() }

    // Two quick touches come as a zoom that did not begin, and without the place where they were.
    func mapTemplateDidBeginZoomGesture(_ mapTemplate: CPMapTemplate) { pinching = true }

    func mapTemplate(_ mapTemplate: CPMapTemplate, didEndZoomGestureWithVelocity velocity: CGFloat) { pinching = false }

    func mapTemplate(_ mapTemplate: CPMapTemplate, didUpdateZoomGestureWithCenter center: CGPoint, scale: CGFloat, velocity: CGFloat) {
        if !pinching { map?.zoom(by: 0.8) }
    }
}

extension CarScene: CPSearchTemplateDelegate {
    func searchTemplate(_ searchTemplate: CPSearchTemplate, updatedSearchText searchText: String, completionHandler: @escaping ([CPListItem]) -> Void) {
        looking?.cancel()
        looking = Task {
            try? await Task.sleep(for: .milliseconds(300))
            let words = searchText.trimmingCharacters(in: .whitespaces)
            var places: [Place] = [], why = "No encontré nada con ese nombre"
            if !Task.isCancelled, words.count > 1 {
                do { places = try await PlaceSearch.find(words, near: store.fix?.coordinate) } catch { why = Failure(error).title }
            }
            if !Task.isCancelled { (found, nothing) = (places, why) }
            completionHandler(places.prefix(12).map(item))
        }
    }

    func searchTemplate(_ searchTemplate: CPSearchTemplate, selectedResult item: CPListItem, completionHandler: @escaping () -> Void) {
        if let place = item.userInfo as? Place { go(to: place) }
        completionHandler()
    }

    func searchTemplateSearchButtonPressed(_ searchTemplate: CPSearchTemplate) {
        Task {
            await looking?.value // the answer to the last letters may still be on its way
            if controller?.topTemplate === searchTemplate { open(list("Resultados", of: found, or: nothing), "the results") }
        }
    }
}
