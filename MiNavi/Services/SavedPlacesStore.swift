import Foundation
import Combine

/// Lưu danh sách địa điểm quen thuộc của vợ (Về nhà, Cơ quan, Chợ/Siêu thị...) để bấm 1 chạm là đi ngay
@MainActor
final class SavedPlacesStore: ObservableObject {
    @Published var places: [SavedPlace] = []

    private let storageKey = "minavi.saved_places.v1"

    init() {
        load()
    }

    func addPlace(_ place: SavedPlace) {
        places.removeAll { $0.name.lowercased() == place.name.lowercased() }
        places.insert(place, at: 0)
        save()
    }

    func removePlace(at offsets: IndexSet) {
        places.remove(atOffsets: offsets)
        save()
    }

    func removePlace(_ place: SavedPlace) {
        places.removeAll { $0.id == place.id }
        save()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([SavedPlace].self, from: data) else {
            return
        }
        self.places = decoded
    }

    private func save() {
        if let data = try? JSONEncoder().encode(places) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }
}
