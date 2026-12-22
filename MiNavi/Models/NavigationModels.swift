import Foundation
import CoreLocation
import MapKit

/// Phương tiện di chuyển
enum TransportType: String, CaseIterable, Identifiable, Codable {
    case motorbike = "motorbike"
    case car = "car"
    case walking = "walking"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .motorbike: return "Xe máy"
        case .car: return "Ô tô"
        case .walking: return "Đi bộ"
        }
    }

    var icon: String {
        switch self {
        case .motorbike: return "bicycle" // SF Symbol gần gũi cho xe 2 bánh
        case .car: return "car.fill"
        case .walking: return "figure.walk"
        }
    }

    /// Khoảng cách báo chuẩn bị rẽ trên Mi Band 9 (mét)
    var prepareAlertDistance: CLLocationDistance {
        switch self {
        case .motorbike: return 220
        case .car: return 380
        case .walking: return 80
        }
    }

    /// Khoảng cách báo rẽ ngay trên Mi Band 9 (mét)
    var immediateAlertDistance: CLLocationDistance {
        switch self {
        case .motorbike: return 55
        case .car: return 90
        case .walking: return 25
        }
    }
}

/// Hướng rẽ chuẩn hoá để hiển thị mũi tên to rõ trên màn hình Mi Band 9 (192x490 AMOLED)
enum ManeuverDirection: String {
    case straight
    case slightLeft
    case left
    case sharpLeft
    case slightRight
    case right
    case sharpRight
    case uTurn
    case roundabout
    case arrive

    /// Ký hiệu mũi tên Unicode hiển thị sắc nét trên font mặc định của Mi Band 9
    var bandEmoji: String {
        switch self {
        case .straight:    return "⬆️"
        case .slightLeft:  return "↖️"
        case .left:        return "⬅️"
        case .sharpLeft:   return "↙️"
        case .slightRight: return "↗️"
        case .right:       return "➡️"
        case .sharpRight:  return "↘️"
        case .uTurn:       return "↩️"
        case .roundabout:  return "🔄"
        case .arrive:      return "🏁"
        }
    }

    var sfSymbol: String {
        switch self {
        case .straight:    return "arrow.up"
        case .slightLeft:  return "arrow.up.left"
        case .left:        return "arrow.turn.up.left"
        case .sharpLeft:   return "arrow.down.left"
        case .slightRight: return "arrow.up.right"
        case .right:       return "arrow.turn.up.right"
        case .sharpRight:  return "arrow.down.right"
        case .uTurn:       return "arrow.uturn.down"
        case .roundabout:  return "arrow.triangle.2.circlepath"
        case .arrive:      return "flag.checkered"
        }
    }

    var shortActionText: String {
        switch self {
        case .straight:    return "Đi thẳng"
        case .slightLeft:  return "Chếch trái"
        case .left:        return "Rẽ trái"
        case .sharpLeft:   return "Ngoặt trái"
        case .slightRight: return "Chếch phải"
        case .right:       return "Rẽ phải"
        case .sharpRight:  return "Ngoặt phải"
        case .uTurn:       return "Quay đầu"
        case .roundabout:  return "Vào vòng xuyến"
        case .arrive:      return "Đến nơi"
        }
    }

    /// Phân tích câu hướng dẫn tiếng Việt / tiếng Anh từ MapKit thành hướng rẽ chuẩn
    static func parse(from instruction: String, isLastStep: Bool = false) -> ManeuverDirection {
        if isLastStep {
            let low = instruction.lowercased()
            if low.contains("đích") || low.contains("đến") || low.contains("destination") || low.contains("arrive") {
                return .arrive
            }
        }
        let s = instruction.lowercased()
        if s.contains("quay đầu") || s.contains("u-turn") || s.contains("uturn") {
            return .uTurn
        }
        if s.contains("vòng xuyến") || s.contains("bùng binh") || s.contains("roundabout") {
            return .roundabout
        }
        if s.contains("ngoặt gấp sang trái") || s.contains("sharp left") {
            return .sharpLeft
        }
        if s.contains("ngoặt gấp sang phải") || s.contains("sharp right") {
            return .sharpRight
        }
        if s.contains("chếch sang trái") || s.contains("nhẹ sang trái") || s.contains("slight left") || s.contains("keep left") || s.contains("đi về phía bên trái") {
            return .slightLeft
        }
        if s.contains("chếch sang phải") || s.contains("nhẹ sang phải") || s.contains("slight right") || s.contains("keep right") || s.contains("đi về phía bên phải") {
            return .slightRight
        }
        if s.contains("rẽ trái") || s.contains("sang trái") || s.contains("turn left") {
            return .left
        }
        if s.contains("rẽ phải") || s.contains("sang phải") || s.contains("turn right") {
            return .right
        }
        return .straight
    }
}

/// Một chặng chỉ đường đã chuẩn hoá
struct NavStep: Identifiable {
    let id = UUID()
    let index: Int
    let instruction: String
    let streetName: String
    let distance: CLLocationDistance
    let direction: ManeuverDirection
    let targetCoordinate: CLLocationCoordinate2D
    let polylineCoordinates: [CLLocationCoordinate2D]
}

/// Địa điểm lưu sẵn (Về nhà, Cơ quan, Yêu thích)
struct SavedPlace: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var subtitle: String
    var icon: String
    var latitude: Double
    var longitude: Double

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

/// Tiện ích định dạng khoảng cách & thời gian gọn gàng cho mặt đồng hồ nhỏ
enum NavFormatter {
    static func distance(_ meters: CLLocationDistance) -> String {
        if meters < 15 {
            return "Ngay đây"
        }
        if meters < 1000 {
            let rounded = Int((meters / 10.0).rounded() * 10)
            return "\(max(10, rounded))m"
        }
        let km = meters / 1000.0
        if km < 10 {
            return String(format: "%.1f km", km)
        }
        return String(format: "%.0f km", km)
    }

    static func eta(_ seconds: TimeInterval) -> String {
        let mins = max(1, Int((seconds / 60.0).rounded()))
        if mins < 60 {
            return "\(mins) phút"
        }
        let h = mins / 60
        let m = mins % 60
        return m > 0 ? "\(h)g \(m)p" : "\(h) giờ"
    }
}
