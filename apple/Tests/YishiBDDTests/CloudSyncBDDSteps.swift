import Foundation
import Testing
import YishiCore
import YishiSync

@MainActor
final class CloudSyncBDDWorld {
    var phone = FocusStoreSnapshot()
    var mac = FocusStoreSnapshot()
    var phoneReplica = SyncReplica(legacy: FocusStoreSnapshot())
    var macReplica = SyncReplica(legacy: FocusStoreSnapshot())
    var phoneReminder: TaskReminderRequest?

    func exchange() {
        let phoneChanges = phoneReplica.pending
        let macChanges = macReplica.pending
        for change in phoneChanges { macReplica.receive(change) }
        for change in macChanges { phoneReplica.receive(change) }
        phone = phoneReplica.project(onto: phone)
        mac = macReplica.project(onto: mac)
    }
}

@MainActor
enum CloudSyncBDDSteps {
    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        let now = YishiBDDWorld.referenceDate
        try registry.register(#"the (phone|Mac) has a local task named "([^"]+)""#) { world, captures in
            let task = TaskItem(title: captures[1], createdAt: now)
            let snapshot = FocusStoreSnapshot(tasks: [task], selectedTaskID: task.id)
            if captures[0] == "phone" {
                world.sync.phone = snapshot
                world.sync.phoneReplica = SyncReplica(legacy: snapshot)
            } else {
                world.sync.mac = snapshot
                world.sync.macReplica = SyncReplica(legacy: snapshot)
            }
        }
        try registry.register(#"the phone and Mac exchange their pending records"#) { world, _ in
            world.sync.exchange()
        }
        try registry.register(#"both devices have exactly the tasks "([^"]+)" and "([^"]+)""#) { world, captures in
            #expect(world.sync.phone.tasks.map(\.title).sorted() == captures)
            #expect(world.sync.mac.tasks.map(\.title).sorted() == captures)
        }
        try registry.register(#"the phone deletes the task while offline"#) { world, _ in
            let old = world.sync.phone
            world.sync.phone.tasks = []
            world.sync.phoneReplica.capture(old: old, new: world.sync.phone, now: now.addingTimeInterval(1))
        }
        try registry.register(#"the Mac later renames the task to "([^"]+)""#) { world, captures in
            let old = world.sync.mac
            let index = try #require(old.tasks.indices.first)
            world.sync.mac.tasks[index].title = captures[0]
            world.sync.macReplica.capture(old: old, new: world.sync.mac, now: now.addingTimeInterval(2))
        }
        try registry.register(#"neither device has the task"#) { world, _ in
            #expect(world.sync.phone.tasks.isEmpty)
            #expect(world.sync.mac.tasks.isEmpty)
        }
        try registry.register(#"the phone delivered the reminder of a task named "([^"]+)""#) { world, captures in
            let task = TaskItem(title: captures[0], deadline: now, reminder: .atTime, createdAt: now)
            world.sync.phone = FocusStoreSnapshot(tasks: [task])
            world.sync.phoneReplica = SyncReplica(legacy: world.sync.phone)
            world.sync.phoneReminder = TaskReminderRequest.desired(for: [task], after: now.addingTimeInterval(-60)).first
        }
        try registry.register("the phone keeps the delivered reminder") { world, _ in
            let reminder = try #require(world.sync.phoneReminder), task = try #require(world.sync.phone.tasks.first)
            #expect(task.title != reminder.members.first?.title)
            #expect(reminder.hasCurrentMember(in: [task.id: task]))
        }
        try registerQueueSteps(on: registry)
    }

    private static func registerQueueSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        let now = YishiBDDWorld.referenceDate
        try registry.register(#"the phone has a queue with "([^"]+)" ahead of "([^"]+)""#) { world, captures in
            let items = captures.map { QueueItem(title: $0, createdAt: now) }
            world.sync.phone.queues = [
                BudgetedQueue(name: "Work", cadence: .daily(targetMinutes: 10), items: items, createdAt: now)
            ]
            world.sync.phoneReplica = SyncReplica(legacy: world.sync.phone)
        }
        let settleStep = #"the phone moves the second item to the front and settles ([0-9]+) seconds on it"#
        try registry.register(settleStep) { world, captures in
            let seconds = try #require(Double(captures[0]))
            let old = world.sync.phone
            let queue = try #require(old.queues.first)
            let item = try #require(queue.items.last)
            let endedAt = now.addingTimeInterval(seconds)
            world.sync.phone.queues[0].items.reverse()
            world.sync.phone.queues[0].items[0].spentSeconds = seconds
            world.sync.phone.sessions = [
                FocusSession(
                    taskID: item.id, taskTitle: item.title, startedAt: now, endedAt: endedAt,
                    plannedSeconds: 60, actualSeconds: seconds, outcome: .completed, queueID: queue.id, queueItemID: item.id
                )
            ]
            world.sync.phoneReplica.capture(old: old, new: world.sync.phone, now: endedAt)
        }
        let orderStep = #"both devices show "([^"]+)" before "([^"]+)" with ([0-9]+) settled seconds on "([^"]+)""#
        try registry.register(orderStep) { world, captures in
            let seconds = try #require(Double(captures[2]))
            for snapshot in [world.sync.phone, world.sync.mac] {
                let items = try #require(snapshot.queues.first?.items)
                #expect(items.map(\.title) == Array(captures.prefix(2)))
                #expect(items.first(where: { $0.title == captures[3] })?.spentSeconds == seconds)
            }
        }
    }
}
