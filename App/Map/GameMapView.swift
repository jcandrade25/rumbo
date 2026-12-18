import Combine
import MapLibre
import RumboKit
import UIKit

/// The map, for the iPhone and for the car. By itself it follows the car, shows the routes when there are some to choose
/// from and everything that was looked for, and it gives way when somebody moves it by hand.
@MainActor
final class GameMapView: UIView, ObservableObject {
    enum Screen { case phone, car }

    /// The app moves the camera. False once somebody moves it by hand.
    @Published private(set) var following = true
    /// The street the car is on, or the one under the cursor.
    @Published private(set) var street = ""
    /// Seen from straight above.
    @Published var flat = false { didSet { changeScene() } }
    /// The whole route, during a trip.
    @Published var overview = false { didSet { changeScene() } }
    /// Places looked for around here.
    var found: [Place] = [] { didSet { drawMarks(); changeScene() } }
    /// The place with its card open.
    var picked: Place? { didSet { drawMarks(); changeScene() } }
    var onPlace: (Place) -> Void = { _ in }
    var onRoute: (Int) -> Void = { _ in }
    /// What is under the cursor while it is stuck to it.
    @Published private(set) var snapped: Place?
    /// Which one it is, to know when it changes.
    private(set) var snappedKey: String?
    /// «Mover» is open in the car: the cursor is out. Closing it lets go of what it was stuck to.
    var browsing = false {
        didSet {
            if !browsing { unsnap() }
            placeCar()
            wake()
        }
    }
    /// Whether the screen it is on looks light or dark.
    var screenStyle = UIUserInterfaceStyle.dark { didSet { refreshLook() } }

    /// Where the camera is: the place it looks at falls in the middle of what the insets leave free.
    private struct Shot: Equatable {
        var center = Coordinate(4.6, -74.1), zoom = 5.0, pitch = 0.0, heading = 0.0, insets = UIEdgeInsets.zero

