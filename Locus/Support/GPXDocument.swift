import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

enum GPXError: LocalizedError {
    case tooLarge, malformed, noTrack

    var errorDescription: String? {
        switch self {
        case .tooLarge: return "Fichier GPX trop volumineux (25 Mo maximum)."
        case .malformed: return "Ce fichier n’est pas un GPX valide."
        case .noTrack: return "Aucun parcours d’au moins deux points dans ce GPX."
        }
    }
}

/// GPX reading/writing that keeps timestamps and track segments (used by the route library).
enum GPXDocument {
    static func parse(_ data: Data, fallbackName: String, now: Date = Date()) throws -> SavedRoute {
        guard data.count <= 25_000_000 else { throw GPXError.tooLarge }
        let delegate = GPXParserDelegate()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        guard parser.parse() else { throw GPXError.malformed }

        var segments = delegate.segments.filter { !$0.isEmpty }
        if segments.isEmpty, !delegate.waypoints.isEmpty { segments = [delegate.waypoints] }
        guard segments.reduce(0, { $0 + $1.count }) >= 2 else { throw GPXError.noTrack }

        let timed = segments.allSatisfy { $0.allSatisfy { $0.timestamp != nil } }
        let duration = timed ? segments.reduce(0.0) { total, segment in
            total + max(0, segment[segment.count - 1].timestamp!.timeIntervalSince(segment[0].timestamp!))
        } : nil
        let name = delegate.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return SavedRoute(
            name: name.isEmpty ? fallbackName : name,
            createdAt: segments[0][0].timestamp ?? now,
            segments: segments,
            duration: (duration ?? 0) > 0 ? duration : nil)
    }

    static func export(_ route: SavedRoute) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let name = route.name
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
        var xml = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        xml += "<gpx version=\"1.1\" creator=\"Locus\" xmlns=\"http://www.topografix.com/GPX/1/1\">\n"
        xml += "  <trk>\n    <name>\(name)</name>\n"
        for segment in route.segments {
            xml += "    <trkseg>\n"
            for point in segment {
                xml += String(format: "      <trkpt lat=\"%.7f\" lon=\"%.7f\">", point.latitude, point.longitude)
                if let time = point.timestamp { xml += "<time>\(formatter.string(from: time))</time>" }
                xml += "</trkpt>\n"
            }
            xml += "    </trkseg>\n"
        }
        return xml + "  </trk>\n</gpx>\n"
    }
}

private final class GPXParserDelegate: NSObject, XMLParserDelegate {
    var segments: [[RoutePoint]] = []
    var waypoints: [RoutePoint] = []
    var name: String?

    private var point: RoutePoint?
    private var text = ""
    private var parents: [String] = []
    private let plain = ISO8601DateFormatter()
    private let fractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private func local(_ name: String) -> String {
        String(name.split(separator: ":").last ?? "").lowercased()
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String]) {
        let element = local(elementName)
        parents.append(element)
        text = ""
        switch element {
        case "trkseg", "rte":
            segments.append([])
        case "trkpt", "rtept", "wpt":
            if let lat = attributeDict["lat"].flatMap(Double.init),
               let lon = attributeDict["lon"].flatMap(Double.init) {
                point = RoutePoint(latitude: lat, longitude: lon)
            }
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?) {
        let element = local(elementName)
        _ = parents.popLast()
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch element {
        case "time":
            if point != nil { point?.timestamp = fractional.date(from: value) ?? plain.date(from: value) }
        case "name":
            if name == nil, ["trk", "rte", "metadata"].contains(parents.last ?? "") { name = value }
        case "trkpt", "rtept", "wpt":
            if let point, point.isValid {
                if element == "wpt" {
                    waypoints.append(point)
                } else {
                    if segments.isEmpty { segments.append([]) }
                    segments[segments.count - 1].append(point)
                }
            }
            point = nil
        default:
            break
        }
        text = ""
    }
}
