import Foundation
import MapKit
import Combine

/// Gợi ý tìm kiếm địa chỉ tiếng Việt tức thì khi gõ (chợ, trường học, số nhà, tên đường...)
@MainActor
final class LocationSearchService: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {
    @Published var query: String = "" {
        didSet {
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                suggestions = []
            } else {
                completer.queryFragment = trimmed
            }
        }
    }
    @Published var suggestions: [MKLocalSearchCompletion] = []

    private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest, .query]
        // Mặc định ưu tiên vùng Việt Nam
        completer.region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 16.047079, longitude: 108.206230),
            latitudinalMeters: 1_600_000,
            longitudinalMeters: 1_000_000
        )
    }

    func updateBiasRegion(center: CLLocationCoordinate2D) {
        completer.region = MKCoordinateRegion(
            center: center,
            latitudinalMeters: 35_000,
            longitudinalMeters: 35_000
        )
    }

    func resolve(_ completion: MKLocalSearchCompletion) async throws -> (String, CLLocationCoordinate2D) {
        let req = MKLocalSearch.Request(completion: completion)
        let resp = try await MKLocalSearch(request: req).start()
        guard let item = resp.mapItems.first else {
            throw RoutingError.noRouteFound
        }
        let name = item.name ?? completion.title
        return (name, item.placemark.coordinate)
    }

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        Task { @MainActor in
            self.suggestions = Array(self.completer.results.prefix(8))
        }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        // Giữ kết quả cũ nếu mất mạng tạm thời
    }
}
