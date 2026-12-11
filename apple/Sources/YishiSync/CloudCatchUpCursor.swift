import CloudKit
import Foundation

/// Independent CloudKit cursors for catch-up when a running app misses a push.
struct CloudCatchUpCursor: Codable, Equatable, Sendable {
    var database: Data?
    var zone: Data?

    static func decode(_ data: Data?) throws -> CKServerChangeToken? {
        guard let data else { return nil }
        return try NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: data)
    }

    static func encode(_ token: CKServerChangeToken) throws -> Data {
        try NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: true)
    }
}
