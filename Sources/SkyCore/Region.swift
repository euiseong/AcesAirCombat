import Foundation
import simd

/// A real piece of country, 200 km across, that sorties are flown over.
public enum Region: String, CaseIterable, Sendable {
    case normandy, ardennes, ruhr, harz
    case rabaul, marianas, okinawa, leyte, kanto
    case yalu, suwon
    case hanoi, thanhHoa

    public var theater: Theater {
        switch self {
        case .normandy, .ardennes, .ruhr, .harz: return .europe
        case .rabaul, .marianas, .okinawa, .leyte, .kanto: return .pacific
        case .yalu, .suwon: return .korea
        case .hanoi, .thanhHoa: return .vietnam
        }
    }

    /// Degrees north and east of the middle of the map.
    public var middle: (latitude: Double, longitude: Double) {
        switch self {
        case .normandy: return (49.2, -0.35)
        case .ardennes: return (50.2, 5.9)
        case .ruhr: return (51.5, 6.6)
        case .harz: return (52.1, 11.2)
        case .rabaul: return (-4.4, 152.2)
        case .marianas: return (14.32, 145.2)
        case .okinawa: return (27.1, 128.3)
        case .leyte: return (10.9, 124.6)
        case .kanto: return (35.3, 139.8)
        case .yalu: return (39.8, 124.9)
        case .suwon: return (37.5, 127.0)
        case .hanoi: return (21.1, 105.6)
        case .thanhHoa: return (20.2, 105.7)
        }
    }

    /// Metres to a degree of latitude and of longitude in the middle of the map (WGS 84). The whole map uses the same two,
    /// which bends it by less than two parts in a hundred at its edges.
    public var degree: (north: Double, east: Double) {
        let latitude = middle.latitude.radians
        return (111_132.95 - 559.85 * cos(2 * latitude), 111_412.88 * cos(latitude) - 93.5 * cos(3 * latitude))
    }

    /// Metres east and south of the middle.
    public func place(latitude: Double, longitude: Double) -> SIMD2<Double> {
        SIMD2((longitude - middle.longitude) * degree.east, (middle.latitude - latitude) * degree.north)
    }

    public func coordinates(of place: SIMD2<Double>) -> (latitude: Double, longitude: Double) {
        (middle.latitude - place.y / degree.north, middle.longitude + place.x / degree.east)
    }
}

public extension Theater {
    /// Where quick fights, free flights and trials take place.
    var home: Region {
        switch self {
        case .europe: return .normandy
        case .pacific: return .leyte
        case .korea: return .yalu
        case .vietnam: return .hanoi
        }
    }
}