        func mixed(with b: Shot, _ t: Double) -> Shot {
            func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * t }
            return Shot(center: Coordinate(mix(center.latitude, b.center.latitude), mix(center.longitude, b.center.longitude)), zoom: mix(zoom, b.zoom),
                        pitch: mix(pitch, b.pitch), heading: heading + Geometry.angle(from: heading, to: b.heading) * t,
                        insets: UIEdgeInsets(top: mix(insets.top, b.insets.top), left: mix(insets.left, b.insets.left),
                                             bottom: mix(insets.bottom, b.insets.bottom), right: mix(insets.right, b.insets.right)))
        }
    }

    private let screen: Screen
    /// The scene of the car: its window does not know it.
    private weak var home: UIScene?
    private let map: MLNMapView
    private let car = UIImageView(image: MarkerArt.car), cursor = UIImageView(image: MarkerArt.cursor)
    /// What the cursor is stuck to, next to it.
    private let label: SnapLabel
    /// The map is going by itself to what the cursor sticks to: that is not somebody moving it.
    private var gliding = false
    private var showedDemo = false
    private var store: NavigationStore { .shared }
    private var glide = Glide()
    private var dark: Bool
    private var shot = Shot()
    /// A change of scene under way.
    private var from: Shot?, began = 0.0
    /// The shot of a scene that does not follow the car: routes, results, a place.
    private var still: Shot?
    private var scene = ""
    /// What the zoom buttons added.
    private var nudge = 0.0
    /// The map turns with the car, once it has moved.
    private var turns = false
    private var link: CADisplayLink?
    private var awake = false
    private var lastFix: Fix?, lastTick = 0.0, lastLine = 0.0, lastStreet = 0.0, quiet = 0
    private var streetPlace: Coordinate?
    private var laidOut = CGSize.zero
    /// The first time the map goes straight to its place.
    private var placed = false
    private var comeBack: Task<Void, Never>?
    private var subscriptions: Set<AnyCancellable> = [], sceneSubscriptions: Set<AnyCancellable> = []

    init(_ screen: Screen, in home: UIScene? = nil) {
        self.screen = screen
        self.home = home
        dark = Preferences.isDark(screen: .dark)
        let frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        map = MLNMapView(frame: frame, styleJSON: GameMapView.style(dark: dark))
        label = SnapLabel()
        super.init(frame: frame)
        map.delegate = self
        map.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        map.automaticallyAdjustsContentInset = false
        map.logoView.isHidden = true
        map.compassView.isHidden = true
        map.attributionButton.isHidden = true // the credits are always on the map of the iPhone and in Ajustes
        map.isHapticFeedbackEnabled = false
        map.maximumPitch = 62
        map.minimumZoomLevel = 3
        map.maximumZoomLevel = 19
        map.isUserInteractionEnabled = screen == .phone
        map.backgroundColor = dark ? Theme.night : Theme.day
        backgroundColor = map.backgroundColor
        addSubview(map)
        for view in [cursor, car] {
            view.isUserInteractionEnabled = false
            view.isHidden = true
            addSubview(view)
        }
        label.isHidden = true
        label.onTap = { [weak self] in
            if let self, let place = self.snapped { self.onPlace(place) }
        }
        addSubview(label)
        if screen == .phone { addTouches() }
        store.objectWillChange.merge(with: PlaceStore.shared.objectWillChange).receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refresh() }.store(in: &subscriptions)
        NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification).receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshLook() }.store(in: &subscriptions)
        // The first style is ready before there is a delegate to tell.
        if let style = map.style { mapView(map, didFinishLoading: style) }
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("not used") }

    // MARK: Look

    private static func style(dark: Bool) -> String {
        guard let file = Theme.file(dark ? "night.json" : "day.json"), let text = try? String(contentsOf: file, encoding: .utf8) else {
            return #"{"version": 8, "sources": {}, "layers": []}"#
        }
        let letters = Theme.file("glyphs")?.absoluteString ?? ""
        return text.replacingOccurrences(of: "{glyphs}/", with: letters.hasSuffix("/") ? letters : letters + "/")
    }

    private func refreshLook() {
        let dark = Preferences.isDark(screen: screenStyle)
        guard dark != self.dark else { return }
        self.dark = dark
        map.styleJSON = Self.style(dark: dark)
        map.backgroundColor = dark ? Theme.night : Theme.day
        backgroundColor = map.backgroundColor
        wake()
    }

    // MARK: On the screen or not

    override func didMoveToWindow() {
        super.didMoveToWindow()
        sceneSubscriptions = []
        link?.invalidate()
        link = nil
        guard let window, let scene = home ?? window.windowScene else { return setAwake(false) }
        link = window.screen.displayLink(withTarget: self, selector: #selector(tick))
        link?.add(to: .main, forMode: .common)
        let center = NotificationCenter.default
        center.publisher(for: UIScene.willEnterForegroundNotification, object: scene).sink { [weak self] _ in self?.setAwake(true) }.store(in: &sceneSubscriptions)
        center.publisher(for: UIScene.didEnterBackgroundNotification, object: scene).sink { [weak self] _ in self?.setAwake(false) }.store(in: &sceneSubscriptions)
        if screen == .phone, let phone = window.windowScene {
            // The window is always dark, for the panels and the clock: the scene still says what the iPhone looks like.
            window.overrideUserInterfaceStyle = .dark
            screenStyle = phone.traitCollection.userInterfaceStyle
            phone.registerForTraitChanges([UITraitUserInterfaceStyle.self]) { [weak self] (scene: UIWindowScene, _: UITraitCollection) in
                self?.screenStyle = scene.traitCollection.userInterfaceStyle
            }
        }
        // CarPlay also starts the app behind another one, and then its scene is not even in the background yet.
        setAwake([.foregroundActive, .foregroundInactive].contains(scene.activationState))
    }

    private func setAwake(_ on: Bool) {
        if on != awake { Diagnostics.log("MAP \(screen) \(on ? "awake" : "asleep")") }
        awake = on
        store.watch(self, on)
        if on {
            map.isHidden = false
            refresh()
            wake()
        } else {
            link?.isPaused = true
            // A trip goes on with the iPhone locked: its map is put away, after the picture that iOS takes of the screen.
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                guard let self, !self.awake else { return }
                self.map.isHidden = true
            }
        }
    }

    private func wake() {
        quiet = 0
        if awake { link?.isPaused = false }
    }

    // MARK: Scenes

    private var driving: Bool { store.phase == .driving }
    private var idle: Bool { store.phase == .idle }

    /// Takes what changed in the trip.
    private func refresh() {
        guard awake else { return }
        // A poor position would take the car off its street.
        if let fix = store.fix, fix != lastFix, !(driving && store.progress?.status == .unclear) {
            lastFix = fix
            let driven = driving ? store.progress.flatMap { $0.status == .onRoute ? $0.driven : nil } : nil
            glide.update(fix, on: driven == nil ? nil : store.route, driven: driven)
            if fix.speed > 3 { turns = true }
        }
        let now = "\(store.phase) \(store.routes.map(\.id)) \(store.selected) \(store.destination?.id.uuidString ?? "")"
        if now != scene {
            let before = scene
            scene = now
            if !driving, overview { overview = false } // it tells SwiftUI even when nothing changes
            if driving { turns = true }
            // Choosing another route only paints it.
            if !(before.hasPrefix("choosing") && store.phase == .choosing) { changeScene() }
            drawRoutes()
        }
        drawMarks()
        wake()
    }

    private func changeScene() {
        comeBack?.cancel()
        from = current
        began = Date.timeIntervalSinceReferenceDate
        if !following { following = true }
        frameStill()
        wake()
    }

    /// Follows the car again.
    func recenter() {
        nudge = 0
        turns = driving || (store.fix?.speed ?? 0) > 3
        changeScene()
    }

    private func letGo() {
        guard following else { return }
        from = nil
        following = false
        wake()
    }

    /// During a trip the map goes back to the car by itself.
    private func comeBackLater() {
        comeBack?.cancel()
        guard !following, driving else { return }
        comeBack = Task { [weak self] in
            try? await Task.sleep(for: .seconds(12))
            if !Task.isCancelled { self?.recenter() }
        }
    }

    /// What the panels leave free.
    private var free: UIEdgeInsets {
        if screen == .car {
            return UIEdgeInsets(top: safeAreaInsets.top + 8, left: safeAreaInsets.left + 8, bottom: safeAreaInsets.bottom + 8, right: safeAreaInsets.right + 8)
        }
        switch store.phase {
        case .choosing: return UIEdgeInsets(top: 170, left: 44, bottom: 330, right: 44)
        case .driving: return UIEdgeInsets(top: 230, left: 50, bottom: 160, right: 76)
        default:
            if picked != nil { return UIEdgeInsets(top: 130, left: 64, bottom: 190, right: 0) }
            return found.isEmpty ? .zero : UIEdgeInsets(top: 160, left: 90, bottom: 190, right: 40)
        }
    }

    private func frameStill() {
        still = nil
        var places: [Coordinate] = []
        switch store.phase {
        case .choosing: places = store.routes.flatMap(\.line) + (store.destination.map { [$0.coordinate] } ?? [])
        case .driving where overview: places = store.route?.rest(from: store.progress?.driven ?? 0) ?? []
        case .idle:
            if let picked {
                still = Shot(center: picked.coordinate, zoom: 16, pitch: flat ? 0 : 48, heading: 0, insets: free)
                return
            }
            if !found.isEmpty { places = found.prefix(8).map(\.coordinate) + (store.fix.map { [$0.coordinate] } ?? []) }
        default: break
        }
        guard !places.isEmpty else { return }
        var insets = free
        if screen == .car { // half of the destination's mark has to fit between the end of the route and the edge
            insets = UIEdgeInsets(top: insets.top + 18, left: insets.left + 18, bottom: insets.bottom + 18, right: insets.right + 18)
        }
        let space = bounds.inset(by: insets)
        guard let view = Geometry.overview(of: places, width: space.width, height: space.height) else { return }
        still = Shot(center: view.center, zoom: view.zoom, insets: insets)
    }

    /// Where the camera has to be at this moment.
    private func goal() -> Shot? {
        if let still { return still }
        guard let pose = glide.pose else { return nil }
        if driving || store.phase == .arrived {
            var insets = free
            if screen == .phone { insets = .zero }
            // The car low on the screen: what matters is ahead.
            insets.top = max(insets.top, bounds.height * (flat ? 0.2 : 0.42))
            let zoom = DrivingCamera.zoom(speed: store.fix?.speed ?? 0, toTurn: store.progress?.toStep, nudge: nudge, wider: screen == .car ? 1.2 : 0.7)
            return Shot(center: pose.coordinate, zoom: zoom, pitch: flat ? 0 : DrivingCamera.pitch, heading: pose.bearing, insets: insets)
        }
        return around(pose.coordinate, heading: turns ? pose.bearing : 0)
    }

    /// The map of a place, when there is no trip.
    private func around(_ center: Coordinate, heading: Double = 0) -> Shot {
        Shot(center: center, zoom: (screen == .car ? 14.8 : 15.2) + nudge, pitch: flat ? 0 : 48, heading: heading, insets: screen == .car ? free : .zero)
    }

    /// Where the camera is, also after being moved by hand.
    private var current: Shot {
        guard !following else { return shot }
        var now = shot
        now.center = Coordinate(map.convert(middle, toCoordinateFrom: self))
        now.zoom = map.zoomLevel
        now.pitch = map.camera.pitch
        now.heading = map.direction
        return now
    }

    /// The point of the screen the camera looks at.
    private var middle: CGPoint {
        let space = bounds.inset(by: shot.insets)
        return CGPoint(x: space.midX, y: space.midY)
    }

    /// The place under the cursor.
    var aim: Coordinate { Coordinate(map.convert(middle, toCoordinateFrom: self)) }

    private func place(_ shot: Shot) {
        self.shot = shot
        let altitude = MLNAltitudeForZoomLevel(shot.zoom, shot.pitch, shot.center.latitude, map.bounds.size)
        let camera = MLNMapCamera(lookingAtCenter: shot.center.location, altitude: altitude, pitch: shot.pitch, heading: shot.heading)
        map.setCamera(camera, withDuration: 0, animationTimingFunction: nil, edgePadding: shot.insets, completionHandler: nil)
    }

    // MARK: Every frame

    @objc private func tick(_ link: CADisplayLink) {
        let now = Date.timeIntervalSinceReferenceDate, dt = min(max(now - lastTick, 0), 0.1), before = glide.pose
        lastTick = now
        glide.frame(at: now)
        link.preferredFrameRateRange = from == nil ? CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30) : CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        if driving, now - lastLine > 0.25 {
            lastLine = now
            if glide.pose != before { drawRoutes() }
        }
        if following, bounds.width > 0, var next = goal() {
            if !placed {
                placed = true
                from = nil
            } else if let from {
                let t = min((now - began) / 0.9, 1)
                next = from.mixed(with: next, t * t * (3 - 2 * t))
                if t >= 1 { self.from = nil }
            } else {
                // Within a scene the zoom changes little by little.
                next.zoom = shot.zoom + (next.zoom - shot.zoom) * min(1, dt * 1.2)
                if abs(next.zoom - shot.zoom) < 0.0005 { next.zoom = shot.zoom }
            }
            if next != shot { place(next) }
        }
        placeCar()
        if now - lastStreet > 1.5 {
            lastStreet = now
            readStreet()
        }
        // Nothing moves: no need to keep looking.
        quiet = glide.pose == before && from == nil ? quiet + 1 : 0
        if quiet > 90 { link.isPaused = true }
    }

    private func placeCar() {
        let shown = aiming
        cursor.isHidden = !shown
        cursor.center = middle
        label.isHidden = !shown || snapped == nil
        if !label.isHidden {
            // On the phone, to the right of the cursor and on its height. In the car, below and to the right, out of the
            // arrows CarPlay draws in the middle of each side while the knob moves the map. As wide as there is room: a long
            // name takes a second line. Big letters only on a car wide in points: on one of 800 x 480 pixels at two to a
            // point, the phone's are already twice as big on the glass.
            let inCar = screen == .car
            let gap = inCar ? CGFloat(Snap.carLabelGap(height: Double(bounds.height))) : 24
            label.large = inCar && bounds.width >= 600
            label.fit(room: CGFloat(Snap.labelRoom(cursor: Double(middle.x), gap: Double(gap), edge: Double(bounds.width - safeAreaInsets.right))))
            let top = inCar ? middle.y + gap : middle.y - label.bounds.height / 2
            label.frame.origin = CGPoint(x: (middle.x + gap).rounded(), y: top.rounded())
        }
        guard let pose = glide.pose, map.style != nil else { return car.isHidden = true }
        let point = map.convert(pose.coordinate.location, toPointTo: self)
        car.isHidden = !bounds.insetBy(dx: -40, dy: -40).contains(point)
        car.center = point
        let size = driving ? (screen == .car ? 1.15 : 1.35) : 1
        car.transform = CGAffineTransform(rotationAngle: (pose.bearing - map.direction) * .pi / 180).scaledBy(x: size, y: size)
        car.alpha = (store.fix?.accuracy ?? 0) > 150 ? 0.5 : 1
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != laidOut else { return }
        laidOut = bounds.size
        // Until there is a position: where iOS last knew the iPhone to be, or the country.
        if !placed { place(store.location.last.map { around($0) } ?? Shot()) }
        changeScene()
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        if screen == .car { changeScene() }
    }

    // MARK: Moved by hand

    func zoom(by steps: Double) {
        if following, still == nil, glide.pose != nil {
            nudge = min(max(nudge + steps, -4), 2)
            wake()
        } else {
            letGo()
            map.setZoomLevel(map.zoomLevel + steps, animated: true)
            comeBackLater()
        }
    }

    /// Moves the map by some points of the screen.
    func pan(by move: CGVector, animated: Bool) {
        letGo()
        let target = CGPoint(x: bounds.midX + move.dx, y: bounds.midY + move.dy)
        map.setCenter(map.convert(target, toCoordinateFrom: self), animated: animated)
        comeBackLater()
    }

    private func addTouches() {
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        for other in map.gestureRecognizers ?? [] where other is UITapGestureRecognizer { tap.require(toFail: other) }
        map.addGestureRecognizer(tap)
        map.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(pressed)))
    }

    @objc private func tapped(_ tap: UITapGestureRecognizer) {
        let point = tap.location(in: map), area = CGRect(x: point.x - 14, y: point.y - 12, width: 28, height: 26)
        if store.phase == .choosing {
            let line = map.visibleFeatures(in: area, styleLayerIdentifiers: ["others", "others-edge"]).first
            if let index = line?.attribute(forKey: "index") as? Int { onRoute(index) }
            return
        }
        guard idle else { return }
        // The box lets the map's fingers through, so its touch comes here.
        if let snapped, !label.isHidden, label.frame.contains(tap.location(in: self)) { return onPlace(snapped) }
        if let mark = map.visibleFeatures(in: area, styleLayerIdentifiers: ["marks"]).first, let id = mark.attribute(forKey: "id") as? String,
           let place = marks.first(where: { $0.id.uuidString == id }) {
            return onPlace(place)
        }
        for feature in map.visibleFeatures(in: area, styleLayerIdentifiers: ["places", "dots"]) {
            guard let name = Self.name(of: feature) else { continue }
            return onPlace(Place(name: name, tileClass: feature.attribute(forKey: "class") as? String ?? "", coordinate: Coordinate(feature.coordinate)))
        }
    }

    @objc private func pressed(_ press: UILongPressGestureRecognizer) {
        guard press.state == .began, idle else { return }
        onPlace(spot(at: Coordinate(map.convert(press.location(in: map), toCoordinateFrom: map))))
    }

    /// A point of the map with no place in it, named after its street.
    func spot(at place: Coordinate) -> Place {
        let street = road(near: place)
        return Place(name: street.isEmpty ? "Punto en el mapa" : street, detail: "Punto en el mapa", coordinate: place, picture: "mark")
    }

    // MARK: The cursor sticks to what it stops near

    /// Something the cursor can stick to, and what the box says of it.
    private struct Catch { var candidate: SnapCandidate, place: Place, label: PlaceLabel }

    /// The cursor is on the screen: with no trip and nothing framed, on the iPhone, and in the car while «Mover» is open.
    private var aiming: Bool { idle && still == nil && (screen == .phone || browsing) }

    /// Sticks the cursor to what is near it, if there is something: when a hand lets go of the map.
    func snapHere(reach: Double = Snap.phoneReach) {
        guard aiming, let near = nearest(around: middle, reach: reach) else { return unsnap() }
        hold(near)
    }

    /// The cursor lets go of what it was stuck to.
    func unsnap() {
        guard snappedKey != nil else { return }
        snapped = nil
        snappedKey = nil
        cursor.image = MarkerArt.cursor
        label.isHidden = true
    }

    /// A step of the knob: the map moves `move`, or to the nearest icon within half of it, so that none is left hidden
    /// between two steps. The one it was stuck to does not count.
    func step(by move: CGVector) {
        let target = CGPoint(x: middle.x + move.dx, y: middle.y + move.dy)
        if aiming, let near = nearest(around: target, reach: Double(hypot(move.dx, move.dy)) / 2, leaving: snappedKey) {
            hold(near)
        } else {
            unsnap()
            gliding = true
            pan(by: move, animated: true)
        }
    }

    /// The pictures: the cursor next to the mark of the Popa, and then it sticks to it.
    func showDemoSnap() {
        letGo()
        place(around(Demo.snapNear))
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.snapHere() }
    }

    /// Takes the map to what the cursor sticks to, right under it, and says what it is.
    private func hold(_ near: Catch) {
        letGo()
        let spot = map.convert(near.place.coordinate.location, toPointTo: self)
        if hypot(spot.x - middle.x, spot.y - middle.y) >= 0.5 { // a step of the knob looks around another point
            gliding = true
            // The insets of the cursor's shot: what it sticks to ends in the middle of them, where the cursor is.
            let camera = map.camera
            camera.centerCoordinate = near.place.coordinate.location
            map.setCamera(camera, withDuration: 0.3, animationTimingFunction: CAMediaTimingFunction(name: .easeOut), edgePadding: shot.insets, completionHandler: nil)
            comeBackLater()
        }
        snapped = near.place
        snappedKey = near.candidate.key
        cursor.image = MarkerArt.cursorHeld
        label.show(near.label)
        placeCar()
        Diagnostics.log("SNAP \(screen) \(near.candidate.layer)")
    }

    /// What there is to stick to around a point of the screen: ours before the map's icons, and those before its dots,
    /// the nearest of each. What has no words for the box does not count.
    private func nearest(around point: CGPoint, reach: Double, leaving: String? = nil) -> Catch? {
        let side = CGFloat(reach)
        let area = convert(CGRect(x: point.x - side, y: point.y - side, width: 2 * side, height: 2 * side), to: map)
        var all: [Catch] = []
        func add(_ key: String, _ layer: SnapLayer, _ place: Place, _ label: PlaceLabel?) {
            guard let label else { return }
            let spot = map.convert(place.coordinate.location, toPointTo: self)
            all.append(Catch(candidate: SnapCandidate(key: key, layer: layer, dx: Double(spot.x - point.x), dy: Double(spot.y - point.y)), place: place, label: label))
        }
        let ours = marks
        for feature in map.visibleFeatures(in: area, styleLayerIdentifiers: ["marks"]) {
            guard let id = feature.attribute(forKey: "id") as? String, let place = ours.first(where: { $0.id.uuidString == id }) else { continue }
            let picture = feature.attribute(forKey: "picture") as? String ?? place.picture
            add("ours \(id)", .ours, place, PlaceWords.label(name: place.name, kind: PlaceWords.kind(picture: picture)))
        }
        for (name, layer) in [("places", SnapLayer.map), ("dots", SnapLayer.dots)] {
            for feature in map.visibleFeatures(in: area, styleLayerIdentifiers: [name]) {
                let tileClass = feature.attribute(forKey: "class") as? String ?? "", called = Self.name(of: feature) ?? ""
                let coordinate = Coordinate(feature.coordinate), drawn = Place(name: called, tileClass: tileClass, coordinate: coordinate)
                let kind = layer == .map ? PlaceWords.kind(picture: drawn.picture) : PlaceWords.kind(tileClass: tileClass)
                guard let words = PlaceWords.label(name: called, kind: kind) else { continue }
                // With no name of its own, it is called what it is.
                let place = called.isEmpty ? Place(name: words.title, tileClass: tileClass, coordinate: coordinate) : drawn
                let key = "\(name) \(tileClass) \(words.title) " + String(format: "%.5f %.5f", coordinate.latitude, coordinate.longitude)
                add(key, layer, place, words)
            }
        }
        guard let pick = Snap.pick(all.map(\.candidate), reach: reach, leaving: leaving) else { return nil }
        return all.first { $0.candidate == pick }
    }

    // MARK: What is drawn on the map

    private var marks: [Place] {
        let book = PlaceStore.shared.book
        var out = [book.home, book.work].compactMap { $0 }.map(Place.init) + book.marks.map(Place.init) + found
        if let picked, !out.contains(where: { $0.id == picked.id }) { out.append(picked) }
        return out
    }

    private struct Mark: Equatable { var id: UUID, picture: String, coordinate: Coordinate }
    /// The marks on the map now: they are only sent again when one changes.
    private var drawn: [Mark]?

    private func source(_ name: String) -> MLNShapeSource? { map.style?.source(withIdentifier: name) as? MLNShapeSource }

    private func drawMarks() {
        guard let source = source("marks") else { return }
        let target = store.destination ?? store.asking ?? picked
        var now = marks.filter { $0.id != target?.id }.map { Mark(id: $0.id, picture: $0.picture, coordinate: $0.coordinate) }
        if let target { now.append(Mark(id: target.id, picture: "destination", coordinate: target.coordinate)) }
        if now != drawn {
            drawn = now
            source.shape = MLNShapeCollectionFeature(shapes: now.enumerated().map { order, mark in
                let feature = MLNPointFeature()
                feature.coordinate = mark.coordinate.location
                feature.attributes = ["id": mark.id.uuidString, "picture": mark.picture, "order": order]
                return feature
            })
        }
        // With something looked for, the rest of the places would only be in the way.
        let clear = found.isEmpty && store.phase != .choosing
        for name in ["places", "dots"] { map.style?.layer(withIdentifier: name)?.isVisible = clear }
    }

    private func line(_ points: [Coordinate]) -> MLNPolylineFeature? {
        guard points.count > 1 else { return nil }
        var places = points.map(\.location)
        return MLNPolylineFeature(coordinates: &places, count: UInt(places.count))
    }

    private func drawRoutes() {
        guard let route = source("route"), let others = source("others") else { return }
        var rest: [MLNPolylineFeature] = []
        switch store.phase {
        case .choosing:
            route.shape = line(store.route?.line ?? [])
            rest = store.routes.enumerated().filter { $0.offset != store.selected }.compactMap { index, other in
                let feature = line(other.line)
                feature?.attributes = ["index": index]
                return feature
            }
        case .driving:
            let driven = glide.shown ?? store.progress?.driven ?? 0
            route.shape = line(store.route?.rest(from: driven, upTo: following && !overview ? 12_000 : .infinity) ?? [])
        default:
            route.shape = nil
        }
        others.shape = rest.isEmpty ? nil : MLNShapeCollectionFeature(shapes: rest)
    }

    // MARK: Streets

    private func readStreet() {
        if driving, !store.astray {
            let name = store.progress.flatMap { store.route?.road(at: $0.driven) } ?? ""
            if !name.isEmpty { return show(name) }
        }
        guard let here = following || driving ? glide.pose?.coordinate : aim else { return }
        if let last = streetPlace, Geometry.distance(last, here) < 15, !street.isEmpty { return }
        streetPlace = here
        show(road(near: here))
    }

    private func show(_ name: String) {
        if name != street { street = name }
    }

    private static func name(of feature: MLNFeature) -> String? {
        feature.attribute(forKey: "name:es") as? String ?? feature.attribute(forKey: "name") as? String
    }

    /// The name of the nearest street, as the map has it.
    private func road(near here: Coordinate) -> String {
        guard let tiles = map.style?.source(withIdentifier: "map") as? MLNVectorTileSource else { return "" }
        var best = (metres: 30.0, name: "")
        for feature in tiles.features(sourceLayerIdentifiers: ["transportation_name"], predicate: nil) {
            guard let name = Self.name(of: feature) else { continue }
            let lines: [MLNPolyline]
            if let one = feature as? MLNPolylineFeature { lines = [one] } else { lines = (feature as? MLNMultiPolylineFeature)?.polylines ?? [] }
            for line in lines {
                let points = UnsafeBufferPointer(start: line.coordinates, count: Int(line.pointCount)).map { Coordinate($0) }
                if let near = Geometry.nearest(to: here, on: points), near.distance < best.metres { best = (near.distance, name) }
            }
        }
        return best.name
    }
}

