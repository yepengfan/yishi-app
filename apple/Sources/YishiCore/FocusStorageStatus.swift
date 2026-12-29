import Foundation

/// How the data file is doing, in a form the interface can show later.
public struct FocusStorageStatus: Equatable, Sendable {
    public enum Access: Equatable, Sendable {
        case ready
        /// The file is there but cannot be opened at the moment. Nothing is written and no change is taken.
        case waiting(FocusStorageFailure)
    }

    public var access = Access.ready
    /// Set after a file could not be read in full, and kept with the data.
    public var recovery: FocusStorageRecovery?
    /// Set while the newest changes exist only in memory. A save that works clears it.
    public var saveFailure: FocusStorageFailure?
    /// True until the next launch after a recovery. Missing records may still arrive from iCloud.
    public var recoveredThisLaunch = false

    public init() {}

    public var isReady: Bool { access == .ready }
    public var needsRetry: Bool { !isReady || saveFailure != nil }
}

/// A file error reduced to its codes. It never holds a path or any content.
public struct FocusStorageFailure: Equatable, Sendable {
    public let date: Date
    public let domain: String
    public let code: Int
    public let systemCode: Int?

    public init(_ error: any Error, at date: Date) {
        let error = error as NSError
        self.date = date
        domain = error.domain
        code = error.code
        systemCode = (error.userInfo[NSUnderlyingErrorKey] as? NSError)?.code
    }

    public var isDiskFull: Bool {
        let diskFullCodes = [Int(ENOSPC), Int(EDQUOT)]
        return domain == NSCocoaErrorDomain && code == CocoaError.Code.fileWriteOutOfSpace.rawValue
            || domain == NSPOSIXErrorDomain && diskFullCodes.contains(code)
            || systemCode.map(diskFullCodes.contains) == true
    }
}

/// What happened when a data file could not be read in full.
public struct FocusStorageRecovery: Codable, Equatable, Sendable {
    public let date: Date
    /// The original bytes, beside the data file. Nil when there was nothing to keep or it could not be kept yet.
    public internal(set) var copyName: String?
    /// Places damaged beyond reading. The other part of the file, or iCloud, can still have what was there.
    public let damagedPlaces: Int
    /// True when the whole file stayed closed, so no record could be read from it.
    public let couldNotOpen: Bool
    /// Intact records with a value this version does not know. Every launch tries them again.
    package var unread: [UnreadRecord]

    /// The person has read the message about it.
    var isAcknowledged = false

    public var unreadCount: Int { unread.count }

    /// True while there is something to tell: the original is kept, and data from it is still missing.
    var isUnseen: Bool {
        !isAcknowledged && copyName != nil && (damagedPlaces > 0 || couldNotOpen || !unread.isEmpty)
    }

    package init(
        date: Date, copyName: String? = nil, damagedPlaces: Int = 0, couldNotOpen: Bool = false, unread: [UnreadRecord] = []
    ) {
        self.date = date
        self.copyName = copyName
        self.damagedPlaces = damagedPlaces
        self.couldNotOpen = couldNotOpen
        self.unread = unread
    }
}

/// One record kept exactly as it was found.
package struct UnreadRecord: Codable, Equatable, Sendable {
    package enum List: String, Codable, Sendable {
        case tasks, steps, queues, items, sessions, syncEntries
    }

    package let list: List
    /// The task or queue item of a step, or the queue of an item.
    let owner: UUID?
    let position: Int
    package let json: Data

    package init(_ list: List, owner: UUID? = nil, position: Int, json: Data) {
        self.list = list
        self.owner = owner
        self.position = position
        self.json = json
    }

    package var recordID: UUID? {
        let fields = try? JSONSerialization.jsonObject(with: json) as? [String: Any]
        return (fields?["id"] as? String).flatMap(UUID.init(uuidString:))
    }
}

/// Notes a known field whose value this version cannot read, where decoding continues without them.
final class DroppedValues: @unchecked Sendable {
    static let key = CodingUserInfoKey(rawValue: "yishi.droppedValues")
    var found = false
}

extension Decoder {
    func reportDroppedValue() {
        if let key = DroppedValues.key { (userInfo[key] as? DroppedValues)?.found = true }
    }
}

extension JSONDecoder {
    /// Decodes a value and says whether a field was left out because its value is unknown.
    package static func read<Value: Decodable>(
        _ type: Value.Type, from data: Data, dates: DateDecodingStrategy = .deferredToDate
    ) throws -> (value: Value, isComplete: Bool) {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = dates
        let dropped = DroppedValues()
        if let key = DroppedValues.key { decoder.userInfo[key] = dropped }
        let value = try decoder.decode(type, from: data)
        return (value, !dropped.found)
    }
}
