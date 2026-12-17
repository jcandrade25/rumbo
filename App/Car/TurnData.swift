import CarPlay
import RumboKit

/// What the screens of the car itself get to know of a turn, behind the wheel or on the windscreen. They draw it in their
/// own way: our pictures, sentences and colours never get there. Apple asks every navigation app for it.
extension CPManeuver {
    func describe(_ step: Step, on route: Route) {
        maneuverType = CPManeuverType(step)
        junctionType = step.roundabout ? .roundabout : .intersection
        trafficSide = .right
        if step.roundabout { junctionExitAngle = route.roundaboutAngle(at: step.at).map { Measurement(value: $0, unit: .degrees) } }
        if !step.road.isEmpty { roadFollowingManeuverVariants = Words.forms(step.road) }
        if !step.roundabout, !step.exit.isEmpty { highwayExitLabel = "Salida \(step.exit)" }
    }
}

extension CPManeuverType {
    init(_ step: Step) {
        if step.roundabout, step.turn != .uTurn {
            // They are in a row, from the first exit to the nineteenth.
            let exit = UInt(step.exit).flatMap { (1...19).contains($0) ? Self(rawValue: Self.roundaboutExit1.rawValue + $0 - 1) : nil }
            self = exit ?? .exitRoundabout
            return
        }
        switch step.turn {
        case .depart: self = .startRoute
        case .straight: self = .straightAhead
        case .slightLeft: self = .slightLeftTurn
        case .left: self = .leftTurn
        case .sharpLeft: self = .sharpLeftTurn
        case .keepLeft: self = .keepLeft
        case .slightRight: self = .slightRightTurn
        case .right: self = .rightTurn
        case .sharpRight: self = .sharpRightTurn
        case .keepRight: self = .keepRight
        case .uTurn: self = step.roundabout ? .uTurnAtRoundabout : step.at == 0 ? .uTurnWhenPossible : .uTurn
        case .exit: self = .offRamp
        case .exitLeft: self = .highwayOffRampLeft
        case .exitRight: self = .highwayOffRampRight
        case .merge: self = .onRamp
        case .ferry: self = .enter_Ferry
        case .arrive: self = .arriveAtDestination
        case .arriveLeft: self = .arriveAtDestinationLeft
        case .arriveRight: self = .arriveAtDestinationRight
        }
    }
}

extension CPManeuverState {
    init(_ nearness: TripProgress.Nearness) {
        switch nearness {
        case .far: self = .continue
        case .ahead: self = .initial
        case .near: self = .prepare
        case .here: self = .execute
        }
    }
}