extension GameMapView: @preconcurrency MLNMapViewDelegate {
    func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
        for name in MarkerArt.names { style.setImage(MarkerArt.image(name), forName: name) }
        drawn = nil
        drawMarks()
        drawRoutes()
        streetPlace = nil
        wake()
        Diagnostics.log("MAP \(screen) style ready, \(dark ? "night" : "day")")
    }

    func mapViewDidFinishRenderingMap(_ mapView: MLNMapView, fullyRendered: Bool) {
        guard fullyRendered else { return }
        Diagnostics.log("MAP \(screen) drawn")
        if screen == .phone, Demo.stage == "snap", !showedDemo {
            showedDemo = true
            showDemoSnap()
        }
    }

    func mapViewDidFailLoadingMap(_ mapView: MLNMapView, withError error: Error) {
        Diagnostics.log("MAP \(screen) failed: \(error.localizedDescription)")
    }

    func mapView(_ mapView: MLNMapView, regionWillChangeWith reason: MLNCameraChangeReason, animated: Bool) {
        if Self.isTouch(reason) {
            gliding = false
            letGo()
        }
        // Anything but the way to what it sticks to takes the cursor off it.
        if !gliding { unsnap() }
    }

    func mapView(_ mapView: MLNMapView, regionIsChangingWith reason: MLNCameraChangeReason) {
        if !following { placeCar() }
    }

    func mapView(_ mapView: MLNMapView, regionDidChangeWith reason: MLNCameraChangeReason, animated: Bool) {
        let touch = Self.isTouch(reason)
        // What it glided counts as a touch for the street, but it does not stick again.
        guard touch || gliding else { return }
        gliding = false
        comeBackLater()
        streetPlace = nil
        wake()
        // After this call, so that the map no longer counts the hand in the reason of the next move. A finger that only
        // caught the gliding map is still down: it sticks when that finger moves the map and lets go.
        if Snap.sticks(after: reason.rawValue), screen == .phone { DispatchQueue.main.async { [weak self] in self?.snapHere() } }
    }

    private static func isTouch(_ reason: MLNCameraChangeReason) -> Bool {
        let touches: MLNCameraChangeReason = [.gesturePan, .gesturePinch, .gestureRotate, .gestureZoomIn, .gestureZoomOut, .gestureOneFingerZoom, .gestureTilt]
        return !reason.isDisjoint(with: touches)
    }
}
