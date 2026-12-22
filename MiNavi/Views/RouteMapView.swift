import SwiftUI
import MapKit

/// Bản đồ MKMapView gốc hỗ trợ vẽ đường Polyline xanh nét đậm, xoay theo hướng xe chạy (.followWithHeading) và tương thích từ iOS 16+
struct RouteMapView: UIViewRepresentable {
    let polyline: MKPolyline?
    let destinationCoordinate: CLLocationCoordinate2D?
    let destinationTitle: String?
    let userLocation: CLLocation?
    let isNavigating: Bool
    @Binding var recenterTrigger: Int

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> MKMapView {
        let mapView = MKMapView(frame: .zero)
        mapView.delegate = context.coordinator
        mapView.showsUserLocation = true
        mapView.showsCompass = true
        mapView.showsScale = true
        mapView.showsTraffic = true
        mapView.pointOfInterestFilter = .includingAll

        // Mặc định mở ở Việt Nam (TP.HCM) cho tới khi nhận được GPS thực
        let defaultRegion = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 10.776889, longitude: 106.700806),
            latitudinalMeters: 6000,
            longitudinalMeters: 6000
        )
        mapView.setRegion(defaultRegion, animated: false)
        return mapView
    }

    func updateUIView(_ mapView: MKMapView, context: Context) {
        // 1. Cập nhật đường vẽ lộ trình (Polyline)
        if context.coordinator.currentPolyline !== polyline {
            mapView.removeOverlays(mapView.overlays)
            context.coordinator.currentPolyline = polyline

            if let poly = polyline {
                mapView.addOverlay(poly, level: .aboveRoads)
                if !isNavigating {
                    let inset = UIEdgeInsets(top: 150, left: 44, bottom: 260, right: 44)
                    mapView.setVisibleMapRect(poly.boundingMapRect, edgePadding: inset, animated: true)
                }
            }
        }

        // 2. Cập nhật ghim đích đến
        if let dest = destinationCoordinate {
            let needsPinUpdate = context.coordinator.currentDestLat != dest.latitude ||
                                 context.coordinator.currentDestLng != dest.longitude
            if needsPinUpdate {
                mapView.removeAnnotations(mapView.annotations.filter { !($0 is MKUserLocation) })
                let pin = MKPointAnnotation()
                pin.coordinate = dest
                pin.title = destinationTitle ?? "Điểm đến"
                mapView.addAnnotation(pin)
                context.coordinator.currentDestLat = dest.latitude
                context.coordinator.currentDestLng = dest.longitude
            }
        } else if context.coordinator.currentDestLat != nil {
            mapView.removeAnnotations(mapView.annotations.filter { !($0 is MKUserLocation) })
            context.coordinator.currentDestLat = nil
            context.coordinator.currentDestLng = nil
        }

        // 3. Chế độ camera bám theo xe khi đang dẫn đường
        if isNavigating {
            if let loc = userLocation {
                let camera = MKMapCamera(
                    lookingAtCenter: loc.coordinate,
                    fromDistance: 650,
                    pitch: 45,
                    heading: loc.course >= 0 ? loc.course : mapView.camera.heading
                )
                mapView.setCamera(camera, animated: true)
            }
        } else if context.coordinator.lastRecenterTrigger != recenterTrigger {
            context.coordinator.lastRecenterTrigger = recenterTrigger
            if let loc = userLocation {
                let region = MKCoordinateRegion(center: loc.coordinate, latitudinalMeters: 1500, longitudinalMeters: 1500)
                mapView.setRegion(region, animated: true)
            } else {
                mapView.setUserTrackingMode(.follow, animated: true)
            }
        } else if !context.coordinator.didInitialCenterOnUser, let loc = userLocation, polyline == nil {
            context.coordinator.didInitialCenterOnUser = true
            let region = MKCoordinateRegion(center: loc.coordinate, latitudinalMeters: 2200, longitudinalMeters: 2200)
            mapView.setRegion(region, animated: true)
        }
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var currentPolyline: MKPolyline?
        var currentDestLat: Double?
        var currentDestLng: Double?
        var lastRecenterTrigger: Int = 0
        var didInitialCenterOnUser: Bool = false

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let poly = overlay as? MKPolyline {
                let renderer = MKPolylineRenderer(polyline: poly)
                renderer.strokeColor = UIColor(red: 0.08, green: 0.50, blue: 0.24, alpha: 0.92)
                renderer.lineWidth = 7
                renderer.lineJoin = .round
                renderer.lineCap = .round
                return renderer
            }
            return MKOverlayRenderer(overlay: overlay)
        }
    }
}
