import CarPlay
import Combine
import MapKit
import RumboKit
import UIKit

/// The screen of the car: the map, and over it the cards and buttons that Apple draws.
@MainActor
final class CarScene: UIResponder, CPTemplateApplicationSceneDelegate {
    private var controller: CPInterfaceController?
    private var window: CPWindow?
    private var map: GameMapView?
    private var base: CPMapTemplate?
    private var trip: CPTrip?
    private var session: CPNavigationSession?
    private var subscriptions: Set<AnyCancellable> = []
    private var store: NavigationStore { .shared }

    private var shownTrip = "", shownTurn = -1, shownNotice: String?
    private var paused = false, panning = false
    private var dragged = CGPoint.zero
    private var looking: Task<Void, Never>?
    private var found: [Place] = []

    func templateApplicationScene(_ scene: CPTemplateApplicationScene, didConnect interfaceController: CPInterfaceController, to window: CPWindow) {
        controller = interfaceController
        self.window = window
        let map = GameMapView(.car), root = UIViewController()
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
        interfaceController.setRootTemplate(base, animated: false, completion: answer("the map"))

        store.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.refresh() }.store(in: &subscriptions)
        map.$following.removeDuplicates().dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in self?.setButtons() }.store(in: &subscriptions)
        Diagnostics.log("CAR connected, \(Int(window.bounds.width))x\(Int(window.bounds.height)) at \(window.screen.scale)x")
        refresh()
        Demo.shared.carReady(self)
    }

    func templateApplicationScene(_ scene: CPTemplateApplicationScene, didDisconnect interfaceController: CPInterfaceController, from window: CPWindow) {
        subscriptions = []
        looking?.cancel()
        session?.cancelTrip() // the trip goes on, on the iPhone
        session = nil
        trip = nil
        map?.removeFromSuperview()
        map = nil
        base = nil
        self.window = nil
        controller = nil
        Diagnostics.log("CAR disconnected")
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

    private func icon(_ name: String, _ side: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { _ in
            MarkerArt.stamp(Theme.icon(name), at: CGPoint(x: side / 2, y: side / 2), side: side, colour: .white)
        }.withRenderingMode(.alwaysTemplate)
    }

    private func setButtons() {
        guard let base, let map else { return }
        if panning {
            base.leadingNavigationBarButtons = [CPBarButton(title: "Listo") { [weak self] _ in self?.base?.dismissPanningInterface(animated: true) }]
            base.trailingNavigationBarButtons = []
            return
        }
        let search = CPBarButton(title: "Buscar") { [weak self] _ in self?.showSearch() }
        base.trailingNavigationBarButtons = [search]
        base.leadingNavigationBarButtons = session == nil
            ? [CPBarButton(title: "Lugares") { [weak self] _ in self?.showPlaces() }]
            : [CPBarButton(title: "Terminar") { _ in NavigationStore.shared.stop() }]

        func button(_ name: String, _ action: @escaping (CarScene) -> Void) -> CPMapButton {
            let button = CPMapButton { [weak self] _ in if let self { action(self) } }
            button.image = icon(name, 24)
            return button
        }
        // The first one moves the map; once it has been moved, it goes back to the car.
        let place = map.following ? button("pan") { $0.base?.showPanningInterface(animated: true) } : button("me") { $0.map?.recenter() }
        base.mapButtons = [place, button("add") { $0.map?.zoom(by: 0.8) }, button("minus") { $0.map?.zoom(by: -0.8) },
                           button(store.muted ? "mute" : "voice") { $0.store.toggleVoice(); $0.setButtons() }]
    }

    // MARK: What the trip does

    private func refresh() {
        guard let base else { return }
        let now = "\(store.phase) \(store.routes.map(\.id))"
        if now != shownTrip {
            shownTrip = now
            switch store.phase {
            case .choosing:
                end(arrived: false)
                showRoutes()
            case .driving:
                begin()
            case .arrived:
                end(arrived: true)
                say("¡Llegaste!", store.destination?.name ?? "", "arrive") { NavigationStore.shared.finish() }
            case .idle, .planning:
                base.hideTripPreviews()
                end(arrived: false)
            }
        }
        if store.phase == .driving { guide() }
        if store.notice != shownNotice {
            shownNotice = store.notice
            if let notice = store.notice { say(notice, "", "warning") {} }
        }
    }

    private func say(_ title: String, _ detail: String, _ picture: String, then: @escaping () -> Void) {
        guard let base else { return }
        let ok = CPAlertAction(title: "Listo", style: .default) { [weak self] _ in
            then()
            self?.base?.dismissNavigationAlert(animated: true) { _ in }
        }
        let alert = CPNavigationAlert(titleVariants: [title], subtitleVariants: detail.isEmpty ? [] : [detail], image: MarkerArt.badge(picture),
                                      primaryAction: ok, secondaryAction: nil, duration: 9)
        base.dismissNavigationAlert(animated: false) { _ in }
        base.present(navigationAlert: alert, animated: true)
    }

    private func makeTrip() -> CPTrip {
        func item(_ place: Coordinate, _ name: String) -> MKMapItem {
            let item = MKMapItem(placemark: MKPlacemark(coordinate: place.location))
            item.name = name
            return item
        }
        let start = store.route?.line.first ?? Demo.beginning
        let choices = store.routes.enumerated().map { index, route in
            let road = route.name.isEmpty ? Words.distance(route.distance) : "Por \(Words.withArticle(route.name))"
            let more = [Words.distance(route.distance)] + (route.hasTolls ? ["con peajes"] : []) + (index == 0 && store.routes.count > 1 ? ["la más rápida"] : [])
            let choice = CPRouteChoice(summaryVariants: [road], additionalInformationVariants: [more.joined(separator: ", "), Words.distance(route.distance)],
                                       selectionSummaryVariants: [Words.time(route.time)])
            choice.userInfo = index
            return choice
        }
        let trip = CPTrip(origin: item(start, "Aquí"), destination: item(store.destination?.coordinate ?? start, store.destination?.name ?? ""), routeChoices: choices)
        return trip
    }

    private func showRoutes() {
        guard let base, let route = store.route else { return }
        let trip = makeTrip()
        self.trip = trip
        closeLists()
        base.showRouteChoicesPreview(for: trip, textConfiguration: CPTripPreviewTextConfiguration(startButtonTitle: "Ir", additionalRoutesButtonTitle: "Más rutas", overviewButtonTitle: "Ver ruta"))
        base.update(CPTravelEstimates(distanceRemaining: Self.measure(route.distance), timeRemaining: route.time), for: trip, with: .default)
    }

    private func begin() {
        guard let base else { return }
        base.hideTripPreviews()
        shownTurn = -1
        guard session == nil else { return }
        let trip = trip ?? makeTrip()
        self.trip = trip
        session = base.startNavigationSession(for: trip)
        setButtons()
    }

    private func end(arrived: Bool) {
        paused = false
        guard let session else { return }
        if arrived { session.finishTrip() } else { session.cancelTrip() }
        self.session = nil
        trip = nil
        setButtons()
    }

    private func guide() {
        guard let session, let base, let trip, let route = store.route, let progress = store.progress else { return }
        if store.rerouting {
            if !paused { session.pauseTrip(for: .rerouting, description: "Buscando otra ruta") }
            paused = true
            return
        }
        guard let index = progress.step, route.steps.indices.contains(index) else { return }
        if index != shownTurn || paused {
            paused = false
            shownTurn = index
            let next = route.steps.indices.contains(index + 1) && route.steps[index + 1].at - route.steps[index].at < 500 ? [route.steps[index + 1]] : []
            session.upcomingManeuvers = ([route.steps[index]] + next).map { turn($0, on: route) }
        }
        if let turn = session.upcomingManeuvers.first {
            let time = progress.remaining > 0 ? progress.remainingTime * progress.toStep / progress.remaining : 0
            session.updateEstimates(CPTravelEstimates(distanceRemaining: Self.measure(progress.toStep), timeRemaining: time), for: turn)
        }
        base.update(CPTravelEstimates(distanceRemaining: Self.measure(progress.remaining), timeRemaining: progress.remainingTime), for: trip, with: .default)
    }

    private func turn(_ step: Step, on route: Route) -> CPManeuver {
        let turn = CPManeuver(), picture = TurnArt.tile(step, on: route, side: 50)
        turn.instructionVariants = step.variants
        turn.dashboardInstructionVariants = step.variants
        turn.notificationInstructionVariants = step.variants
        turn.symbolImage = picture
        turn.dashboardSymbolImage = picture
        turn.notificationSymbolImage = picture
        turn.cardBackgroundColor = Theme.navy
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

    private func item(_ place: Place) -> CPListItem {
        let away = store.fix.map { Words.distance(Geometry.distance($0.coordinate, place.coordinate)) }
        let detail = [away ?? "", place.detail].filter { !$0.isEmpty }.joined(separator: " · ")
        let item = CPListItem(text: place.name, detailText: detail, image: MarkerArt.badge(place.picture))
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
            let item = CPListItem(text: kind.title, detailText: nil, image: MarkerArt.badge(kind.rawValue))
            item.accessoryType = .disclosureIndicator
            item.handler = { [weak self] _, done in
                self?.showNearby(kind)
                done()
            }
            return item
        }
        var sections: [CPListSection] = []
        if !saved.isEmpty { sections.append(CPListSection(items: saved.map(item), header: "Guardados", sectionIndexTitle: nil)) }
        sections.append(CPListSection(items: near, header: "Cerca", sectionIndexTitle: nil))
        if !book.recents.isEmpty {
            sections.append(CPListSection(items: book.recents.prefix(8).map { item(Place($0)) }, header: "Últimos destinos", sectionIndexTitle: nil))
        }
        open(CPListTemplate(title: "Lugares", sections: sections), "the places")
    }

    private func showNearby(_ kind: Kind) {
        let list = CPListTemplate(title: kind.title, sections: [])
        list.emptyViewTitleVariants = ["Buscando"]
        open(list, "what is near")
        guard let here = store.fix?.coordinate else { return list.emptyViewTitleVariants = ["Todavía no sé dónde estás"] }
        Task {
            let places = try? await PlaceSearch.nearby(kind, here)
            list.emptyViewTitleVariants = [places == nil ? "Sin conexión para buscar" : "No hay nada cerca"]
            list.updateSections(places?.isEmpty == false ? [CPListSection(items: places!.prefix(12).map(item))] : [])
        }
    }

    private func showSearch() {
        let search = CPSearchTemplate()
        search.delegate = self
        found = []
        open(search, "the search")
    }

    /// Opens a list by itself, for the pictures.
    func show(_ stage: String) {
        if stage == "places" { showPlaces() }
    }
}

