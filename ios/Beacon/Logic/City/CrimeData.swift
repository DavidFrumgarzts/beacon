import Foundation

// PURE LOGIC: official police crime data, free and keyless, for the red zones (the iOS twin of web/js/crimedata.js).
// Builds the request URLs and reads the replies; Services/City/CityService.swift fetches. Cities without an
// adapter get no crime layer: Beacon never makes one up.
//   - New York: NYPD Complaint Data (NYC Open Data, Socrata), current year + historic, 12 months, night, outdoors.
//   - Chicago, San Francisco, Seattle: each city's own police incident feed (Socrata), 12 months, night.
//   - England, Wales and Northern Ireland: data.police.uk street crime, last 3 months (Open Government Licence v3.0).
// Street crime only (robbery, assault, theft from the person). Sexual offences are left out on purpose (victims' privacy).
enum CrimeData {
    struct Incident: Equatable, Sendable { var lat: Double; var lng: Double; var kind: String; var street: String = "" }

    // How a source is described on its zones.
    struct Meta: Equatable, Sendable {
        var origin = "Police data"
        var period = "last 12 months"
        var night = true
        var source = ""
        var licence = ""
    }

    struct USCity: Sendable {
        var name: String, box: [Double], url: String, date: String, lat: String, lng: String, kind: String, textCoords = false, crimes: String, page: String
    }

    static let nycBox = [40.49, -74.27, 40.92, -73.68]
    static let nycDatasets = ["5uac-w243", "qgea-i56i"]
    static let nycPage = "https://data.cityofnewyork.us/Public-Safety/NYPD-Complaint-Data-Current-Year-To-Date-/5uac-w243"
    static let ukBox = [49.8, -8.7, 55.85, 1.8]
    static let ukCategories = ["robbery", "violent-crime", "theft-from-the-person"]
    static let ukPage = "https://data.police.uk/data/", ukLicence = "Open Government Licence v3.0"

    static let usCities: [String: USCity] = [
        "chicago": USCity(name: "Chicago", box: [41.64, -87.94, 42.03, -87.52], url: "https://data.cityofchicago.org/resource/ijzp-q8t2.json",
                          date: "date", lat: "latitude", lng: "longitude", kind: "primary_type",
                          crimes: "(primary_type='ROBBERY' OR (primary_type in('ASSAULT','BATTERY') AND description like 'AGG%') OR (primary_type='THEFT' AND description in('POCKET-PICKING','PURSE-SNATCHING')))"
                            + " AND domestic=false AND location_description in('STREET','SIDEWALK','ALLEY','PARK PROPERTY','PARKING LOT / GARAGE (NON RESIDENTIAL)','CTA PLATFORM','CTA STATION','CTA BUS STOP','CTA TRAIN','CTA BUS')",
                          page: "https://data.cityofchicago.org/Public-Safety/Crimes-2001-to-Present/ijzp-q8t2"),
        "sf": USCity(name: "San Francisco", box: [37.70, -122.52, 37.84, -122.35], url: "https://data.sf.gov/resource/wg3w-h783.json",
                     date: "incident_datetime", lat: "latitude", lng: "longitude", kind: "incident_subcategory",
                     crimes: "((incident_category='Robbery' AND incident_subcategory!='Robbery - Commercial' AND incident_subcategory!='Robbery - Residential') OR incident_subcategory='Aggravated Assault' OR incident_subcategory like 'Larceny Theft - P%')",
                     page: "https://data.sf.gov/Public-Safety/Police-Department-Incident-Reports-2018-to-Present/wg3w-h783"),
        "seattle": USCity(name: "Seattle", box: [47.49, -122.44, 47.74, -122.23], url: "https://data.seattle.gov/resource/tazs-3rd5.json",
                          date: "offense_date", lat: "latitude", lng: "longitude", kind: "nibrs_offense_code_description", textCoords: true,
                          crimes: "(offense_sub_category in('ROBBERY','AGGRAVATED ASSAULT') OR nibrs_offense_code_description in('Pocket-picking','Purse-snatching'))",
                          page: "https://data.seattle.gov/Public-Safety/SPD-Crime-Data-2008-Present/tazs-3rd5"),
    ]

