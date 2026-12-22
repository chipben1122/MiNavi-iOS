import SwiftUI
import CoreLocation

/// Màn hình hướng dẫn & bấm nút kiểm thử rung chỉ đường trực tiếp lên Xiaomi Smart Band 9
struct MiBandSetupSheet: View {
    @ObservedObject var bandManager = MiBandNotificationManager.shared
    let locationStatus: CLAuthorizationStatus
    let onRequestPermissions: () -> Void

    @Environment(\.dismiss) private var dismiss
    @AppStorage("minavi.autostart_share") private var autoStartFromShare: Bool = true
    @State private var testSentBanner: Bool = false

    private var isLocationAlways: Bool {
        locationStatus == .authorizedAlways
    }

    private var isLocationGranted: Bool {
        locationStatus == .authorizedAlways || locationStatus == .authorizedWhenInUse
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Header Card
                    HStack(spacing: 14) {
                        ZStack {
                            Circle()
                                .fill(Color.green.opacity(0.15))
                                .frame(width: 54, height: 54)
                            Image(systemName: "applewatch.radiowaves.left.and.right")
                                .font(.system(size: 24, weight: .semibold))
                                .foregroundColor(.green)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Kết nối Xiaomi Mi Band 9")
                                .font(.headline)
                            Text("Đồng bộ mũi tên rẽ, khoảng cách & rung cảnh báo lên cổ tay ngay cả khi khoá màn hình iPhone.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding()
                    .background(Color(.secondarySystemGroupedBackground))
                    .cornerRadius(16)

                    // Nút Test thực tế lên cổ tay
                    VStack(alignment: .leading, spacing: 10) {
                        Button {
                            bandManager.requestPermission()
                            bandManager.sendTestAlertToMiBand(delaySeconds: 2.0)
                            withAnimation { testSentBanner = true }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
                                withAnimation { testSentBanner = false }
                            }
                        } label: {
                            HStack {
                                Image(systemName: "bell.and.waves.left.and.right.fill")
                                Text("Gửi thử chỉ đường lên Mi Band 9 (sau 2 giây)")
                                    .fontWeight(.semibold)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color.green)
                            .foregroundColor(.white)
                            .cornerRadius(14)
                        }

                        if testSentBanner {
                            Label("Đã gửi! Hãy nhìn lên màn hình Mi Band 9 trên cổ tay (⬅️ 50m • Rẽ trái).", systemImage: "checkmark.circle.fill")
                                .font(.caption)
                                .foregroundColor(.green)
                                .padding(.horizontal, 4)
                        }
                    }

                    // Trạng thái quyền trên iPhone
                    VStack(alignment: .leading, spacing: 12) {
                        Text("1. Quyền trên iPhone")
                            .font(.subheadline.bold())

                        statusRow(
                            ok: bandManager.isAuthorized,
                            title: "Quyền Thông báo (Notifications)",
                            subtitle: bandManager.isAuthorized ? "Đã bật — Sẵn sàng truyền qua Bluetooth ANCS" : "Chưa bật — Cần cấp quyền để đẩy lên Mi Band 9"
                        )

                        statusRow(
                            ok: isLocationAlways,
                            warning: isLocationGranted && !isLocationAlways,
                            title: "Quyền Vị trí chạy nền (Luôn luôn / Always)",
                            subtitle: isLocationAlways
                                ? "Đã bật 'Luôn luôn' — Tắt màn hình bỏ túi vẫn chỉ đường chuẩn"
                                : "Nên chọn 'Luôn luôn (Always)' trong Cài đặt iPhone để tắt màn hình vẫn báo rẽ"
                        )

                        if !bandManager.isAuthorized || !isLocationAlways {
                            HStack(spacing: 10) {
                                Button("Cấp quyền ngay") {
                                    onRequestPermissions()
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.green)

                                Button("Mở Cài đặt iPhone") {
                                    if let url = URL(string: UIApplication.openSettingsURLString) {
                                        UIApplication.shared.open(url)
                                    }
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                    .padding()
                    .background(Color(.secondarySystemGroupedBackground))
                    .cornerRadius(16)

                    // Hướng dẫn 1 lần duy nhất trong Mi Fitness (y hệt G Navigation)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("2. Cài đặt 1 lần trong app Mi Fitness")
                            .font(.subheadline.bold())

                        stepItem(num: "1", text: "Mở app **Mi Fitness** trên iPhone, đảm bảo Mi Band 9 đang kết nối Bluetooth.")
                        stepItem(num: "2", text: "Vào tab **Thiết bị** → **Thông báo và cuộc gọi** → **Thông báo ứng dụng**.")
                        stepItem(num: "3", text: "Bật công tắc **Thông báo ứng dụng**, kéo xuống cuối bật mục **Khác (Other)** (hoặc chọn **MiNavi** nếu có trong danh sách).")
                        stepItem(num: "4", text: "Tắt chế độ *Không làm phiền (DND)* trên vòng đeo tay khi lái xe để Mi Band 9 luôn rung báo rẽ.")
                    }
                    .padding()
                    .background(Color(.secondarySystemGroupedBackground))
                    .cornerRadius(16)

                    // Hướng dẫn nhận Chia sẻ chỉ đường trực tiếp từ Google Maps
                    VStack(alignment: .leading, spacing: 10) {
                        Text("3. Nhận Chia sẻ chỉ đường từ Google Maps")
                            .font(.subheadline.bold())

                        stepItem(num: "1", text: "Mở **Google Maps**, tìm địa điểm hoặc bấm **Đường đi** → bấm dấu `...` → chọn **Chia sẻ chỉ đường** (hoặc **Chia sẻ địa điểm**).")
                        stepItem(num: "2", text: "Trên bảng chia sẻ của iPhone, chọn biểu tượng **MiNavi Chỉ đường**.")
                        stepItem(num: "3", text: "MiNavi sẽ tự mở ra, lấy đúng điểm đích của Google Maps và phát chỉ đường sang **Mi Band 9**!")

                        Divider().padding(.vertical, 4)

                        Toggle(isOn: $autoStartFromShare) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Tự động chạy dẫn đường ngay khi nhận từ Google Maps")
                                    .font(.subheadline.weight(.medium))
                                Text("Không cần bấm thêm nút Bắt đầu — khoá máy đi luôn")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        .tint(.green)
                    }
                    .padding()
                    .background(Color(.secondarySystemGroupedBackground))
                    .cornerRadius(16)
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Thiết lập Mi Band 9")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Đóng") { dismiss() }
                }
            }
            .onAppear {
                bandManager.refreshAuthorizationStatus()
            }
        }
    }

    private func statusRow(ok: Bool, warning: Bool = false, title: String, subtitle: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: ok ? "checkmark.circle.fill" : (warning ? "exclamationmark.triangle.fill" : "xmark.circle.fill"))
                .foregroundColor(ok ? .green : (warning ? .orange : .red))
                .font(.system(size: 18))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.medium))
                Text(subtitle).font(.caption).foregroundColor(.secondary)
            }
        }
    }

    private func stepItem(num: String, text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(num)
                .font(.caption.bold())
                .frame(width: 22, height: 22)
                .background(Color.green.opacity(0.18))
                .foregroundColor(.green)
                .clipShape(Circle())
            Text(text)
                .font(.footnote)
                .foregroundColor(.primary)
        }
    }
}
