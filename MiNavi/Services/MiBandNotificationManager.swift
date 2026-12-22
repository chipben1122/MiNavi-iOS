import Foundation
import Combine
import UserNotifications
import UIKit

/// Quản lý đẩy chỉ đường sang Xiaomi Smart Band 9 (Mi Band 9) qua giao thức iOS ANCS -> Mi Fitness.
///
/// LƯU Ý KỸ THUẬT QUAN TRỌNG TRÊN iOS + MI BAND 9:
/// 1. Apple ANCS (Apple Notification Center Service) CHỈ bắn gói tin BLE sang Mi Band 9 khi
///    thông báo được đưa vào Notification Center (`.list`). Nếu app đang mở sáng màn hình mà
///    `willPresent` không trả về `.list`, Mi Band 9 sẽ KHÔNG rung.
/// 2. Để không làm rác màn hình khoá iPhone với hàng chục thông báo cũ, ta xoá thông báo chỉ đường
///    trước đó và luân phiên 2 ID (`minavi.turn.0` / `minavi.turn.1`) để ANCS luôn kích hoạt nhịp rung mới.
final class MiBandNotificationManager: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = MiBandNotificationManager()

    @Published var isAuthorized: Bool = false
    private var toggleIndex: Int = 0
    private var lastSentSignature: String = ""
    private var lastSentTime: Date = .distantPast

    private let slotIDs = ["minavi.turn.0", "minavi.turn.1"]

    private override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
        refreshAuthorizationStatus()
    }

    func requestPermission() {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound, .badge]) { [weak self] granted, _ in
            DispatchQueue.main.async {
                self?.isAuthorized = granted
            }
        }
    }

    func refreshAuthorizationStatus() {
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            DispatchQueue.main.async {
                self?.isAuthorized = (settings.authorizationStatus == .authorized ||
                                      settings.authorizationStatus == .provisional)
            }
        }
    }

    /// Gửi thẻ chỉ đường tối ưu riêng cho màn hình dọc AMOLED 192x490 của Mi Band 9
    func pushTurnToMiBand(
        direction: ManeuverDirection,
        distanceMeters: Double,
        streetOrInstruction: String,
        remainingSummary: String? = nil,
        urgent: Bool = false,
        force: Bool = false
    ) {
        let distText = NavFormatter.distance(distanceMeters)
        let title: String
        if direction == .arrive {
            title = "🏁 ĐÃ ĐẾN NƠI!"
        } else if urgent {
            title = "\(direction.bandEmoji) \(direction.shortActionText.uppercased()) (\(distText))"
        } else {
            title = "\(direction.bandEmoji) \(distText) • \(direction.shortActionText)"
        }

        var body = streetOrInstruction.trimmingCharacters(in: .whitespacesAndNewlines)
        if body.isEmpty {
            body = direction.shortActionText
        }
        if let summary = remainingSummary, !summary.isEmpty {
            body += "\n\(summary)"
        }

        // Chống gửi trùng liên tục làm rung cổ tay quá nhiều
        let signature = "\(title)|\(streetOrInstruction)"
        let now = Date()
        if !force && signature == lastSentSignature && now.timeIntervalSince(lastSentTime) < 8.0 {
            return
        }
        lastSentSignature = signature
        lastSentTime = now

        sendANCSNotification(title: title, body: body, playSound: urgent)
    }

    /// Gửi thông báo trạng thái ngắn (ví dụ: Đang tính lại đường, Bắt đầu dẫn đường)
    func pushStatusToMiBand(title: String, body: String) {
        sendANCSNotification(title: title, body: body, playSound: true)
    }

    /// Nút kiểm thử kết nối trực tiếp lên Mi Band 9 (có trễ 2 giây tuỳ chọn để người dùng thử cả khi khoá máy)
    func sendTestAlertToMiBand(delaySeconds: TimeInterval = 1.5) {
        let center = UNUserNotificationCenter.current()
        center.removeDeliveredNotifications(withIdentifiers: slotIDs)

        let content = UNMutableNotificationContent()
        content.title = "⬅️ 50m • Rẽ trái"
        content.body = "Vào đường Lê Lợi\nCòn 1.8 km • 5 phút (Kết nối Mi Band 9 thành công!)"
        content.sound = .default
        if #available(iOS 15.0, *) {
            content.interruptionLevel = .timeSensitive
        }

        toggleIndex = (toggleIndex + 1) % slotIDs.count
        let id = slotIDs[toggleIndex]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(0.5, delaySeconds), repeats: false)
        let req = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        center.add(req)
    }

    func clearNavigationNotifications() {
        let center = UNUserNotificationCenter.current()
        center.removeDeliveredNotifications(withIdentifiers: slotIDs)
        center.removePendingNotificationRequests(withIdentifiers: slotIDs)
        lastSentSignature = ""
    }

    private func sendANCSNotification(title: String, body: String, playSound: Bool) {
        let center = UNUserNotificationCenter.current()
        // Xoá thẻ cũ trên màn hình khoá để luôn chỉ có 1 thẻ chỉ đường duy nhất
        center.removeDeliveredNotifications(withIdentifiers: slotIDs)

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        // Lưu ý: Trên iOS + Mi Fitness, có sound = .default giúp ANCS luôn đánh dấu sự kiện rung mới trên Mi Band 9
        content.sound = playSound ? .default : .default
        if #available(iOS 15.0, *) {
            content.interruptionLevel = .timeSensitive
        }

        toggleIndex = (toggleIndex + 1) % slotIDs.count
        let nextID = slotIDs[toggleIndex]

        // Trigger nil = phát ngay lập tức xuống Notification Center & BLE ANCS
        let request = UNNotificationRequest(identifier: nextID, content: content, trigger: nil)
        center.add(request)
    }

    // MARK: - UNUserNotificationCenterDelegate

    /// BẮT BUỘC trả về `.list` để khi màn hình iPhone đang mở app, ANCS vẫn đẩy thông báo sang Mi Band 9!
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }
}
