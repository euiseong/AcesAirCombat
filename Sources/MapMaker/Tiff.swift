import Compression
import Foundation

struct Fault: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

/// Reads the first picture of the GeoTIFF files that the elevation data comes in: one tile, deflated, either floating-point
/// numbers with their bytes sorted by weight or single bytes, both as differences along the row.
struct Tiff {
    let width: Int, height: Int
    var values: [Float]

    init(contentsOf path: String) throws {
        let data = [UInt8](try Data(contentsOf: URL(fileURLWithPath: path)))
        func short(_ at: Int) -> Int { Int(data[at]) | Int(data[at + 1]) << 8 }
        func long(_ at: Int) -> Int { short(at) | short(at + 2) << 16 }
        guard data.count > 8, data[0] == 0x49, short(2) == 42 else { throw Fault("\(path) is not a little-endian TIFF") }
        var tags: [Int: Int] = [:]
        let directory = long(4)
        for index in 0..<short(directory) {
            let entry = directory + 2 + 12 * index
            tags[short(entry)] = short(entry + 2) == 3 && long(entry + 4) == 1 ? short(entry + 8) : long(entry + 8)
        }
        guard let width = tags[256], let height = tags[257], let bits = tags[258], let across = tags[322], let down = tags[323],
              let from = tags[324], let length = tags[325], tags[259] == 8, across >= width, down >= height else {
            throw Fault("\(path) is laid out in a way this reader does not know")
        }
        self.width = width
        self.height = height
        let bytes = bits / 8
        var raw = try inflate(data[from..<from + length], size: across * down * bytes)
        values = [Float](repeating: 0, count: width * height)
        for row in 0..<height {
            let start = row * across * bytes
            for index in start + 1..<start + across * bytes { raw[index] = raw[index] &+ raw[index - 1] }
            for column in 0..<width {
                if bytes == 1 {
                    values[row * width + column] = Float(raw[start + column])
                } else {
                    let pattern = (0..<4).reduce(UInt32(0)) { $0 << 8 | UInt32(raw[start + $1 * across + column]) }
                    values[row * width + column] = Float(bitPattern: pattern)
                }
            }
        }
    }
}

/// Unpacks a zlib stream of known size.
func inflate(_ packed: ArraySlice<UInt8>, size: Int) throws -> [UInt8] {
    let out = [UInt8](unsafeUninitializedCapacity: size) { out, count in
        // The library wants the bare stream, without the two bytes before it.
        count = packed.dropFirst(2).withUnsafeBufferPointer {
            compression_decode_buffer(out.baseAddress!, size, $0.baseAddress!, $0.count, nil, COMPRESSION_ZLIB)
        }
    }
    guard out.count == size else { throw Fault("a block unpacks to \(out.count) bytes, not \(size)") }
    return out
}
