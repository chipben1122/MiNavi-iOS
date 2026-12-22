# Hướng Dẫn Đóng Gói & Cài Đặt MiNavi Lên iPhone + Kết Nối Xiaomi Mi Band 9

Ứng dụng **MiNavi** được thiết kế riêng cho **iPhone (iOS 16+)** kết hợp với vòng đeo tay **Xiaomi Smart Band 9 (Mi Band 9)** (cơ chế hoạt động tương tự *G Navigation*: chạy nền GPS, né đường cao tốc cho xe máy, đọc giọng nói tiếng Việt và đẩy thẻ mũi tên rẽ + khoảng cách + rung cảnh báo trực tiếp lên màn hình AMOLED của Mi Band 9 ngay cả khi khoá màn hình iPhone).

---

## Phần 1: Đóng gói ra file `MiNavi-iOS.ipa` từ máy Windows (Miễn phí 100%)

Vì Apple chỉ cho phép biên dịch mã nguồn iOS trên macOS, dự án đã tích hợp sẵn **GitHub Actions** để máy chủ macOS của GitHub tự động build file `.ipa` cho bạn trong ~2 phút:

1. Đăng nhập vào [GitHub.com](https://github.com) và tạo một kho chứa mới (Repository, có thể để **Public** để không giới hạn phút build miễn phí), ví dụ đặt tên `MiBandNavi`.
2. Mở PowerShell tại thư mục `d:\Antigravity\MiBandNavi` và đẩy code lên:
   ```powershell
   git init
   git add .
   git commit -m "Initial MiNavi iOS + Mi Band 9 app"
   git branch -M main
   git remote add origin https://github.com/<TEN_GITHUB_CUA_BAN>/MiBandNavi.git
   git push -u origin main
   ```
3. Trên trang GitHub của dự án, bấm vào tab **Actions** → chọn workflow **Build MiNavi iOS IPA**.
4. Chờ khoảng 2–3 phút tới khi hiện dấu tích xanh **✓**, kéo xuống mục **Artifacts** và bấm tải file **`MiNavi-iOS-IPA`** (giải nén ra sẽ được file **`MiNavi-iOS.ipa`**).

---

## Phần 2: Cài `MiNavi-iOS.ipa` vào iPhone của vợ từ máy Windows

Bạn dùng phần mềm **Sideloadly** (hoặc **AltStore** nếu muốn tự gia hạn qua Wi-Fi):

1. Cài **iTunes** và **iCloud** bản cài đặt trực tiếp của Apple trên Windows (không dùng bản từ Microsoft Store), sau đó tải [Sideloadly](https://sideloadly.io/).
2. Trên iPhone của vợ: vào **Cài đặt → Quyền riêng tư & Bảo mật → Chế độ nhà phát triển (Developer Mode)** → Bật lên (nếu chưa bật).
3. Cắm cáp nối iPhone vào máy Windows, bấm *Tin cậy (Trust)* trên màn hình iPhone.
4. Mở **Sideloadly**:
   - Kéo file **`MiNavi-iOS.ipa`** thả vào ô IPA trong Sideloadly.
   - Nhập Apple ID (có thể dùng Apple ID miễn phí bình thường).
   - Bấm **Start** → chờ 30 giây là biểu tượng **MiNavi** xuất hiện trên màn hình chính iPhone!
5. Lần đầu mở trên iPhone: vào **Cài đặt → Cài đặt chung → Quản lý VPN & Thiết bị** → Chọn Apple ID vừa ký → bấm **Tin cậy (Trust)**.

*(Mẹo: Nếu dùng tài khoản Apple miễn phí, sau 7 ngày bạn chỉ cần cắm lại hoặc bật tính năng **Wi-Fi Refresh** trong Sideloadly / AltStore để tự động gia hạn ở nhà mà không mất dữ liệu địa điểm đã lưu).*

---

## Phần 3: Kết nối với Xiaomi Mi Band 9 (Chỉ làm 1 lần duy nhất)

1. Mở ứng dụng **MiNavi** trên iPhone:
   - Bấm **Cho phép Thông báo (Allow Notifications)**.
   - Khi hỏi quyền Vị trí: chọn *Cho phép khi dùng ứng dụng*, sau đó vào **Cài đặt iPhone → MiNavi → Vị trí → chọn "Luôn luôn (Always)"** (để khi vợ khoá màn hình bỏ điện thoại vào túi xách/cốp xe, GPS vẫn chạy ngầm và báo rẽ lên cổ tay).
2. Mở ứng dụng **Mi Fitness** trên iPhone (đảm bảo Mi Band 9 đang kết nối Bluetooth):
   - Vào tab **Thiết bị (Device)** → **Thông báo và cuộc gọi** → **Thông báo ứng dụng (App notifications)**.
   - Bật công tắc **Thông báo ứng dụng**.
   - Kéo xuống dưới cùng, **BẬT công tắc mục `Khác (Other)`** (hoặc bật riêng *MiNavi* nếu xuất hiện).
3. Quay lại app **MiNavi**, bấm biểu tượng đồng hồ màu xanh ở góc trên bên phải → bấm nút **"Gửi thử chỉ đường lên Mi Band 9 (sau 2 giây)"**:
   - Sau 2 giây, chiếc **Mi Band 9** trên cổ tay sẽ rung lên và hiện rõ:
     `⬅️ 50m • Rẽ trái` — `Vào đường Lê Lợi`!

---

## Các tính năng thiết kế riêng cho vợ bạn sử dụng hằng ngày
- **Nhận "Chia sẻ chỉ đường" trực tiếp từ Google Maps (iOS Share Sheet):**
  1. Vợ bạn cứ tìm đường quen thuộc trong **Google Maps** như mọi khi.
  2. Bấm nút `...` → chọn **Chia sẻ chỉ đường** (hoặc bấm nút **Chia sẻ** ở trang địa điểm).
  3. Chạm vào biểu tượng **MiNavi Chỉ đường** trên thanh chia sẻ của iPhone → **MiNavi** sẽ tự động mở lên, trích xuất đúng điểm đích từ tuyến đường của Google Maps và **bắt đầu phát ngay chỉ đường sang Mi Band 9**!
  *(Lưu ý nhỏ khi cài bằng Sideloadly: Trong phần Advanced Options của Sideloadly, nhớ **không** tích ô "Remove PlugIns / App Extensions" để giữ tiện ích nút Chia sẻ này).*
- **Mặc định chế độ Xe máy (Né Cao Tốc):** Tự động ưu tiên tuyến đường tránh đường cao tốc (`CT`, đường cấm xe 2 bánh).
- **1 chạm "Dán link Zalo/Maps":** Khi bạn gửi một vị trí Google Maps cho vợ qua Zalo/Messenger, vợ chỉ cần bấm *Sao chép liên kết*, mở MiNavi bấm nút **Dán link Zalo/Maps** là lên đường ngay.
- **Lưu địa điểm 1 chạm (`⭐`):** Bấm ngôi sao để lưu *Nhà mình*, *Công ty*, *Chợ/Siêu thị* thành nút bấm nhanh ngay đầu màn hình.
- **Nút "Thử lên Band" (Mô phỏng tại nhà):** Cho phép chạy giả lập lộ trình ngay khi ngồi ở nhà để kiểm tra toàn bộ các khúc cua hiện lên Mi Band 9 trước khi ra đường.
