import CoreLocation
import Foundation

public enum GymMatchResult: Equatable {
    case matched(gym: GymRecord, distanceMeters: Double)
    case noMatch(nearestGym: GymRecord?, nearestDistanceMeters: Double?)
}

public enum GymMatcher {
    private static let earthRadiusMeters = 6_371_000.0
    static let maximumFixAgeSeconds: TimeInterval = 60

    public static func isUsable(_ location: CLLocation) -> Bool {
        abs(location.timestamp.timeIntervalSinceNow) <= maximumFixAgeSeconds
            && (0...150).contains(location.horizontalAccuracy)
            && CLLocationCoordinate2DIsValid(location.coordinate)
    }

    public static func match(location: CLLocation, gyms: [GymRecord]) -> GymMatchResult {
        guard isUsable(location) else { return .noMatch(nearestGym: nil, nearestDistanceMeters: nil) }
        return match(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude, gyms: gyms)
    }

    public static func distanceMeters(
        lat1: Double,
        lon1: Double,
        lat2: Double,
        lon2: Double
    ) -> Double {
        let phi1 = lat1 * .pi / 180.0
        let phi2 = lat2 * .pi / 180.0
        let dPhi = (lat2 - lat1) * .pi / 180.0
        let dLambda = (lon2 - lon1) * .pi / 180.0

        let sinHalfPhi = sin(dPhi / 2.0)
        let sinHalfLambda = sin(dLambda / 2.0)
        let a = sinHalfPhi * sinHalfPhi + cos(phi1) * cos(phi2) * sinHalfLambda * sinHalfLambda
        let c = 2.0 * atan2(sqrt(a), sqrt(max(0.0, 1.0 - a)))
        return earthRadiusMeters * c
    }

    public static func match(
        latitude: Double,
        longitude: Double,
        gyms: [GymRecord]
    ) -> GymMatchResult {
        var bestInside: (gym: GymRecord, distance: Double)?
        var bestOverall: (gym: GymRecord, distance: Double)?

        for gym in gyms where gym.isWorkoutGym {
            guard let gymLat = gym.latitude, let gymLon = gym.longitude else {
                continue
            }
            let dist = distanceMeters(
                lat1: latitude,
                lon1: longitude,
                lat2: gymLat,
                lon2: gymLon
            )
            if bestOverall == nil || dist < bestOverall!.distance {
                bestOverall = (gym, dist)
            }
            if dist <= Double(gym.geofenceRadiusM) {
                if bestInside == nil || dist < bestInside!.distance {
                    bestInside = (gym, dist)
                }
            }
        }

        if let hit = bestInside {
            return .matched(gym: hit.gym, distanceMeters: hit.distance)
        }
        return .noMatch(
            nearestGym: bestOverall?.gym,
            nearestDistanceMeters: bestOverall?.distance
        )
    }
}