extension CarScene: CPMapTemplateDelegate {
    func mapTemplate(_ mapTemplate: CPMapTemplate, selectedPreviewFor trip: CPTrip, using routeChoice: CPRouteChoice) {
        guard let index = routeChoice.userInfo as? Int else { return }
        store.select(index)
        if store.routes.indices.contains(index) {
            let route = store.routes[index]
            mapTemplate.update(CPTravelEstimates(distanceRemaining: Self.measure(route.distance), timeRemaining: route.time), for: trip, with: .default)
        }
    }

    func mapTemplate(_ mapTemplate: CPMapTemplate, startedTrip trip: CPTrip, using routeChoice: CPRouteChoice) {
        if let index = routeChoice.userInfo as? Int { store.select(index) }
        self.trip = trip
        store.start()
    }

    func mapTemplateDidCancelNavigation(_ mapTemplate: CPMapTemplate) { store.stop() }

    func mapTemplate(_ mapTemplate: CPMapTemplate, displayStyleFor maneuver: CPManeuver) -> CPManeuverDisplayStyle { .leadingSymbol }

    // With the knob.
    func mapTemplateDidShowPanningInterface(_ mapTemplate: CPMapTemplate) {
        panning = true
        setButtons()
    }

    func mapTemplateDidDismissPanningInterface(_ mapTemplate: CPMapTemplate) {
        panning = false
        setButtons()
    }

