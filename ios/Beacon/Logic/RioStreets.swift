// PURE DATA: where the Rio demo pack's three zones and two places to get help really are, from OpenStreetMap
// (© OpenStreetMap contributors, ODbL, checked Nov 30, 2026). Points are [lat, lng].
//
// The shared pack's own shapes match the drawn Lapa map that Android and /rio show, so they can't move without
// it. The iPhone shows a real map, so it uses these instead: for the map, the warnings, Ask Beacon and routes.
// Only the shapes and the places' points change. Everything else still comes from the shared pack.
enum RioStreets {
    static let outlines: [String: [[Double]]] = [
        // The same stretch of the street as the drawn zone, 20 m to each side of its middle.
        "Rua dos Inválidos": [
            [-22.90833, -43.18581], [-22.90941, -43.18545], [-22.91009, -43.18521], [-22.91078, -43.18497],
            [-22.91120, -43.18484], [-22.91130, -43.18522], [-22.91088, -43.18535], [-22.91021, -43.18559],
            [-22.90951, -43.18583], [-22.90843, -43.18619],
        ],
        // Follows Rua do Lavradio, Rua dos Arcos, Travessa do Mosqueira, Rua Joaquim Silva and Rua Riachuelo,
        // with straight lines across the open parts between them.
        "Lapa nightlife area": [
            [-22.91189, -43.18229], [-22.91195, -43.18189], [-22.91217, -43.18132], [-22.91257, -43.18054],
            [-22.91270, -43.18007], [-22.91243, -43.17906], [-22.91375, -43.17871], [-22.91443, -43.17952],
            [-22.91385, -43.18015], [-22.91345, -43.18027], [-22.91383, -43.18143], [-22.91269, -43.18193],
        ],
        // 20 m to each side, and ends before the nightlife area so no street is both green and yellow.
        "Av. Mem de Sá": [
            [-22.91217, -43.18603], [-22.91241, -43.18474], [-22.91254, -43.18410], [-22.91275, -43.18294],
            [-22.91295, -43.18186], [-22.91331, -43.18194], [-22.91311, -43.18302], [-22.91290, -43.18418],
            [-22.91277, -43.18482], [-22.91253, -43.18611],
        ],
    ]

    // OpenStreetMap: "5º DP - Mem de Sá" (node 823958799, Av. Gomes Freire 320) and "Cruz Vermelha" (node 5088960323).
    static let places: [String: GeoPoint] = [
        "5º DP police station": GeoPoint(lat: -22.91002, lng: -43.18435),
        "Hospital Cruz Vermelha": GeoPoint(lat: -22.91145, lng: -43.18785),
    ]

    static func onRealStreets(_ pack: SafetyPack) -> SafetyPack {
        var pack = pack
        for i in pack.zones.indices {
            if let outline = outlines[pack.zones[i].name] { pack.zones[i].polygon = outline }
        }
        for i in pack.safePlaces.indices {
            guard let at = places[pack.safePlaces[i].name] else { continue }
            pack.safePlaces[i].lat = at.lat
            pack.safePlaces[i].lng = at.lng
        }
        return pack
    }
}