    private static func inBox(_ p: [Double], _ b: [Double]) -> Bool { p[0] >= b[0] && p[0] <= b[2] && p[1] >= b[1] && p[1] <= b[3] }

    // Which adapter covers this point: "nyc", a US city id, "uk" or nil. countryCode guards the UK box against
    // Ireland and northern France, which it also covers.
    static func sourceFor(_ at: [Double], countryCode: String = "") -> String? {
        if inBox(at, nycBox) { return "nyc" }
        for id in usCities.keys.sorted() where inBox(at, usCities[id]!.box) { return id }
        if countryCode == "gb" && inBox(at, ukBox) { return "uk" }
        return nil
    }

    // A square of about `km` around a point: [south, west, north, east].
    static func boxAround(_ p: [Double], km: Double = 3) -> [Double] {
        let dLat = km / 111.32, dLng = km / (111.32 * cos(p[0] * .pi / 180))
        return [p[0] - dLat, p[1] - dLng, p[0] + dLat, p[1] + dLng].map { ($0 * 100_000).rounded() / 100_000 }
    }

    static func day(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }

    // application/x-www-form-urlencoded, like the web app's URLSearchParams.
    static func query(_ items: [(String, String)]) -> String {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._*")
        return items.map { k, v in
            let enc = { (s: String) in s.addingPercentEncoding(withAllowedCharacters: allowed.union(.init(charactersIn: " ")))!.replacingOccurrences(of: " ", with: "+") }
            return enc(k) + "=" + enc(v)
        }.joined(separator: "&")
    }

    private static func num(_ x: Double) -> String { "\(x)" } // shortest form, like JavaScript

    // NYC: one URL per dataset, street crime at night inside `box` since `since`.
    static func nycURLs(box: [Double], since: Date) -> [URL] {
        let (s, w, n, e) = (num(box[0]), num(box[1]), num(box[2]), num(box[3]))
        let whereClause = "(ofns_desc in('ROBBERY','FELONY ASSAULT') OR pd_desc like 'LARCENY,GRAND FROM PERSON%' OR pd_desc='LARCENY,GRAND PERSON,NECK CHAI')"
            + " AND loc_of_occur_desc!='INSIDE' AND (cmplnt_fr_tm>='18:00:00' OR cmplnt_fr_tm<'06:00:00')"
            + " AND latitude between \(s) and \(n) AND longitude between \(w) and \(e) AND cmplnt_fr_dt>='\(day(since))'"
        let q = query([("$select", "latitude,longitude,ofns_desc"), ("$where", whereClause), ("$limit", "20000")])
        return nycDatasets.map { URL(string: "https://data.cityofnewyork.us/resource/\($0).json?\(q)")! }
    }

    static let nycLatestURL = URL(string: "https://data.cityofnewyork.us/resource/5uac-w243.json?$select=max(cmplnt_fr_dt)%20as%20d")!

    static func parseNyc(_ rows: [[String: Any]]) -> [Incident] {
        let kinds = ["ROBBERY": "robbery", "FELONY ASSAULT": "assault", "GRAND LARCENY": "theft"]
        return rows.compactMap { r in
            guard let lat = double(r["latitude"]), let lng = double(r["longitude"]), lat != 0 else { return nil }
            return Incident(lat: lat, lng: lng, kind: kinds[r["ofns_desc"] as? String ?? ""] ?? "other")
        }
    }

    static func cityLatestURL(_ id: String) -> URL {
        let c = usCities[id]!
        return URL(string: c.url + "?" + query([("$select", "max(\(c.date)) as d")]))!
    }

    static func cityURL(_ id: String, box: [Double], since: Date) -> URL {
        let c = usCities[id]!
        let (s, w, n, e) = (num(box[0]), num(box[1]), num(box[2]), num(box[3]))
        // Text compares character by character: "-122.31" sorts before "-122.36", so west and east swap.
        let inside = c.textCoords ? "\(c.lat) between '\(s)' and '\(n)' AND \(c.lng) between '\(e)' and '\(w)'" : "\(c.lat) between \(s) and \(n) AND \(c.lng) between \(w) and \(e)"
        let whereClause = "\(c.crimes) AND (date_extract_hh(\(c.date))>=18 OR date_extract_hh(\(c.date))<6) AND \(inside) AND \(c.date)>='\(day(since))'"
        return URL(string: c.url + "?" + query([("$select", "\(c.lat) as lat,\(c.lng) as lng,\(c.kind) as k"), ("$where", whereClause), ("$limit", "20000")]))!
    }

