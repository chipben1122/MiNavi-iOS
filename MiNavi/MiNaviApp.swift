import SwiftUI

@main
struct MiNaviApp: App {
    init() {
        // Khởi tạo sớm delegate ANCS để thông báo luôn đẩy sang Mi Band 9 kể cả khi app đang mở
        _ = MiBandNotificationManager.shared
    }

    var body: some Scene {
        WindowGroup {
            MainNavigationView()
        }
    }
}
