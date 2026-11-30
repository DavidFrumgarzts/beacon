import Foundation

// The saved streets as files, one per area, off the main thread (Logic/City/SavedStreets.swift decides what is saved
// and used). Kept out of iCloud backups: they can be downloaded again.
actor StreetStore {
    private let folder: URL
    private var index: URL { folder.appendingPathComponent("index.json") }
    private func file(_ area: SavedStreets.Area) -> URL { folder.appendingPathComponent(area.id + ".json") }

    init(folder: URL? = nil) {
        self.folder = folder ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("streets", isDirectory: true)
    }

    func areas() -> [SavedStreets.Area] {
        (try? Data(contentsOf: index)).flatMap { try? JSONDecoder().decode([SavedStreets.Area].self, from: $0) } ?? []
    }

    // False when the phone couldn't save it. An older area this one replaces (its middle is inside) goes.
    @discardableResult
    func save(_ ways: [OsmElement], box: [Double], now: Double, keep: [GeoPoint]) -> Bool {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var dir = folder, values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? dir.setResourceValues(values)
            let new = SavedStreets.Area(id: UUID().uuidString, box: box, savedAt: now)
            try JSONEncoder().encode(SavedStreets.slim(ways)).write(to: file(new), options: .atomic)
            let old = areas()
            let replaced = old.filter { Self.sameBox($0.box, box) }
            let all = old.filter { a in !replaced.contains(a) } + [new]
            let dropped = SavedStreets.toDrop(all, keep: keep)
            try JSONEncoder().encode(all.filter { !dropped.contains($0) }).write(to: index, options: .atomic)
            for area in replaced + dropped { try? FileManager.default.removeItem(at: file(area)) }
            return true
        } catch { return false }
    }

    // Around the same place (within about 50 m) and no bigger than the new one: the new one replaces it.
    private static func sameBox(_ old: [Double], _ new: [Double]) -> Bool {
        guard old.count == 4, new.count == 4 else { return true }
        let sameMiddle = abs(old[0] + old[2] - new[0] - new[2]) < 0.001 && abs(old[1] + old[3] - new[1] - new[3]) < 0.001
        return sameMiddle && old[2] - old[0] <= new[2] - new[0] + 0.0001
    }

    // The walk on the saved streets, or nil when they don't cover it or don't connect it.
    func walk(from a: GeoPoint, to b: GeoPoint, avoid: [[[Double]]]) -> SavedStreets.Found? {
        guard let use = SavedStreets.areas(from: a, to: b, in: areas()) else { return nil }
        let ways = use.flatMap { area in
            (try? Data(contentsOf: file(area))).flatMap { try? JSONDecoder().decode([OsmElement].self, from: $0) } ?? []
        }
        return SavedStreets.walk(ways, from: [a.lat, a.lng], to: [b.lat, b.lng], avoid: avoid)
    }
}
