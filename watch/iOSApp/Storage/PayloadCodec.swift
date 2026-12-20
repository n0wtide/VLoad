
import CryptoKit
import Foundation

enum PayloadCodec {
    static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(VLoadDateCodec.isoString(from: date))
        }
        return try encoder.encode(value)
    }

    static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let value = try decoder.singleValueContainer().decode(String.self)
            return try SessionValidator.date(value)
        }
        return try decoder.decode(type, from: data)
    }

    static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", Int($0)) }.joined()
    }
}

extension Date {
    var storeMS: Int64 { Int64((timeIntervalSince1970 * 1_000).rounded()) }
    init(storeMS: Int64) { self.init(timeIntervalSince1970: Double(storeMS) / 1_000) }
}
