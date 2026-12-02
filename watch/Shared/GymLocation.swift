import CoreLocation
import SwiftUI

@MainActor
class GymLocation: NSObject, ObservableObject {
    enum State: Equatable {
        case idle
        case locating
        case matched(GymRecord, Double)
        case notMatched(lastLat: Double?, lastLon: Double?, nearestName: String?, nearestDistanceM: Double?)
        case permissionDenied
        case error(String)
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var authorization: CLAuthorizationStatus = .notDetermined
    @Published private(set) var lastHorizontalAccuracy: CLLocationAccuracy?

    private let authorizationManager = CLLocationManager()
    private var requestManager: CLLocationManager?
    private var timeout: Task<Void, Never>?
    private var matchExpiry: Task<Void, Never>?
    private var lastFix: CLLocation?
    private var gyms: [GymRecord] = []

    override init() {
        super.init()
        authorization = authorizationManager.authorizationStatus
        authorizationManager.delegate = self
    }

    var isAuthorized: Bool {
        authorization == .authorizedWhenInUse || authorization == .authorizedAlways
    }

    var isCurrentFixUsable: Bool {
        lastFix.map { GymMatcher.isUsable($0) } ?? false
    }

    var lastCoordinate: CLLocationCoordinate2D? {
        isCurrentFixUsable ? lastFix?.coordinate : nil
    }

    var accuracyText: String? {
        lastHorizontalAccuracy.map { String(format: "±%.0f m", $0) }
    }

    var currentMatch: (gym: GymRecord, distance: Double)? {
        guard isCurrentFixUsable, case let .matched(gym, distance) = state else { return nil }
        return (gym, distance)
    }

    func requestPermission() {
        authorizationManager.requestWhenInUseAuthorization()
    }

    func locateOnce(gyms: [GymRecord], timeoutSeconds: Double = 3) {
        self.gyms = gyms
        guard requestManager == nil else { return }
        guard isAuthorized else {
            state = authorization == .notDetermined ? .idle : .permissionDenied
            return
        }

        matchExpiry?.cancel()
        lastFix = nil
        lastHorizontalAccuracy = nil
        state = .locating
        let manager = CLLocationManager()
        requestManager = manager
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.delegate = self
        manager.requestLocation()
        timeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(timeoutSeconds)) } catch { return }
            self?.finishRequest()
        }
    }

    func updateGyms(_ gyms: [GymRecord]) {
        self.gyms = gyms
        if lastCoordinate != nil { matchLastFix() }
    }

    private func finishRequest(error: Error? = nil) {
        requestManager?.delegate = nil
        requestManager = nil
        timeout?.cancel()
        timeout = nil
        if let error {
            state = .error(error.localizedDescription)
        } else {
            matchLastFix()
        }
    }

    private func matchLastFix() {
        guard let fix = lastFix, let coordinate = lastCoordinate else {
            state = .notMatched(lastLat: nil, lastLon: nil, nearestName: nil, nearestDistanceM: nil)
            return
        }

        switch GymMatcher.match(location: fix, gyms: gyms) {
        case let .matched(gym, distance):
            state = .matched(gym, distance)
            matchExpiry?.cancel()
            let age = max(0, -fix.timestamp.timeIntervalSinceNow)
            let remaining = max(0, GymMatcher.maximumFixAgeSeconds - age)
            matchExpiry = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(remaining)) } catch { return }
                guard let self, case .matched = self.state else { return }
                self.lastFix = nil
                self.lastHorizontalAccuracy = nil
                self.state = .idle
            }
        case let .noMatch(nearest, distance):
            state = .notMatched(
                lastLat: coordinate.latitude, lastLon: coordinate.longitude,
                nearestName: nearest?.name, nearestDistanceM: distance
            )
        }
    }
}

extension GymLocation: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            guard manager === authorizationManager else { return }
            authorization = manager.authorizationStatus
            if !isAuthorized {
                matchExpiry?.cancel()
                lastFix = nil
                lastHorizontalAccuracy = nil
                finishRequest()
                state = authorization == .notDetermined ? .idle : .permissionDenied
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor in
            guard manager === requestManager else { return }
            lastFix = locations.last(where: { GymMatcher.isUsable($0) })
            let reportedAccuracy = (lastFix ?? locations.last)?.horizontalAccuracy
            lastHorizontalAccuracy = reportedAccuracy.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
            finishRequest()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            guard manager === requestManager else { return }
            finishRequest(error: error)
        }
    }
}
