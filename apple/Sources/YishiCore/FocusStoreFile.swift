import Foundation

/// The content of a data file. `LocalFocusStore` and the sync store each have one.
package protocol FocusStoreDocument: Sendable {
    var snapshot: FocusStoreSnapshot { get set }
    var recovery: FocusStorageRecovery? { get set }

    init(snapshot: FocusStoreSnapshot)
    /// Reads a file in full. Throws when any part of it is damaged or unknown.
    init(decoding data: Data) throws
    /// Reads every record that is still readable and sets the others aside.
    init(salvaging data: Data, at date: Date)
    /// Adds the records set aside earlier that this version can read. Returns how many came back.
    mutating func restoreUnreadRecords() -> Int
    func encoded() throws -> Data
}

package enum FocusStorageError: Error {
    case waiting
}

/// Opens and writes one data file, and never replaces content that it could not read.
package struct FocusStoreFile<Document: FocusStoreDocument>: Sendable {
    /// What must happen to the old file before the first write.
    private enum Hold { case copy(URL), move }

    static var keptCopies: Int { 3 }

    package let url: URL
    private let importURL: URL?
    private let clock: any FocusClock
    private var hold: Hold?
    package private(set) var document = Document(snapshot: FocusStoreSnapshot())
    package private(set) var status = FocusStorageStatus()

    /// `importURL` is read once, when there is no file at `url` yet.
    package init(url: URL, importing importURL: URL? = nil, clock: any FocusClock) {
        self.url = url
        self.importURL = importURL
        self.clock = clock
        open()
    }

    /// Reads the file. A file that is there but cannot be opened leaves the status waiting.
    package mutating func open() {
        let now = clock.now()
        let source: URL, data: Data
        do {
            if let main = try Self.read(url) {
                (source, data) = (url, main)
            } else if let importURL, FileManager.default.fileExists(atPath: importURL.path),
                      let imported = try Self.read(importURL) {
                (source, data) = (importURL, imported)
            } else {
                status.access = .ready
                return
            }
        } catch {
            status.access = .waiting(FocusStorageFailure(error, at: now))
            return
        }
        status.access = .ready
        if let opened = try? Document(decoding: data) {
            document = opened
            if document.restoreUnreadRecords() > 0 { try? commit(document) }
        } else {
            document = Document(salvaging: data, at: now)
            status.recoveredThisLaunch = true
            hold = .copy(source)
            try? commit(document)
        }
        status.recovery = document.recovery
    }

    /// Gives up on a file that stays closed: moves it to the dated name unread and starts without it.
    package mutating func setAsideClosedFile() {
        guard !status.isReady else { return }
        document = Document(snapshot: FocusStoreSnapshot())
        document.recovery = FocusStorageRecovery(date: clock.now(), couldNotOpen: true)
        status.access = .ready
        status.recoveredThisLaunch = true
        hold = .move
        try? commit(document)
        status.recovery = document.recovery
    }

    /// Writes `next`. A person's change passes `keepsOnFailure`, so it stays in memory for the next attempt.
    package mutating func commit(_ next: Document, keepsOnFailure: Bool = true) throws {
        guard status.isReady else { throw FocusStorageError.waiting }
        var next = next
        do {
            if let name = try releaseHold() {
                document.recovery?.copyName = name
                next.recovery?.copyName = name
            }
            let data = try next.encoded()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            status.saveFailure = nil
        } catch {
            status.saveFailure = FocusStorageFailure(error, at: status.saveFailure?.date ?? clock.now())
            if keepsOnFailure { document = next }
            throw error
        }
        document = next
        status.recovery = next.recovery
    }

    /// The person has read the message about the last recovery. A later one is told again.
    package mutating func acknowledgeRecovery() {
        guard document.recovery != nil else { return }
        var next = document
        next.recovery?.isAcknowledged = true
        try? commit(next)
        status.recovery = document.recovery
    }

    /// Removes the file and its dated copies.
    package mutating func delete() throws {
        try deleteCopies()
        if try Self.read(url) != nil { try FileManager.default.removeItem(at: url) }
        document = Document(snapshot: FocusStoreSnapshot())
        hold = nil
        status = FocusStorageStatus()
    }

    // MARK: - Dated copies

    private var folder: URL { url.deletingLastPathComponent() }
    private var copyPrefix: String { url.deletingPathExtension().lastPathComponent + ".damaged-" }

    /// The dated copies, oldest first.
    package func copies() throws -> [URL] {
        guard (try? folder.checkResourceIsReachable()) == true else { return [] }
        return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix(copyPrefix) }
            .sorted { $0.deletingPathExtension().lastPathComponent < $1.deletingPathExtension().lastPathComponent }
    }

    package func deleteCopies() throws {
        for copy in try copies() { try FileManager.default.removeItem(at: copy) }
    }

    private mutating func releaseHold() throws -> String? {
        guard let hold else { return nil }
        let name: String?
        switch hold {
        case .copy(let source): name = try keepCopy(of: source)
        case .move: name = try moveAside()
        }
        self.hold = nil
        // An old copy that cannot be removed now goes the next time.
        for old in ((try? copies()) ?? []).dropLast(Self.keptCopies) where old.lastPathComponent != name {
            try? FileManager.default.removeItem(at: old)
        }
        return name
    }

    private func keepCopy(of source: URL) throws -> String? {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let same = try copies().last(where: { FileManager.default.contentsEqual(atPath: $0.path, andPath: source.path) }) {
            return same.lastPathComponent
        }
        let target = nextCopyURL()
        do {
            try FileManager.default.copyItem(at: source, to: target)
        } catch let error as CocoaError where error.isMissingFile {
            return nil
        } catch {
            try? FileManager.default.removeItem(at: target)
            throw error
        }
        return target.lastPathComponent
    }

    private func moveAside() throws -> String? {
        let target = nextCopyURL()
        do {
            try FileManager.default.moveItem(at: url, to: target)
            return target.lastPathComponent
        } catch let error as CocoaError where error.isMissingFile {
            return nil
        }
    }

    private func nextCopyURL() -> URL {
        let stamp = clock.now().formatted(
            .verbatim(
                "\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits)-\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased))\(minute: .twoDigits)\(second: .twoDigits)",
                locale: Locale(identifier: "en_US_POSIX"), timeZone: .gmt, calendar: Calendar(identifier: .gregorian)
            )
        )
        var target = folder.appendingPathComponent("\(copyPrefix)\(stamp).json")
        var number = 2
        while (try? target.checkResourceIsReachable()) == true {
            target = folder.appendingPathComponent("\(copyPrefix)\(stamp)-\(number).json")
            number += 1
        }
        return target
    }

    /// The content, or nil when there is no file. Any other problem throws.
    private static func read(_ url: URL) throws -> Data? {
        do {
            return try Data(contentsOf: url)
        } catch let error as CocoaError where error.isMissingFile {
            return nil
        }
    }
}

private extension CocoaError {
    var isMissingFile: Bool { code == .fileReadNoSuchFile || code == .fileNoSuchFile }
}
