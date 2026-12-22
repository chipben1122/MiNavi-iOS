import SwiftUI
import MapKit
import UIKit

/// Giao diện chính của ứng dụng: Tìm kiếm nhanh, Dán link Zalo/Google Maps, Địa điểm 1 chạm cho vợ, và HUD Dẫn đường
struct MainNavigationView: View {
    @StateObject private var engine = NavigationEngine()
    @StateObject private var searchService = LocationSearchService()
    @StateObject private var savedStore = SavedPlacesStore()
    @ObservedObject private var voiceService = VoiceGuidanceService.shared

    @AppStorage("minavi.autostart_share") private var autoStartFromShare: Bool = true
    @State private var selectedTransport: TransportType = .motorbike
    @State private var recenterTrigger: Int = 0
    @State private var showMiBandSheet: Bool = false
    @State private var showSavePlaceAlert: Bool = false
    @State private var customPlaceName: String = ""
    @State private var toastMessage: String?
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        ZStack {
            // Lớp nền: Bản đồ toàn màn hình
            RouteMapView(
                polyline: engine.activeRoute?.polyline,
                destinationCoordinate: engine.activeRoute?.destinationCoordinate,
                destinationTitle: engine.activeRoute?.destinationName,
                userLocation: engine.userLocation,
                isNavigating: engine.isNavigating,
                recenterTrigger: $recenterTrigger
            )
            .ignoresSafeArea()
            .onTapGesture {
                isSearchFocused = false
            }

            // Lớp giao diện điều khiển
            VStack(spacing: 0) {
                if engine.isNavigating {
                    activeNavigationTopHUD
                } else {
                    idleSearchHeader
                }

                Spacer()

                // Các nút nổi bên phải (Định vị lại, Loa giọng nói, Cài đặt Mi Band 9)
                HStack {
                    if engine.isNavigating {
                        speedometerBadge
                    }
                    Spacer()
                    floatingControlButtons
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)

                // Thẻ thông tin lộ trình / Điều khiển bên dưới
                if engine.isNavigating {
                    activeNavigationBottomBar
                } else if let route = engine.activeRoute {
                    routePreviewCard(route)
                }
            }

            // Loading spinner khi đang tính đường
            if engine.isCalculating {
                ProgressView("Đang tìm đường tốt nhất...")
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
                    .background(.ultraThinMaterial)
                    .cornerRadius(14)
                    .shadow(radius: 6)
            }

            // Toast thông báo ngắn
            if let toast = toastMessage {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.footnote.weight(.medium))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color.black.opacity(0.82))
                        .foregroundColor(.white)
                        .clipShape(Capsule())
                        .padding(.bottom, 150)
                }
                .transition(.opacity)
            }
        }
        .onAppear {
            engine.requestPermissions()
            engine.startLocationPreview()
        }
        .onOpenURL { incomingURL in
            handleIncomingDeepLink(incomingURL)
        }
        .onChange(of: engine.userLocation) { newLoc in
            if let coord = newLoc?.coordinate {
                searchService.updateBiasRegion(center: coord)
            }
        }
        .onChange(of: engine.errorMessage) { err in
            if let err = err {
                showToast(err)
            }
        }
        .sheet(isPresented: $showMiBandSheet) {
            MiBandSetupSheet(
                locationStatus: engine.authorizationStatus,
                onRequestPermissions: { engine.requestPermissions() }
            )
        }
        .alert("Lưu địa điểm quen thuộc", isPresented: $showSavePlaceAlert) {
            TextField("Tên gọi (VD: Nhà mình, Công ty, Chợ...)", text: $customPlaceName)
            Button("Lưu") {
                saveCurrentDestination()
            }
            Button("Huỷ", role: .cancel) {}
        } message: {
            Text("Lưu lại để lần sau chỉ cần bấm 1 chạm là dẫn đường ngay.")
        }
    }

    // MARK: - 1. Giao diện Tìm kiếm & Địa điểm 1 chạm (Khi chưa chạy)

    private var idleSearchHeader: some View {
        VStack(spacing: 10) {
            // Ô tìm kiếm + Nút Mi Band 9
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.green)
                    TextField("Tìm nơi đến hoặc dán link Google Maps...", text: $searchService.query)
                        .focused($isSearchFocused)
                        .submitLabel(.search)
                        .onSubmit {
                            submitRawSearch(searchService.query)
                        }
                    if !searchService.query.isEmpty {
                        Button {
                            searchService.query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .background(Color(.systemBackground))
                .cornerRadius(14)
                .shadow(color: .black.opacity(0.12), radius: 6, y: 3)

                Button {
                    showMiBandSheet = true
                } label: {
                    Image(systemName: "applewatch.radiowaves.left.and.right")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 44, height: 44)
                        .background(Color.green)
                        .cornerRadius(14)
                        .shadow(color: .black.opacity(0.15), radius: 5, y: 2)
                }
            }

            // Chọn phương tiện + Nút dán nhanh link từ Zalo/Clipboard
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(TransportType.allCases) { mode in
                        let active = (selectedTransport == mode)
                        Button {
                            selectedTransport = mode
                            if let route = engine.activeRoute {
                                Task {
                                    await engine.previewRoute(
                                        to: route.destinationCoordinate,
                                        name: route.destinationName,
                                        transport: mode
                                    )
                                }
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: mode.icon)
                                Text(mode.title)
                            }
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(active ? Color.green : Color(.systemBackground))
                            .foregroundColor(active ? .white : .primary)
                            .clipShape(Capsule())
                            .shadow(color: .black.opacity(0.08), radius: 3, y: 1)
                        }
                    }

                    Button {
                        pasteAndNavigateFromClipboard()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "doc.on.clipboard.fill")
                            Text("Dán link Zalo/Maps")
                        }
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color(.systemBackground))
                        .foregroundColor(.green)
                        .clipShape(Capsule())
                        .shadow(color: .black.opacity(0.08), radius: 3, y: 1)
                    }
                }
                .padding(.horizontal, 2)
            }

            // Thanh địa điểm lưu sẵn 1 chạm (Về nhà, Cơ quan...)
            if !savedStore.places.isEmpty && !isSearchFocused {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(savedStore.places) { place in
                            Button {
                                isSearchFocused = false
                                Task {
                                    await engine.previewRoute(
                                        to: place.coordinate,
                                        name: place.name,
                                        transport: selectedTransport
                                    )
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: place.icon)
                                        .foregroundColor(.green)
                                    Text(place.name)
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(.primary)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(Color(.systemBackground).opacity(0.95))
                                .clipShape(Capsule())
                                .shadow(color: .black.opacity(0.08), radius: 3, y: 1)
                            }
                            .contextMenu {
                                Button(role: .destructive) {
                                    savedStore.removePlace(place)
                                } label: {
                                    Label("Xoá địa điểm này", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }

            // Danh sách gợi ý địa chỉ khi đang gõ
            if isSearchFocused && !searchService.suggestions.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(searchService.suggestions.enumerated()), id: \.offset) { idx, item in
                        Button {
                            selectSuggestion(item)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "mappin.circle.fill")
                                    .foregroundColor(.green)
                                    .font(.system(size: 20))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundColor(.primary)
                                        .lineLimit(1)
                                    if !item.subtitle.isEmpty {
                                        Text(item.subtitle)
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                        }
                        if idx < searchService.suggestions.count - 1 {
                            Divider().padding(.leading, 46)
                        }
                    }
                }
                .background(Color(.systemBackground))
                .cornerRadius(14)
                .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
    }

    // MARK: - 2. Thẻ xem trước lộ trình trước khi bấm chạy

    private func routePreviewCard(_ route: CalculatedRoute) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(route.destinationName)
                        .font(.headline)
                        .lineLimit(2)
                    HStack(spacing: 10) {
                        Label(NavFormatter.eta(route.expectedTravelTime), systemImage: "clock.fill")
                            .foregroundColor(.green)
                            .font(.subheadline.bold())
                        Text("•")
                            .foregroundColor(.secondary)
                        Text(NavFormatter.distance(route.totalDistance))
                            .font(.subheadline.weight(.medium))
                            .foregroundColor(.secondary)
                        if selectedTransport == .motorbike {
                            Text("• Né cao tốc")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Color.green.opacity(0.15))
                                .foregroundColor(.green)
                                .clipShape(Capsule())
                        }
                    }
                }
                Spacer()

                Button {
                    customPlaceName = route.destinationName
                    showSavePlaceAlert = true
                } label: {
                    Image(systemName: "star.circle.fill")
                        .font(.system(size: 28))
                        .foregroundColor(.orange)
                }

                Button {
                    engine.clearRoute()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 28))
                        .foregroundColor(.secondary.opacity(0.7))
                }
            }

            if route.avoidedExpresswayWarning {
                Label("Lưu ý: Tuyến đường này có đoạn quốc lộ lớn, hãy chú ý biển báo làn xe máy.", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundColor(.orange)
            }

            HStack(spacing: 10) {
                Button {
                    engine.startSimulation()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "applewatch")
                        Text("Thử lên Band")
                            .fontWeight(.semibold)
                    }
                    .font(.subheadline)
                    .padding(.vertical, 14)
                    .padding(.horizontal, 14)
                    .background(Color.green.opacity(0.14))
                    .foregroundColor(.green)
                    .cornerRadius(14)
                }

                Button {
                    engine.startRealNavigation()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "location.north.line.fill")
                        Text("BẮT ĐẦU DẪN ĐƯỜNG")
                            .fontWeight(.bold)
                    }
                    .font(.subheadline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color.green)
                    .foregroundColor(.white)
                    .cornerRadius(14)
                }
            }
        }
        .padding(16)
        .background(Color(.systemBackground))
        .cornerRadius(22)
        .shadow(color: .black.opacity(0.16), radius: 12, y: -2)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    // MARK: - 3. Giao diện HUD to rõ khi đang lái xe (Đồng bộ Mi Band 9)

    private var activeNavigationTopHUD: some View {
        VStack(spacing: 0) {
            if let step = engine.currentStep {
                HStack(spacing: 16) {
                    Image(systemName: step.direction.sfSymbol)
                        .font(.system(size: 36, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 56, height: 56)
                        .background(Color.white.opacity(0.18))
                        .cornerRadius(14)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(NavFormatter.distance(engine.distanceToNextTurn))
                                .font(.system(size: 30, weight: .heavy, design: .rounded))
                                .foregroundColor(.white)
                            if engine.isSimulating {
                                Text("MÔ PHỎNG")
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.orange)
                                    .foregroundColor(.white)
                                    .cornerRadius(6)
                            }
                        }
                        Text(step.streetName)
                            .font(.headline)
                            .foregroundColor(.white.opacity(0.95))
                            .lineLimit(2)
                    }
                    Spacer()
                }
                .padding(16)
                .background(Color(red: 0.08, green: 0.48, blue: 0.23))
            }

            if let next = engine.nextStepAfterCurrent {
                HStack(spacing: 8) {
                    Text("Tiếp theo:")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.85))
                    Image(systemName: next.direction.sfSymbol)
                        .font(.caption.bold())
                        .foregroundColor(.white)
                    Text(next.streetName)
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color(red: 0.06, green: 0.36, blue: 0.17))
            }
        }
        .cornerRadius(20)
        .shadow(color: .black.opacity(0.22), radius: 10, y: 4)
        .padding(.horizontal, 12)
        .padding(.top, 8)
    }

    private var activeNavigationBottomBar: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(NavFormatter.eta(engine.remainingTime))
                    .font(.title2.bold())
                    .foregroundColor(.green)
                Text("Còn \(NavFormatter.distance(engine.remainingDistance)) • Đang phát lên Mi Band 9")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
            Button {
                engine.stopNavigation()
            } label: {
                Text("Kết thúc")
                    .font(.subheadline.bold())
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(Color.red)
                    .foregroundColor(.white)
                    .cornerRadius(14)
            }
        }
        .padding(16)
        .background(Color(.systemBackground))
        .cornerRadius(22)
        .shadow(color: .black.opacity(0.16), radius: 10, y: -2)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    private var speedometerBadge: some View {
        VStack(spacing: 0) {
            Text("\(engine.speedKmh)")
                .font(.system(size: 22, weight: .heavy, design: .rounded))
                .foregroundColor(.primary)
            Text("km/h")
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(.secondary)
        }
        .frame(width: 60, height: 60)
        .background(Color(.systemBackground))
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.green, lineWidth: 3))
        .shadow(color: .black.opacity(0.15), radius: 5, y: 2)
    }

    private var floatingControlButtons: some View {
        VStack(spacing: 10) {
            Button {
                voiceService.isMuted.toggle()
                showToast(voiceService.isMuted ? "Đã tắt giọng đọc tiếng Việt" : "Đã bật giọng đọc tiếng Việt")
            } label: {
                Image(systemName: voiceService.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(voiceService.isMuted ? .secondary : .green)
                    .frame(width: 44, height: 44)
                    .background(Color(.systemBackground))
                    .clipShape(Circle())
                    .shadow(color: .black.opacity(0.15), radius: 5, y: 2)
            }

            Button {
                recenterTrigger += 1
            } label: {
                Image(systemName: "location.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.green)
                    .frame(width: 44, height: 44)
                    .background(Color(.systemBackground))
                    .clipShape(Circle())
                    .shadow(color: .black.opacity(0.15), radius: 5, y: 2)
            }
        }
    }

    // MARK: - Hành động phụ trợ

    private func selectSuggestion(_ item: MKLocalSearchCompletion) {
        isSearchFocused = false
        searchService.query = item.title
        Task {
            do {
                let (name, coord) = try await searchService.resolve(item)
                await engine.previewRoute(to: coord, name: name, transport: selectedTransport)
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    private func submitRawSearch(_ text: String, autoStart: Bool = false) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isSearchFocused = false
        Task {
            do {
                let resolved = try await RoutingService.shared.resolveSharedDestination(
                    trimmed,
                    near: engine.userLocation?.coordinate
                )
                if let suggested = resolved.suggestedTransport {
                    selectedTransport = suggested
                }
                searchService.query = resolved.name
                await engine.previewRoute(
                    to: resolved.coordinate,
                    name: resolved.name,
                    transport: selectedTransport
                )
                if autoStart && engine.activeRoute != nil {
                    engine.startRealNavigation()
                    showToast("Đã nhận chỉ đường Google Maps → Đang phát lên Mi Band 9!")
                }
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    private func handleIncomingDeepLink(_ url: URL) {
        // Hỗ trợ: minavi://share?payload=...&autostart=1 hoặc minavi://navigate?q=...
        if url.scheme?.lowercased() == "minavi" {
            let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
            let payload = comps?.queryItems?.first(where: { $0.name == "payload" || $0.name == "q" })?.value
            let wantsAuto = comps?.queryItems?.first(where: { $0.name == "autostart" })?.value == "1"
            if let text = payload, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if engine.isNavigating {
                    engine.stopNavigation()
                }
                showToast("Đang mở chỉ đường chia sẻ từ Google Maps...")
                submitRawSearch(text, autoStart: wantsAuto && autoStartFromShare)
            }
        } else {
            if engine.isNavigating {
                engine.stopNavigation()
            }
            submitRawSearch(url.absoluteString, autoStart: autoStartFromShare)
        }
    }

    private func pasteAndNavigateFromClipboard() {
        guard let pasted = UIPasteboard.general.string, !pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            showToast("Bộ nhớ tạm đang trống. Hãy sao chép link Google Maps hoặc địa chỉ trước.")
            return
        }
        searchService.query = pasted
        submitRawSearch(pasted)
    }

    private func saveCurrentDestination() {
        guard let route = engine.activeRoute else { return }
        let name = customPlaceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? route.destinationName
            : customPlaceName.trimmingCharacters(in: .whitespacesAndNewlines)

        let low = name.lowercased()
        let icon: String
        if low.contains("nhà") || low.contains("home") {
            icon = "house.fill"
        } else if low.contains("công ty") || low.contains("cơ quan") || low.contains("văn phòng") {
            icon = "building.2.fill"
        } else if low.contains("chợ") || low.contains("siêu thị") {
            icon = "cart.fill"
        } else {
            icon = "heart.fill"
        }

        savedStore.addPlace(
            SavedPlace(
                name: name,
                subtitle: route.destinationName,
                icon: icon,
                latitude: route.destinationCoordinate.latitude,
                longitude: route.destinationCoordinate.longitude
            )
        )
        showToast("Đã lưu '\(name)' vào thanh chọn nhanh 1 chạm!")
    }

    private func showToast(_ msg: String) {
        withAnimation {
            toastMessage = msg
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) {
            withAnimation {
                if toastMessage == msg {
                    toastMessage = nil
                }
            }
        }
    }
}
