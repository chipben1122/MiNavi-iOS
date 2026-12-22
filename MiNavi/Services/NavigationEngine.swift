import Foundation
import CoreLocation
import MapKit
import Combine

/// Bộ máy điều hướng GPS chạy nền thời gian thực + Mô phỏng chạy thử + Tự động tính lại lộ trình khi đi nhầm
@MainActor
final class NavigationEngine: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var userLocation: CLLocation?
    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined
    @Published var speedKmh: Int = 0

    // Trạng thái lộ trình
    @Published var activeRoute: CalculatedRoute?
    @Published var isNavigating: Bool = false
    @Published var isSimulating: Bool = false
    @Published var isCalculating: Bool = false
    @Published var errorMessage: String?

    // Chặng hiện tại
    @Published var currentStepIndex: Int = 0
    @Published var distanceToNextTurn: CLLocationDistance = 0
    @Published var remainingDistance: CLLocationDistance = 0
    @Published var remainingTime: TimeInterval = 0

    var transportType: TransportType = .motorbike

    private let locationManager = CLLocationManager()
    private var allRouteCoordinates: [CLLocationCoordinate2D] = []

    // Cờ chống bắn trùng mốc thông báo trên Mi Band 9 trong cùng 1 chặng
    private var announcedStepPreview = false
    private var announcedPrepare = false
    private var announcedImmediate = false

    // Phát hiện đi lệch đường (Off-route)
    private var offRouteStrikeCount = 0
    private var lastRerouteDate: Date = .distantPast
    private var isRerouting = false

    // Bộ đếm mô phỏng chạy thử tại chỗ
    private var simulationTimer: Timer?
    private var simulationPoints: [CLLocationCoordinate2D] = []
    private var simulationIndex: Int = 0

    var currentStep: NavStep? {
        guard let route = activeRoute,
              currentStepIndex >= 0,
              currentStepIndex < route.steps.count else {
            return nil
        }
        return route.steps[currentStepIndex]
    }

    var nextStepAfterCurrent: NavStep? {
        guard let route = activeRoute,
              currentStepIndex + 1 < route.steps.count else {
            return nil
        }
        return route.steps[currentStepIndex + 1]
    }

    override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        locationManager.distanceFilter = 5
        locationManager.activityType = .automotiveNavigation
        authorizationStatus = locationManager.authorizationStatus
    }

    func requestPermissions() {
        MiBandNotificationManager.shared.requestPermission()
        switch locationManager.authorizationStatus {
        case .notDetermined:
            locationManager.requestAlwaysAuthorization()
        case .authorizedWhenInUse:
            locationManager.requestAlwaysAuthorization()
            locationManager.startUpdatingLocation()
        case .authorizedAlways:
            locationManager.startUpdatingLocation()
        default:
            break
        }
    }

    func startLocationPreview() {
        if locationManager.authorizationStatus == .authorizedAlways ||
           locationManager.authorizationStatus == .authorizedWhenInUse {
            locationManager.startUpdatingLocation()
        }
    }

    // MARK: - Tính toán & Bắt đầu dẫn đường

    func previewRoute(to destination: CLLocationCoordinate2D, name: String, transport: TransportType) async {
        stopSimulation()
        self.transportType = transport
        self.errorMessage = nil
        self.isCalculating = true
        defer { self.isCalculating = false }

        // Nếu chưa có GPS thực (ví dụ đang ở trong nhà kín), dùng toạ độ trung tâm TP.HCM mặc định để xem trước
        let origin = userLocation?.coordinate ?? CLLocationCoordinate2D(latitude: 10.776889, longitude: 106.700806)

        do {
            let route = try await RoutingService.shared.calculateRoute(
                from: origin,
                to: destination,
                destinationName: name,
                transport: transport
            )
            self.activeRoute = route
            self.allRouteCoordinates = RoutingService.shared.extractCoordinates(from: route.polyline)
            self.currentStepIndex = route.steps.count > 1 && route.steps[0].distance < 25 ? 1 : 0
            self.remainingDistance = route.totalDistance
            self.remainingTime = route.expectedTravelTime
            if let step = self.currentStep {
                self.distanceToNextTurn = step.distance
            }
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }

    func startRealNavigation() {
        guard let route = activeRoute else { return }
        stopSimulation()
        isNavigating = true
        isSimulating = false
        offRouteStrikeCount = 0
        resetStepMilestones()

        enableBackgroundGPS(true)
        locationManager.startUpdatingLocation()

        // Đẩy thông báo mở đầu lên Mi Band 9 ngay lập tức
        if let step = currentStep {
            let summary = "Còn \(NavFormatter.distance(route.totalDistance)) • \(NavFormatter.eta(route.expectedTravelTime))"
            MiBandNotificationManager.shared.pushTurnToMiBand(
                direction: step.direction,
                distanceMeters: max(step.distance, distanceToNextTurn),
                streetOrInstruction: step.instruction,
                remainingSummary: summary,
                urgent: false,
                force: true
            )
            VoiceGuidanceService.shared.speak("Bắt đầu dẫn đường đến \(route.destinationName). \(step.instruction)")
        }
    }

    /// Chế độ chạy thử mô phỏng ngay tại nhà để kiểm tra rung & hiển thị trên Mi Band 9
    func startSimulation() {
        guard let route = activeRoute else { return }
        stopSimulation()

        let rawCoords = RoutingService.shared.extractCoordinates(from: route.polyline)
        simulationPoints = densifyCoordinates(rawCoords, stepMeters: 18)
        guard !simulationPoints.isEmpty else { return }

        isNavigating = true
        isSimulating = true
        simulationIndex = 0
        currentStepIndex = route.steps.count > 1 && route.steps[0].distance < 25 ? 1 : 0
        resetStepMilestones()

        if let step = currentStep {
            MiBandNotificationManager.shared.pushTurnToMiBand(
                direction: step.direction,
                distanceMeters: step.distance,
                streetOrInstruction: "[Mô phỏng] \(step.instruction)",
                remainingSummary: "Còn \(NavFormatter.distance(route.totalDistance))",
                urgent: false,
                force: true
            )
            VoiceGuidanceService.shared.speak("Bắt đầu mô phỏng lộ trình lên Mi Band 9. \(step.instruction)")
        }

        simulationTimer = Timer.scheduledTimer(withTimeInterval: 0.85, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.tickSimulation()
            }
        }
    }

    func stopNavigation() {
        stopSimulation()
        isNavigating = false
        enableBackgroundGPS(false)
        VoiceGuidanceService.shared.stop()
        MiBandNotificationManager.shared.clearNavigationNotifications()
    }

    func clearRoute() {
        stopNavigation()
        activeRoute = nil
        allRouteCoordinates = []
    }

    private func stopSimulation() {
        simulationTimer?.invalidate()
        simulationTimer = nil
        isSimulating = false
    }

    private func tickSimulation() {
        guard isSimulating, simulationIndex < simulationPoints.count else {
            stopSimulation()
            return
        }
        let coord = simulationPoints[simulationIndex]
        simulationIndex += 1
        // Giả lập vận tốc xe máy ~36 km/h (10 m/s)
        let simulatedLoc = CLLocation(
            coordinate: coord,
            altitude: 5,
            horizontalAccuracy: 5,
            verticalAccuracy: 5,
            course: 0,
            speed: 10.0,
            timestamp: Date()
        )
        self.userLocation = simulatedLoc
        self.speedKmh = 36
        processNavigationProgress(at: simulatedLoc)
    }

    private func enableBackgroundGPS(_ enabled: Bool) {
        if let modes = Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String],
           modes.contains("location") {
            locationManager.allowsBackgroundLocationUpdates = enabled
        }
        locationManager.pausesLocationUpdatesAutomatically = !enabled
    }

    private func resetStepMilestones() {
        announcedStepPreview = false
        announcedPrepare = false
        announcedImmediate = false
    }

    // MARK: - Xử lý tiến trình & Bắn mốc rẽ lên Mi Band 9

    private func processNavigationProgress(at location: CLLocation) {
        guard isNavigating, let route = activeRoute, !route.steps.isEmpty else { return }

        let destLoc = CLLocation(
            latitude: route.destinationCoordinate.latitude,
            longitude: route.destinationCoordinate.longitude
        )
        let distToFinalDest = location.distance(from: destLoc)

        // 1. Kiểm tra đã tới đích
        if distToFinalDest <= 28 || currentStepIndex >= route.steps.count - 1 && distToFinalDest <= 45 {
            MiBandNotificationManager.shared.pushTurnToMiBand(
                direction: .arrive,
                distanceMeters: 0,
                streetOrInstruction: "Đã đến \(route.destinationName)",
                remainingSummary: nil,
                urgent: true,
                force: true
            )
            VoiceGuidanceService.shared.speak("Bạn đã đến nơi: \(route.destinationName)")
            isNavigating = false
            stopSimulation()
            enableBackgroundGPS(false)
            return
        }

        // 2. Kiểm tra đi chệch lộ trình (chỉ áp dụng với GPS thật)
        if !isSimulating && !isRerouting {
            let distFromLine = minimumDistance(from: location.coordinate, toPolyline: allRouteCoordinates)
            if distFromLine > 55 {
                offRouteStrikeCount += 1
                if offRouteStrikeCount >= 3 && Date().timeIntervalSince(lastRerouteDate) > 12 {
                    Task { await rerouteFromCurrentLocation(location.coordinate) }
                    return
                }
            } else {
                offRouteStrikeCount = 0
            }
        }

        // 3. Kiểm tra khoảng cách tới điểm rẽ hiện tại
        guard let step = currentStep else { return }
        let targetLoc = CLLocation(
            latitude: step.targetCoordinate.latitude,
            longitude: step.targetCoordinate.longitude
        )
        let distToTurn = location.distance(from: targetLoc)
        self.distanceToNextTurn = distToTurn

        // Ước tính quãng đường & thời gian còn lại
        let futureStepsDist = route.steps.dropFirst(currentStepIndex + 1).reduce(0.0) { $0 + $1.distance }
        self.remainingDistance = distToTurn + futureStepsDist
        let avgSpeedMps = max(5.5, location.speed > 1.5 ? location.speed : (transportType == .motorbike ? 8.5 : 10.5))
        self.remainingTime = self.remainingDistance / avgSpeedMps
        let summaryText = "Còn \(NavFormatter.distance(remainingDistance)) • \(NavFormatter.eta(remainingTime))"

        // Chuyển sang chặng tiếp theo khi đã đi qua khúc cua
        if distToTurn <= 22 && currentStepIndex + 1 < route.steps.count {
            currentStepIndex += 1
            resetStepMilestones()
            if let newStep = currentStep {
                let newTarget = CLLocation(latitude: newStep.targetCoordinate.latitude, longitude: newStep.targetCoordinate.longitude)
                let newDist = location.distance(from: newTarget)
                self.distanceToNextTurn = newDist
                if newDist > transportType.prepareAlertDistance + 30 {
                    announcedStepPreview = true
                    MiBandNotificationManager.shared.pushTurnToMiBand(
                        direction: newStep.direction,
                        distanceMeters: newDist,
                        streetOrInstruction: newStep.streetName,
                        remainingSummary: summaryText,
                        urgent: false
                    )
                }
            }
            return
        }

        // Mốc A: Báo chuẩn bị rẽ (ví dụ ~220m với xe máy)
        if !announcedPrepare &&
           distToTurn <= transportType.prepareAlertDistance &&
           distToTurn > transportType.immediateAlertDistance {
            announcedPrepare = true
            MiBandNotificationManager.shared.pushTurnToMiBand(
                direction: step.direction,
                distanceMeters: distToTurn,
                streetOrInstruction: step.streetName,
                remainingSummary: summaryText,
                urgent: false
            )
            VoiceGuidanceService.shared.speak(
                "Còn \(NavFormatter.distance(distToTurn)) nữa, \(step.instruction)"
            )
        }

        // Mốc B: Báo RẼ NGAY (ví dụ <= 55m với xe máy)
        if !announcedImmediate && distToTurn <= transportType.immediateAlertDistance {
            announcedImmediate = true
            MiBandNotificationManager.shared.pushTurnToMiBand(
                direction: step.direction,
                distanceMeters: distToTurn,
                streetOrInstruction: step.streetName,
                remainingSummary: nil,
                urgent: true,
                force: true
            )
            VoiceGuidanceService.shared.speak(step.instruction)
        }
    }

    private func rerouteFromCurrentLocation(_ currentCoord: CLLocationCoordinate2D) async {
        guard let oldRoute = activeRoute else { return }
        isRerouting = true
        lastRerouteDate = Date()
        offRouteStrikeCount = 0
        defer { isRerouting = false }

        MiBandNotificationManager.shared.pushStatusToMiBand(
            title: "🔄 Đang tìm lại đường...",
            body: "Bạn vừa đi lệch lộ trình cũ"
        )
        VoiceGuidanceService.shared.speak("Đang tính lại đường mới")

        do {
            let newRoute = try await RoutingService.shared.calculateRoute(
                from: currentCoord,
                to: oldRoute.destinationCoordinate,
                destinationName: oldRoute.destinationName,
                transport: transportType
            )
            self.activeRoute = newRoute
            self.allRouteCoordinates = RoutingService.shared.extractCoordinates(from: newRoute.polyline)
            self.currentStepIndex = newRoute.steps.count > 1 && newRoute.steps[0].distance < 25 ? 1 : 0
            resetStepMilestones()

            if let step = currentStep {
                MiBandNotificationManager.shared.pushTurnToMiBand(
                    direction: step.direction,
                    distanceMeters: step.distance,
                    streetOrInstruction: step.instruction,
                    remainingSummary: "Còn \(NavFormatter.distance(newRoute.totalDistance))",
                    urgent: false,
                    force: true
                )
            }
        } catch {
            // Giữ lộ trình cũ nếu mạng chập chờn tạm thời
        }
    }

    // MARK: - CLLocationManagerDelegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorizationStatus = status
            if status == .authorizedAlways || status == .authorizedWhenInUse {
                self.locationManager.startUpdatingLocation()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last, latest.horizontalAccuracy >= 0, latest.horizontalAccuracy <= 65 else {
            return
        }
        Task { @MainActor in
            guard !self.isSimulating else { return }
            self.userLocation = latest
            let rawKmh = latest.speed > 0.5 ? Int((latest.speed * 3.6).rounded()) : 0
            self.speedKmh = rawKmh
            if self.isNavigating {
                self.processNavigationProgress(at: latest)
            }
        }
    }

    // MARK: - Hình học đường gấp khúc (Polyline Geometry)

    private func densifyCoordinates(_ coords: [CLLocationCoordinate2D], stepMeters: Double) -> [CLLocationCoordinate2D] {
        guard coords.count > 1 else { return coords }
        var out: [CLLocationCoordinate2D] = [coords[0]]
        for i in 0..<(coords.count - 1) {
            let a = coords[i]
            let b = coords[i + 1]
            let locA = CLLocation(latitude: a.latitude, longitude: a.longitude)
            let locB = CLLocation(latitude: b.latitude, longitude: b.longitude)
            let d = locA.distance(from: locB)
            if d > stepMeters {
                let segments = Int(ceil(d / stepMeters))
                for s in 1...segments {
                    let t = Double(s) / Double(segments)
                    let lat = a.latitude + (b.latitude - a.latitude) * t
                    let lng = a.longitude + (b.longitude - a.longitude) * t
                    out.append(CLLocationCoordinate2D(latitude: lat, longitude: lng))
                }
            } else if d > 1 {
                out.append(b)
            }
        }
        return out
    }

    private func minimumDistance(from point: CLLocationCoordinate2D, toPolyline poly: [CLLocationCoordinate2D]) -> CLLocationDistance {
        guard !poly.isEmpty else { return 0 }
        let pLoc = CLLocation(latitude: point.latitude, longitude: point.longitude)
        if poly.count == 1 {
            return pLoc.distance(from: CLLocation(latitude: poly[0].latitude, longitude: poly[0].longitude))
        }
        var best = CLLocationDistance.greatestFiniteMagnitude
        for i in 0..<(poly.count - 1) {
            let d = distanceToSegment(p: point, a: poly[i], b: poly[i + 1])
            if d < best { best = d }
        }
        return best
    }

    private func distanceToSegment(p: CLLocationCoordinate2D, a: CLLocationCoordinate2D, b: CLLocationCoordinate2D) -> CLLocationDistance {
        let dx = b.longitude - a.longitude
        let dy = b.latitude - a.latitude
        let lenSq = dx * dx + dy * dy
        let proj: CLLocationCoordinate2D
        if lenSq == 0 {
            proj = a
        } else {
            let t = max(0.0, min(1.0, ((p.longitude - a.longitude) * dx + (p.latitude - a.latitude) * dy) / lenSq))
            proj = CLLocationCoordinate2D(latitude: a.latitude + t * dy, longitude: a.longitude + t * dx)
        }
        return CLLocation(latitude: p.latitude, longitude: p.longitude)
            .distance(from: CLLocation(latitude: proj.latitude, longitude: proj.longitude))
    }
}