    static func parseCity(_ rows: [[String: Any]]) -> [Incident] {
        rows.compactMap { r in
            guard let lat = double(r["lat"]), let lng = double(r["lng"]), lat != 0 else { return nil }
            let k = (r["k"] as? String ?? "").lowercased()
            return Incident(lat: lat, lng: lng, kind: k.contains("robb") ? "robbery" : (k.contains("assault") || k.contains("battery")) ? "assault" : "theft")
        }
    }

    // data.police.uk: one URL per category and month, for the 1-mile circle around `at`.
    static func ukURLs(_ at: [Double], months: [String]) -> [URL] {
        ukCategories.flatMap { c in months.map { m in URL(string: Fixed.format("https://data.police.uk/api/crimes-street/%@?lat=%.5f&lng=%.5f&date=%@", c, at[0], at[1], m))! } }
    }

    static let ukLatestURL = URL(string: "https://data.police.uk/api/crimes-street-dates")!

    // The `n` months up to the latest one published ("2026-09" -> ["2026-09", "2026-08", "2026-07"]).
    static func lastMonths(_ latest: String, n: Int = 3) -> [String] {
        let parts = latest.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return [] }
        var (y, m) = (parts[0], parts[1])
        var out: [String] = []
        for _ in 0..<n {
            out.append(String(format: "%d-%02d", y, m))
            m -= 1; if m == 0 { m = 12; y -= 1 }
        }
        return out
    }

    static func parseUk(_ rows: [[String: Any]]) -> [Incident] {
        let kinds = ["robbery": "robbery", "violent-crime": "assault", "theft-from-the-person": "theft"]
        return rows.compactMap { r in
            let loc = r["location"] as? [String: Any]
            guard let lat = double(loc?["latitude"]), let lng = double(loc?["longitude"]), lat != 0 else { return nil }
            let street = ((loc?["street"] as? [String: Any])?["name"] as? String) ?? ""
            return Incident(lat: lat, lng: lng, kind: kinds[r["category"] as? String ?? ""] ?? "other", street: ukStreet(street))
        }
    }

    // "On or near The Cut" -> "The Cut"; points named after a kind of place, not a street, -> "".
    static func ukStreet(_ name: String) -> String {
        let s = name.replacingOccurrences(of: #"^On or near\s+"#, with: "", options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: .whitespaces)
        let generic = #"/|\b(area|supermarket|nightclub|petrol station|police station|hospital|theatre|hall|centre|building|subway|open space|bus station|train station|shopping)\b"#
        return s.range(of: generic, options: [.regularExpression, .caseInsensitive]) != nil ? "" : s
    }

    static func describe(_ src: String) -> Meta {
        if src == "nyc" { return Meta(source: nycPage) }
        if let c = usCities[src] { return Meta(source: c.page) }
        return Meta(period: "last 3 months", night: false, source: ukPage, licence: ukLicence)
    }

    // The name people know a source by, for the area sheet.
    static func sourceName(_ url: String) -> String {
        if url.contains("cityofnewyork") { return "NYPD complaint data, NYC Open Data" }
        if url.contains("cityofchicago") { return "Chicago Police Department data" }
        if url.contains("data.sf.gov") { return "San Francisco Police Department data" }
        if url.contains("data.seattle.gov") { return "Seattle Police Department data" }
        if url.contains("police.uk") { return "data.police.uk" }
        return URL(string: url)?.host ?? url
    }

    private static func double(_ x: Any?) -> Double? {
        if let d = x as? Double { return d }
        if let n = x as? NSNumber { return n.doubleValue }
        if let s = x as? String, let d = Double(s) { return d }
        return nil
    }
}
