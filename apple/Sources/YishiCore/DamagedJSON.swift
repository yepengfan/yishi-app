import Foundation

/// What could be read from a damaged file or from a part of it.
package struct Salvaged<Content> {
    package let content: Content
    package let unread: [UnreadRecord]
    /// The number of places damaged beyond reading.
    package let damaged: Int

    package init(_ content: Content, unread: [UnreadRecord], damaged: Int) {
        self.content = content
        self.unread = unread
        self.damaged = damaged
    }
}

/// Finds the intact parts of a JSON file that does not decode as a whole.
///
/// The file is one object. Its known top-level keys are found by searching for the quoted key, which cannot
/// occur inside a string because the quotes there are escaped. Damage in one part therefore never moves the
/// borders of another part.
package struct DamagedJSON: Sendable {
    private let bytes: [UInt8]
    private let parts: [String: Range<Int>]

    package init(_ data: Data, keys: [String]) {
        let bytes = [UInt8](data)
        self.bytes = bytes
        let starts = keys.compactMap { key in
            Self.valueStart(of: key, in: bytes).map { (key: key, keyStart: $0.key, value: $0.value) }
        }.sorted { $0.keyStart < $1.keyStart }
        var parts: [String: Range<Int>] = [:]
        for (index, start) in starts.enumerated() {
            let end = index + 1 < starts.count ? starts[index + 1].keyStart : bytes.count
            parts[start.key] = start.value..<max(start.value, end)
        }
        self.parts = parts
    }

    package func contains(_ key: String) -> Bool { parts[key] != nil }

    /// The value of a key, or nil when it is missing or damaged.
    package func value<Value: Decodable>(
        _ type: Value.Type, _ key: String, dates: JSONDecoder.DateDecodingStrategy = .deferredToDate
    ) -> Value? {
        guard let part = parts[key], let end = Self.endOfValue(at: part.lowerBound, in: bytes, limit: part.upperBound),
              let read = try? JSONDecoder.read(type, from: Data(bytes[part.lowerBound..<end]), dates: dates),
              read.isComplete else { return nil }
        return read.value
    }

    /// The intact objects of an array, with their positions, and the number of damaged places. A missing array is one.
    /// After a damaged object the search goes on at the next object that has all of `fields`.
    package func objects(_ key: String, fields: Set<String>) -> (objects: [(position: Int, json: Data)], damaged: Int) {
        guard let part = parts[key], part.lowerBound < part.upperBound, bytes[part.lowerBound] == Byte.openArray else {
            return ([], 1)
        }
        var objects: [(position: Int, json: Data)] = []
        var damaged = 0, position = 0
        var index = part.lowerBound + 1
        while let start = nextElement(from: index, limit: part.upperBound) {
            if let end = Self.endOfValue(at: start, in: bytes, limit: part.upperBound),
               Self.fields(of: bytes[start..<end]) != nil {
                objects.append((position, Data(bytes[start..<end])))
                index = end
            } else {
                damaged += 1
                guard let next = nextObject(after: start, limit: part.upperBound, fields: fields) else { break }
                index = next
            }
            position += 1
        }
        return (objects, damaged)
    }

    /// The bytes of a base64 string. A damaged character changes only the bytes it stands for.
    package func base64(_ key: String) -> Data? {
        guard let part = parts[key], part.lowerBound < part.upperBound, bytes[part.lowerBound] == Byte.quote else { return nil }
        var characters = bytes[(part.lowerBound + 1)..<part.upperBound].filter { $0 != Byte.backslash }
        // What follows the string is its quote and the comma or brace after it.
        while let last = characters.last, !Self.isBase64(last) { characters.removeLast() }
        characters = characters.map { Self.isBase64($0) && $0 != Byte.equals ? $0 : UInt8(ascii: "A") }
        characters.removeLast(characters.count % 4)
        return Data(base64Encoded: Data(characters))
    }

    // MARK: - Scanning

    private enum Byte {
        static let quote = UInt8(ascii: "\""), backslash = UInt8(ascii: "\\"), comma = UInt8(ascii: ","),
                   colon = UInt8(ascii: ":"), equals = UInt8(ascii: "="), openArray = UInt8(ascii: "["),
                   closeArray = UInt8(ascii: "]"), openObject = UInt8(ascii: "{"), closeObject = UInt8(ascii: "}")
    }

    private static func isSpace(_ byte: UInt8) -> Bool { byte == 0x20 || (0x09...0x0D).contains(byte) }

    private static func isBase64(_ byte: UInt8) -> Bool {
        switch byte {
        case UInt8(ascii: "A")...UInt8(ascii: "Z"), UInt8(ascii: "a")...UInt8(ascii: "z"),
             UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "+"), UInt8(ascii: "/"), Byte.equals: true
        default: false
        }
    }

    private static func fields(of slice: ArraySlice<UInt8>) -> Set<String>? {
        (try? JSONSerialization.jsonObject(with: Data(slice)) as? [String: Any]).map { Set($0.keys) }
    }

    /// Where the quoted key starts, and where its value starts.
    private static func valueStart(of key: String, in bytes: [UInt8]) -> (key: Int, value: Int)? {
        let quoted = Data("\"\(key)\"".utf8), data = Data(bytes)
        var search = data.startIndex..<data.endIndex
        while let match = data.range(of: quoted, in: search) {
            var index = match.upperBound
            while index < bytes.count, isSpace(bytes[index]) { index += 1 }
            if index < bytes.count, bytes[index] == Byte.colon {
                index += 1
                while index < bytes.count, isSpace(bytes[index]) { index += 1 }
                return (match.lowerBound, index)
            }
            search = match.upperBound..<data.endIndex
        }
        return nil
    }

    /// The end of the value that starts at `start`, or nil when it does not end before `limit`.
    private static func endOfValue(at start: Int, in bytes: [UInt8], limit: Int) -> Int? {
        guard start < limit else { return nil }
        var index = start, depth = 0
        while index < limit {
            switch bytes[index] {
            case Byte.quote:
                guard let end = endOfString(at: index, in: bytes, limit: limit) else { return nil }
                if depth == 0 { return end }
                index = end
                continue
            case Byte.comma where depth == 0, Byte.closeArray where depth == 0, Byte.closeObject where depth == 0:
                return index
            case Byte.openArray, Byte.openObject: depth += 1
            case Byte.closeArray, Byte.closeObject:
                depth -= 1
                if depth == 0 { return index + 1 }
            default: break
            }
            index += 1
        }
        return nil
    }

    private static func endOfString(at start: Int, in bytes: [UInt8], limit: Int) -> Int? {
        var index = start + 1
        while index < limit, bytes[index] != Byte.quote { index += bytes[index] == Byte.backslash ? 2 : 1 }
        return index < limit ? index + 1 : nil
    }

    private func nextElement(from start: Int, limit: Int) -> Int? {
        var index = start
        while index < limit, Self.isSpace(bytes[index]) || bytes[index] == Byte.comma { index += 1 }
        return index < limit && bytes[index] != Byte.closeArray ? index : nil
    }

    private func nextObject(after start: Int, limit: Int, fields: Set<String>) -> Int? {
        // Bounds the work for one candidate. No real record comes near this size.
        let longest = 1 << 18
        var index = start + 1
        while index < limit {
            if bytes[index] == Byte.openObject,
               let end = Self.endOfValue(at: index, in: bytes, limit: min(limit, index + longest)),
               let found = Self.fields(of: bytes[index..<end]), found.isSuperset(of: fields) {
                return index
            }
            index += 1
        }
        return nil
    }
}
