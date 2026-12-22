import Foundation
import MapKit
import CoreLocation

/// Dịch vụ tìm kiếm địa điểm, nhận "Chia sẻ chỉ đường" trực tiếp từ Google Maps / Apple Maps / Zalo,
/// và tính toán lộ trình an toàn cho Xe máy tại Việt Nam (tự động né Đường Cao Tốc / CT).
enum RoutingError: LocalizedError {
    case noRouteFound
    case invalidLink

    var errorDescription: String? {
        switch self {
        case .noRouteFound:
            return "Không tìm được đường đi phù hợp đến địa điểm này."
        case .invalidLink:
            return "Không đọc được điểm đến từ nội dung chia sẻ của Google Maps."
        }
    }
}

/// Kết quả giải mã từ dữ liệu Chia sẻ của Google Maps (địa điểm hoặc tuyến đường)
struct ResolvedSharedDestination {
    let name: String
    let coordinate: CLLocationCoordinate2D
    let suggestedTransport: TransportType?
}

struct CalculatedRoute {
    let steps: [NavStep]
    let polyline: MKPolyline
    let totalDistance: CLLocationDistance
    let expectedTravelTime: TimeInterval
    let destinationName: String
    let destinationCoordinate: CLLocationCoordinate2D
    let avoidedExpresswayWarning: Bool
}

final class RoutingService {
    static let shared = RoutingService()

    /// Danh sách từ khoá đường cấm xe máy tại Việt Nam (Cao tốc, đại lộ/hầm cấm xe 2 bánh)
    private let motorbikeRestrictedKeywords: [String] = [
        "cao tốc", "đường cao tốc", "ct0", "ct1", "ct2", "ct3", "ct.",
        "expressway", "hầm vượt sông sài gòn", "hầm thủ thiêm", "cầu phú mỹ (làn ô tô)"
    ]

