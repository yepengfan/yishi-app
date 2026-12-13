#if os(iOS)
import Foundation
import HealthKit
import UIKit
import YishiCore

@MainActor
public final class AppleHealthMindfulBreakWriter: MindfulBreakWriting {
    private lazy var store = HKHealthStore()
    private let type = HKCategoryType(.mindfulSession)

    public static var isSupported: Bool {
        UIDevice.current.userInterfaceIdiom == .phone && HKHealthStore.isHealthDataAvailable()
    }

    public init() {}

    public var authorization: MindfulBreakAuthorization {
        guard Self.isSupported else { return .unavailable }
        switch store.authorizationStatus(for: type) {
        case .notDetermined: return .notDetermined
        case .sharingDenied: return .denied
        case .sharingAuthorized: return .authorized
        @unknown default: return .unavailable
        }
    }

    public func requestAuthorization() async throws {
        try await store.requestAuthorization(toShare: [type], read: [])
    }

    public func write(_ sample: MindfulBreakSample) async throws {
        let categorySample = HKCategorySample(
            type: type,
            value: HKCategoryValue.notApplicable.rawValue,
            start: sample.startedAt,
            end: sample.endedAt,
            metadata: [HKMetadataKeySyncIdentifier: sample.syncIdentifier, HKMetadataKeySyncVersion: sample.syncVersion]
        )
        try await store.save(categorySample)
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--demo-health-replay") {
            // Exercise a retry after HealthKit committed and before the journal was acknowledged.
            throw CocoaError(.fileWriteUnknown)
        }
        #endif
    }

    #if DEBUG && targetEnvironment(simulator)
    static func simulatorSamples() async throws -> String {
        let source = HKQuery.predicateForObjects(from: .default())
        let query = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.mindfulSession), predicate: source)],
            sortDescriptors: [SortDescriptor(\HKCategorySample.startDate)]
        )
        let samples = try await query.result(for: HKHealthStore())
        return samples.map {
            let id = $0.metadata?[HKMetadataKeySyncIdentifier] as? String ?? "missing"
            let version = $0.metadata?[HKMetadataKeySyncVersion] as? Int ?? 0
            return "\(id)|\(version)|\($0.value)|\($0.startDate.timeIntervalSince1970)|\($0.endDate.timeIntervalSince1970)"
        }.joined(separator: ";")
    }
    #endif
}
#endif
