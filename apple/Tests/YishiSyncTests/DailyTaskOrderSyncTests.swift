import CloudKit
import Foundation
import Testing
import YishiCore
@testable import YishiSync

@MainActor
struct DailyTaskOrderSyncTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let zone = CKRecordZone.ID(zoneName: "Test")

    @Test func newerReorderWinsEvenForTasksWhosePositionDidNotMove() throws {
        let clock = ManualFocusClock(initialDate: start)
        let store = InMemoryFocusStore()
        let phone = PomodoroEngine(clock: clock, store: store)
        let first = try add("First", minutes: 60, to: phone)
        let second = try add("Second", minutes: 45, to: phone)
        let third = try add("Third", minutes: 30, to: phone)
        #expect(phone.setTodayTaskOrder([second, first, third], calendar: calendar))
        let initial = try #require(try store.load())
        var phoneReplica = SyncReplica(legacy: initial)
        for entity in phoneReplica.pending { phoneReplica.receive(entity) }
        var macReplica = phoneReplica
        let macStore = InMemoryFocusStore(initialSnapshot: initial)
        let mac = PomodoroEngine(clock: clock, store: macStore)

        clock.advance(by: 1)
        #expect(phone.setTodayTaskOrder([first, third, second], calendar: calendar))
        phoneReplica.capture(old: initial, new: try #require(try store.load()), now: clock.now())
        clock.advance(by: 1)
        #expect(mac.setTodayTaskOrder([third, first, second], calendar: calendar))
        macReplica.capture(old: initial, new: try #require(try macStore.load()), now: clock.now())
        let phoneChanges = phoneReplica.pending
        #expect(macReplica.pending.count == 3)

        for entity in macReplica.pending { phoneReplica.receive(try roundTrip(entity)) }
        for entity in phoneChanges { macReplica.receive(try roundTrip(entity)) }
        #expect(order(in: phoneReplica.project(onto: initial)) == [third, first, second])
        #expect(order(in: macReplica.project(onto: initial)) == [third, first, second])
    }

    @Test func restoreClearsExistingCloudPayloadKeysAndReplicates() throws {
        let clock = ManualFocusClock(initialDate: start)
        let store = InMemoryFocusStore()
        let engine = PomodoroEngine(clock: clock, store: store)
        let first = try add("First", minutes: 60, to: engine)
        let second = try add("Second", minutes: 45, to: engine)
        #expect(engine.setTodayTaskOrder([second, first], calendar: calendar))
        let manual = try #require(try store.load())
        var source = SyncReplica(legacy: manual)
        var receiver = SyncReplica(legacy: FocusStoreSnapshot())
        var records: [RecordKey: CKRecord] = [:]
        let staleOrder = source.pending
        for entity in staleOrder {
            let record = try CloudRecordMapper.makeRecord(entity, zone: zone)
            records[entity.key] = record
            receiver.receive(try CloudRecordMapper.entity(from: record))
        }
        #expect(order(in: receiver.project(onto: manual)) == [second, first])

        clock.advance(by: 1)
        engine.restoreAutomaticTodayTaskOrder(calendar: calendar)
        source.capture(old: manual, new: try #require(try store.load()), now: clock.now())
        for entity in source.pending {
            let base = try #require(records[entity.key])
            let record = try CloudRecordMapper.makeRecord(entity, zone: zone, base: base)
            receiver.receive(try CloudRecordMapper.entity(from: record))
        }
        for entity in staleOrder { receiver.receive(try roundTrip(entity)) }
        #expect(order(in: receiver.project(onto: manual)) == [first, second])
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private func add(_ title: String, minutes: Int, to engine: PomodoroEngine) throws -> UUID {
        try #require(engine.addTask(title: title, deadline: start.addingTimeInterval(3_600), userOverrideMinutes: minutes)).id
    }

    private func order(in snapshot: FocusStoreSnapshot) -> [UUID] {
        let engine = PomodoroEngine(clock: ManualFocusClock(initialDate: start), store: InMemoryFocusStore(
            initialSnapshot: snapshot
        ))
        return PlanningTaskGroups(
            tasks: engine.rankedPlan().map(\.task), now: start, calendar: calendar, timeZone: .gmt
        ).today.map(\.id)
    }

    private func roundTrip(_ entity: SyncEntity) throws -> SyncEntity {
        try CloudRecordMapper.entity(from: CloudRecordMapper.makeRecord(entity, zone: zone))
    }
}