    /// Tính lộ trình dẫn đường từ vị trí hiện tại tới đích
    func calculateRoute(
        from origin: CLLocationCoordinate2D,
        to destination: CLLocationCoordinate2D,
        destinationName: String,
        transport: TransportType
    ) async throws -> CalculatedRoute {
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: origin))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: destination))
        request.requestsAlternateRoutes = true

        switch transport {
        case .walking:
            request.transportType = .walking
        case .motorbike:
            request.transportType = .automobile
            if #available(iOS 16.0, *) {
                // Bắt buộc né đường cao tốc & trạm thu phí ô tô khi đi xe máy!
                request.highwayPreference = .avoid
                request.tollPreference = .avoid
            }
        case .car:
            request.transportType = .automobile
        }

        let directions = MKDirections(request: request)
        let response = try await directions.calculate()
        guard !response.routes.isEmpty else {
            throw RoutingError.noRouteFound
        }

        let chosenRoute: MKRoute
        var hasRestrictedWarning = false

        if transport == .motorbike {
            // Ưu tiên chọn lộ trình không chứa bất kỳ đoạn Cao tốc (CT) nào
            if let safeRoute = response.routes.first(where: { !routeContainsRestrictedRoad($0) }) {
                chosenRoute = safeRoute
            } else {
                chosenRoute = response.routes[0]
                hasRestrictedWarning = routeContainsRestrictedRoad(chosenRoute)
            }
        } else {
            chosenRoute = response.routes[0]
        }

        let navSteps = buildNavSteps(from: chosenRoute, destination: destination, destinationName: destinationName)

        // Điều chỉnh thời gian dự kiến thực tế cho xe máy trong đô thị Việt Nam
        let adjustedTime: TimeInterval
        if transport == .motorbike {
            adjustedTime = max(60, chosenRoute.expectedTravelTime * 0.92)
        } else {
            adjustedTime = chosenRoute.expectedTravelTime
        }

        return CalculatedRoute(
            steps: navSteps,
            polyline: chosenRoute.polyline,
            totalDistance: chosenRoute.distance,
            expectedTravelTime: adjustedTime,
            destinationName: destinationName,
            destinationCoordinate: destination,
            avoidedExpresswayWarning: hasRestrictedWarning
        )
    }

    private func routeContainsRestrictedRoad(_ route: MKRoute) -> Bool {
        let combinedName = route.name.lowercased()
        if motorbikeRestrictedKeywords.contains(where: { combinedName.contains($0) }) {
            return true
        }
        for step in route.steps {
            let text = step.instructions.lowercased()
            if motorbikeRestrictedKeywords.contains(where: { text.contains($0) }) {
                return true
            }
        }
        return false
    }

    private func buildNavSteps(
        from route: MKRoute,
        destination: CLLocationCoordinate2D,
        destinationName: String
    ) -> [NavStep] {
        var result: [NavStep] = []
        let rawSteps = route.steps.filter {
            !$0.instructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || $0.distance > 15
        }

        for (idx, step) in rawSteps.enumerated() {
            let coords = extractCoordinates(from: step.polyline)
            let targetCoord = coords.last ?? destination
            let instruction = step.instructions.isEmpty ? "Tiếp tục đi thẳng" : step.instructions
            let isLast = (idx == rawSteps.count - 1)
            let dir = ManeuverDirection.parse(from: instruction, isLastStep: isLast)
            let street = extractStreetName(from: instruction)

            result.append(
                NavStep(
                    index: idx,
                    instruction: instruction,
                    streetName: street,
                    distance: step.distance,
                    direction: dir,
                    targetCoordinate: targetCoord,
                    polylineCoordinates: coords
                )
            )
        }

        if result.last?.direction != .arrive {
            result.append(
                NavStep(
                    index: result.count,
                    instruction: "Đến nơi: \(destinationName)",
                    streetName: destinationName,
                    distance: 0,
                    direction: .arrive,
                    targetCoordinate: destination,
                    polylineCoordinates: [destination]
                )
            )
        }
        return result
    }

    private func extractStreetName(from instruction: String) -> String {
        let separators = [" vào ", " sang ", " trên ", " hướng về ", " onto ", " toward ", " on "]
        for sep in separators {
            if let range = instruction.range(of: sep, options: .caseInsensitive) {
                let tail = String(instruction[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !tail.isEmpty {
                    return tail
                }
            }
        }
        return instruction
    }

    func extractCoordinates(from polyline: MKPolyline) -> [CLLocationCoordinate2D] {
        let count = polyline.pointCount
        guard count > 0 else { return [] }
        var coords = Array(repeating: kCLLocationCoordinate2DInvalid, count: count)
        polyline.getCoordinates(&coords, range: NSRange(location: 0, length: count))
        return coords
    }

    // MARK: - Giải mã "Chia sẻ chỉ đường" & "Chia sẻ địa điểm" từ Google Maps / Apple Maps

    func resolveSharedLocationText(_ rawText: String, near regionCenter: CLLocationCoordinate2D?) async throws -> (String, CLLocationCoordinate2D) {
        let resolved = try await resolveSharedDestination(rawText, near: regionCenter)
        return (resolved.name, resolved.coordinate)
    }

    func resolveSharedDestination(_ rawText: String, near regionCenter: CLLocationCoordinate2D?) async throws -> ResolvedSharedDestination {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw RoutingError.invalidLink }

        // Trích xuất tên đích đến từ nội dung chữ của Google Maps ("Đã chia sẻ tuyến đường Từ ... đến <Đích> qua ...")
        let textHintTitle = extractDestinationTitleFromShareText(trimmed)

        // 1. Nếu chỉ là cặp toạ độ trực tiếp dạng "10.7769, 106.7009"
        if let directCoord = parseCoordinatePair(in: trimmed) {
            return ResolvedSharedDestination(
                name: textHintTitle ?? "Điểm đã ghim",
                coordinate: directCoord,
                suggestedTransport: nil
            )
        }

        // 2. Nếu có chứa URL (maps.app.goo.gl, goo.gl/maps, google.com/maps/dir/..., maps.apple.com)
        if let url = extractFirstURL(from: trimmed) {
            let expandedString: String
            if let expanded = try? await expandShortURL(url) {
                expandedString = expanded
            } else {
                expandedString = url.absoluteString.removingPercentEncoding ?? url.absoluteString
            }

            let modeHint = detectTransportMode(from: expandedString)

            // 2a. Xử lý chuyên biệt URL "Chia sẻ chỉ đường" (/maps/dir/ hoặc daddr= / destination=)
            if isDirectionsURL(expandedString) {
                if let dirDest = try await resolveDirectionsURL(
                    expandedString,
                    fallbackTitle: textHintTitle,
                    modeHint: modeHint,
                    near: regionCenter
                ) {
                    return dirDest
                }
            }

            // 2b. Xử lý URL "Chia sẻ địa điểm" (/maps/place/ hoặc ?q=...)
            if let coord = parsePlaceURLCoordinate(expandedString) {
                let placeTitle = parsePlaceNameFromURL(expandedString) ?? textHintTitle ?? "Địa điểm Google Maps"
                return ResolvedSharedDestination(
                    name: cleanPlaceTitle(placeTitle),
                    coordinate: coord,
                    suggestedTransport: modeHint
                )
            }

            if let queryName = parsePlaceNameFromURL(expandedString) ?? textHintTitle {
                let cleaned = cleanPlaceTitle(queryName)
                let (foundName, coord) = try await searchPlace(query: cleaned, near: regionCenter)
                return ResolvedSharedDestination(
                    name: foundName,
                    coordinate: coord,
                    suggestedTransport: modeHint
                )
            }
        }

        // 3. Nếu Google Maps chỉ gửi text không kèm URL mở rộng được, ưu tiên tìm theo tên đích trích xuất
        let searchQuery = textHintTitle ?? trimmed
        let (foundName, coord) = try await searchPlace(query: searchQuery, near: regionCenter)
        return ResolvedSharedDestination(
            name: foundName,
            coordinate: coord,
            suggestedTransport: nil
        )
    }

    func isGoogleOrAppleMapsLink(_ text: String) -> Bool {
        let low = text.lowercased()
        return low.contains("maps.app.goo.gl") ||
               low.contains("goo.gl/maps") ||
               low.contains("google.com/maps") ||
               low.contains("maps.google.") ||
               low.contains("maps.apple.com")
    }

    func searchPlace(query: String, near center: CLLocationCoordinate2D?) async throws -> (String, CLLocationCoordinate2D) {
        let req = MKLocalSearch.Request()
        req.naturalLanguageQuery = query
        if let c = center {
            req.region = MKCoordinateRegion(center: c, latitudinalMeters: 35_000, longitudinalMeters: 35_000)
        }
        let resp = try await MKLocalSearch(request: req).start()
        guard let item = resp.mapItems.first else {
            throw RoutingError.noRouteFound
        }
        let title = item.name ?? query
        return (title, item.placemark.coordinate)
    }

    // MARK: - Bộ phân tích chuyên sâu cho URL Chỉ đường Google Maps (/maps/dir/)

    private func isDirectionsURL(_ urlString: String) -> Bool {
        let low = urlString.lowercased()
        return low.contains("/maps/dir") ||
               low.contains("daddr=") ||
               low.contains("destination=")
    }

    private func detectTransportMode(from urlString: String) -> TransportType? {
        let low = urlString.lowercased()
        // Google Maps: !3e9 hoặc travelmode=two-wheeler / bicycling => Xe máy
        if low.contains("!3e9") || low.contains("travelmode=two-wheeler") || low.contains("travelmode=motorcycle") || low.contains("dirflg=b") {
            return .motorbike
        }
        // !3e2 hoặc travelmode=walking / dirflg=w => Đi bộ
        if low.contains("!3e2") || low.contains("travelmode=walking") || low.contains("dirflg=w") {
            return .walking
        }
        // !3e0 hoặc travelmode=driving => Giữ nil để ưu tiên lựa chọn hiện tại của người dùng (thường là Xe máy tại VN)
        return nil
    }

    /// Trích xuất chính xác ĐIỂM ĐẾN CUỐI CÙNG của tuyến đường Google Maps
    /// (Tránh lỗi lấy nhầm @lat,lng tâm bản đồ hoặc toạ độ điểm xuất phát!)
    private func resolveDirectionsURL(
        _ urlString: String,
        fallbackTitle: String?,
        modeHint: TransportType?,
        near regionCenter: CLLocationCoordinate2D?
    ) async throws -> ResolvedSharedDestination? {
        // 1. Kiểm tra query param `destination=` hoặc `daddr=` (chuẩn Google Maps Universal Links & Apple Maps)
        if let comps = URLComponents(string: urlString), let items = comps.queryItems {
            for key in ["destination", "daddr"] {
                if let rawDest = items.first(where: { $0.name.lowercased() == key })?.value,
                   !rawDest.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    let cleanDest = rawDest.replacingOccurrences(of: "+", with: " ")
                    if let coord = parseCoordinatePair(in: cleanDest) {
                        return ResolvedSharedDestination(
                            name: fallbackTitle ?? "Điểm đến từ Google Maps",
                            coordinate: coord,
                            suggestedTransport: modeHint
                        )
                    } else {
                        let (name, coord) = try await searchPlace(query: cleanDest, near: regionCenter)
                        return ResolvedSharedDestination(
                            name: fallbackTitle ?? name,
                            coordinate: coord,
                            suggestedTransport: modeHint
                        )
                    }
                }
            }
        }

        // 2. Phân tích các chặng trong đường dẫn `/maps/dir/<Điểm_Đi>/<Điểm_Đến>/...`
        let dirSegmentTitle = extractLastWaypointSegmentFromDirPath(urlString)
        let displayTitle = cleanPlaceTitle(
            (dirSegmentTitle != nil && parseCoordinatePair(in: dirSegmentTitle!) == nil)
                ? dirSegmentTitle!
                : (fallbackTitle ?? "Điểm đến Google Maps")
        )

        // 3. Trong phần `data=...` của `/maps/dir/`, mỗi điểm dừng có cặp `!1d<LNG>!2d<LAT>` (hoặc `!3d<LAT>!4d<LNG>`).
        //    Điểm đầu tiên là Xuất phát, ĐIỂM CUỐI CÙNG luôn là ĐÍCH ĐẾN!
        if let lastDataCoord = extractLastWaypointCoordinateFromDataBlock(urlString) {
            return ResolvedSharedDestination(
                name: displayTitle,
                coordinate: lastDataCoord,
                suggestedTransport: modeHint
            )
        }

        // 4. Nếu chặng cuối trên path `/maps/dir/Origin/10.7725,106.6983` là toạ độ
        if let seg = dirSegmentTitle, let segCoord = parseCoordinatePair(in: seg) {
            return ResolvedSharedDestination(
                name: fallbackTitle ?? "Điểm đến Google Maps",
                coordinate: segCoord,
                suggestedTransport: modeHint
            )
        }

        // 5. Nếu chặng cuối trên path `/maps/dir/Origin/Chợ+Bến+Thành` là tên địa danh
        if let seg = dirSegmentTitle, !seg.isEmpty {
            let cleaned = cleanPlaceTitle(seg)
            let (foundName, coord) = try await searchPlace(query: cleaned, near: regionCenter)
            return ResolvedSharedDestination(
                name: fallbackTitle ?? foundName,
                coordinate: coord,
                suggestedTransport: modeHint
            )
        }

        return nil
    }

    /// Lấy cặp toạ độ CUỐI CÙNG trong chuỗi `!1d<LNG>!2d<LAT>` hoặc `!3d<LAT>!4d<LNG>` của Google Maps
    private func extractLastWaypointCoordinateFromDataBlock(_ urlString: String) -> CLLocationCoordinate2D? {
        // Lưu ý cực kỳ quan trọng: Trong Google Maps `/maps/dir/` protobuf (`!2m2!1d...`), `!1d` là KINH ĐỘ (Longitude), `!2d` là VĨ ĐỘ (Latitude)!
        let dirDataPattern = #"!1d(-?\d{1,3}\.\d+)!2d(-?\d{1,2}\.\d+)"#
        if let regex = try? NSRegularExpression(pattern: dirDataPattern) {
            let nsRange = NSRange(urlString.startIndex..<urlString.endIndex, in: urlString)
            let matches = regex.matches(in: urlString, range: nsRange)
            if let last = matches.last,
               last.numberOfRanges >= 3,
               let rLng = Range(last.range(at: 1), in: urlString),
               let rLat = Range(last.range(at: 2), in: urlString),
               let lng = Double(urlString[rLng]),
               let lat = Double(urlString[rLat]),
               abs(lat) <= 90, abs(lng) <= 180 {
                return CLLocationCoordinate2D(latitude: lat, longitude: lng)
            }
        }

        // Dự phòng cho `!3d<LAT>!4d<LNG>`
        let placePinPattern = #"!3d(-?\d{1,2}\.\d+)!4d(-?\d{1,3}\.\d+)"#
        if let regex = try? NSRegularExpression(pattern: placePinPattern) {
            let nsRange = NSRange(urlString.startIndex..<urlString.endIndex, in: urlString)
            let matches = regex.matches(in: urlString, range: nsRange)
            if let last = matches.last,
               last.numberOfRanges >= 3,
               let rLat = Range(last.range(at: 1), in: urlString),
               let rLng = Range(last.range(at: 2), in: urlString),
               let lat = Double(urlString[rLat]),
               let lng = Double(urlString[rLng]),
               abs(lat) <= 90, abs(lng) <= 180 {
                return CLLocationCoordinate2D(latitude: lat, longitude: lng)
            }
        }

        return nil
    }

    private func extractLastWaypointSegmentFromDirPath(_ urlString: String) -> String? {
        guard let range = urlString.range(of: "/maps/dir/", options: .caseInsensitive) else {
            return nil
        }
        var tail = String(urlString[range.upperBound...])
        if let qIdx = tail.firstIndex(of: "?") {
            tail = String(tail[..<qIdx])
        }
        let rawSegments = tail.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        var waypoints: [String] = []
        for seg in rawSegments {
            let s = seg.trimmingCharacters(in: .whitespacesAndNewlines)
            if s.isEmpty { continue }
            if s.hasPrefix("@") || s.lowercased().hasPrefix("data=") || s.lowercased() == "am=t" {
                break
            }
            let decoded = (s.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? s)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !decoded.isEmpty && decoded != "''" {
                waypoints.append(decoded)
            }
        }
        // Cần ít nhất chặng đích (nếu có >= 2 phần tử thì phần tử cuối là đích; nếu phần tử đầu trống "/maps/dir//Dest" thì phần tử duy nhất cũng là đích)
        return waypoints.last
    }

    /// Trích xuất tên điểm đến từ đoạn văn bản chia sẻ của Google Maps tiếng Việt hoặc tiếng Anh
    private func extractDestinationTitleFromShareText(_ text: String) -> String? {
        // Mẫu tiếng Việt của Google Maps iOS:
        // "Đã chia sẻ tuyến đường\nTừ ... đến Chợ Bến Thành qua Đ. Lê Lợi."
        let viPatterns = [
            #"(?:Từ|từ)\s+.+?\s+đến\s+(.+?)(?:\s+qua\s+|\.\s*$|\n|$)"#,
            #"(?:From|from)\s+.+?\s+to\s+(.+?)(?:\s+via\s+|\.\s*$|\n|$)"#
        ]
        for pat in viPatterns {
            if let regex = try? NSRegularExpression(pattern: pat),
               let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)),
               m.numberOfRanges >= 2,
               let r1 = Range(m.range(at: 1), in: text) {
                let candidate = String(text[r1]).trimmingCharacters(in: CharacterSet(charactersIn: " .,;\n\t"))
                if !candidate.isEmpty && !candidate.lowercased().hasPrefix("http") {
                    return candidate
                }
            }
        }

        // Mẫu chia sẻ Địa điểm: Dòng đầu tiên là tên địa điểm, dòng cuối là URL
        let lines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        if lines.count >= 2 {
            let first = lines[0]
            let low = first.lowercased()
            if !low.hasPrefix("http") &&
               !low.contains("đã chia sẻ tuyến đường") &&
               !low.contains("shared route") &&
               !low.contains("google maps") {
                return first
            }
        }
        return nil
    }

    private func cleanPlaceTitle(_ raw: String) -> String {
        let decoded = raw.replacingOccurrences(of: "+", with: " ")
        let Final = (decoded.removingPercentEncoding ?? decoded).trimmingCharacters(in: .whitespacesAndNewlines)
        // Cắt ngắn nếu địa chỉ quá dài (chỉ lấy phần tên chính dễ đọc trên màn hình)
        let parts = Final.components(separatedBy: ",")
        if parts.count >= 3 {
            return parts.prefix(2).joined(separator: ",").trimmingCharacters(in: .whitespaces)
        }
        return Final
    }

    private func extractFirstURL(from text: String) -> URL? {
        if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            if let found = detector.firstMatch(in: text, options: [], range: range)?.url {
                return found
            }
        }
        return URL(string: text)
    }

    /// Mở rộng link rút gọn `maps.app.goo.gl/...` kể cả khi Google trả về HTTP Redirect hoặc HTML meta refresh
    private func expandShortURL(_ url: URL) async throws -> String {
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 8
        req.setValue(
            "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1",
            forHTTPHeaderField: "User-Agent"
        )
        let (data, response) = try await URLSession.shared.data(for: req)
        if let finalURL = response.url?.absoluteString,
           !finalURL.contains("goo.gl") {
            return finalURL.removingPercentEncoding ?? finalURL
        }
        // Dự phòng: Google đôi khi nhúng URL đầy đủ trong trang HTML trung gian của Firebase Dynamic Links
        if let html = String(data: data, encoding: .utf8) {
            let pat = #"https://(?:www\.)?google\.com/maps/[^"'\s<>]+"#
            if let regex = try? NSRegularExpression(pattern: pat),
               let m = regex.firstMatch(in: html, range: NSRange(html.startIndex..<html.endIndex, in: html)),
               let r = Range(m.range, in: html) {
                let extracted = String(html[r]).replacingOccurrences(of: "&amp;", with: "&")
                return extracted.removingPercentEncoding ?? extracted
            }
        }
        let fallback = response.url?.absoluteString ?? url.absoluteString
        return fallback.removingPercentEncoding ?? fallback
    }

    private func parsePlaceURLCoordinate(_ urlString: String) -> CLLocationCoordinate2D? {
        // Ưu tiên !3dLAT!4dLNG (ghim thực tế của địa điểm)
        let pinPattern = #"!3d(-?\d{1,2}\.\d+)!4d(-?\d{1,3}\.\d+)"#
        if let c = matchLatLng(pattern: pinPattern, in: urlString) {
            return c
        }
        let patterns = [
            #"[?&](?:q|ll|daddr|query|destination|center)=(-?\d{1,2}\.\d+)[,+](-?\d{1,3}\.\d+)"#,
            #"@(-?\d{1,2}\.\d+),(-?\d{1,3}\.\d+)"#
        ]
        for pat in patterns {
            if let c = matchLatLng(pattern: pat, in: urlString) {
                return c
            }
        }
        return nil
    }

    private func parseCoordinatePair(in text: String) -> CLLocationCoordinate2D? {
        let pat = #"^\s*\(?(-?\d{1,2}\.\d+)\s*,\s*(-?\d{1,3}\.\d+)\)?\s*$"#
        return matchLatLng(pattern: pat, in: text)
    }

    private func matchLatLng(pattern: String, in text: String) -> CLLocationCoordinate2D? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let m = regex.firstMatch(in: text, range: nsRange),
              m.numberOfRanges >= 3,
              let r1 = Range(m.range(at: 1), in: text),
              let r2 = Range(m.range(at: 2), in: text),
              let lat = Double(text[r1]),
              let lng = Double(text[r2]),
              abs(lat) <= 90, abs(lng) <= 180 else {
            return nil
        }
        return CLLocationCoordinate2D(latitude: lat, longitude: lng)
    }

    private func parsePlaceNameFromURL(_ urlString: String) -> String? {
        if let comps = URLComponents(string: urlString),
           let items = comps.queryItems {
            for key in ["q", "query", "daddr", "destination"] {
                if let val = items.first(where: { $0.name == key })?.value,
                   !val.isEmpty,
                   parseCoordinatePair(in: val) == nil {
                    return val.replacingOccurrences(of: "+", with: " ")
                }
            }
        }
        let pat = #"/maps/place/([^/@?]+)"#
        if let regex = try? NSRegularExpression(pattern: pat),
           let m = regex.firstMatch(in: urlString, range: NSRange(urlString.startIndex..<urlString.endIndex, in: urlString)),
           let r1 = Range(m.range(at: 1), in: urlString) {
            return String(urlString[r1])
                .replacingOccurrences(of: "+", with: " ")
                .removingPercentEncoding
        }
        return nil
    }
}