    func mapTemplate(_ mapTemplate: CPMapTemplate, panWith direction: CPMapTemplate.PanDirection) {
        guard let map else { return }
        var move = CGVector.zero
        if direction.contains(.left) { move.dx -= map.bounds.width / 3 }
        if direction.contains(.right) { move.dx += map.bounds.width / 3 }
        if direction.contains(.up) { move.dy -= map.bounds.height / 3 }
        if direction.contains(.down) { move.dy += map.bounds.height / 3 }
        map.pan(by: move, animated: true)
    }

    // With a finger.
    func mapTemplateDidBeginPanGesture(_ mapTemplate: CPMapTemplate) { dragged = .zero }

    func mapTemplate(_ mapTemplate: CPMapTemplate, didUpdatePanGestureWithTranslation translation: CGPoint, velocity: CGPoint) {
        map?.pan(by: CGVector(dx: dragged.x - translation.x, dy: dragged.y - translation.y), animated: false)
        dragged = translation
    }
}

extension CarScene: CPSearchTemplateDelegate {
    func searchTemplate(_ searchTemplate: CPSearchTemplate, updatedSearchText searchText: String, completionHandler: @escaping ([CPListItem]) -> Void) {
        looking?.cancel()
        looking = Task {
            try? await Task.sleep(for: .milliseconds(300))
            let words = searchText.trimmingCharacters(in: .whitespaces)
            if !Task.isCancelled, words.count > 1 { found = (try? await PlaceSearch.find(words, near: store.fix?.coordinate)) ?? [] }
            completionHandler(words.count > 1 ? found.prefix(12).map(item) : [])
        }
    }

    func searchTemplate(_ searchTemplate: CPSearchTemplate, selectedResult item: CPListItem, completionHandler: @escaping () -> Void) {
        if let place = item.userInfo as? Place { go(to: place) }
        completionHandler()
    }

    func searchTemplateSearchButtonPressed(_ searchTemplate: CPSearchTemplate) {
        let list = CPListTemplate(title: "Resultados", sections: [CPListSection(items: found.prefix(12).map(item))])
        list.emptyViewTitleVariants = ["No encontré nada con ese nombre"]
        open(list, "the results")
    }
}
