import Foundation
import SwiftData
import Testing
@testable import SCD_Class_Helper

@MainActor
struct SubscriptionTests {
    private static var containers: [ModelContainer] = []

    private func makeContext() throws -> ModelContext {
        let schema = Schema([SavedList.self, ClassPlan.self, ClassPlanItem.self, OwnedPublication.self, BookCollection.self, CollectionBook.self, ListSubscription.self, SubscribedList.self, DanceAttachment.self])
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        Self.containers.append(container)
        return container.mainContext
    }

    private func summary(_ id: Int, owner: String = "alice", name: String = "List") -> DanceListSummary {
        DanceListSummary(id: id, name: "\(name) \(id)", owner: owner, ownerFullname: "Alice A", type: "Class", date: "2026-01-0\(id % 9 + 1)", itemCount: 5)
    }

    private func lists(_ context: ModelContext) throws -> [SubscribedList] {
        try context.fetch(FetchDescriptor<SubscribedList>())
    }

    @Test func subscribingWithoutPastListsHidesExistingOnes() throws {
        let context = try makeContext()
        let subscription = SubscriptionService.subscribe(owner: "alice", lists: [summary(1), summary(2)], includePast: false, in: context)
        let stored = try lists(context)
        #expect(stored.count == 2)
        #expect(stored.allSatisfy { $0.isDismissed })
        #expect(subscription.owner == "alice")
        #expect(subscription.ownerName == "Alice A")
    }

    @Test func subscribingWithPastListsShowsThem() throws {
        let context = try makeContext()
        SubscriptionService.subscribe(owner: "alice", lists: [summary(1), summary(2)], includePast: true, in: context)
        #expect(try lists(context).allSatisfy { !$0.isDismissed })
    }

    @Test func mergeAddsOnlyNewLists() throws {
        let context = try makeContext()
        let subscription = SubscriptionService.subscribe(owner: "alice", lists: [summary(1)], includePast: false, in: context)
        let added = SubscriptionService.merge([summary(1), summary(2)], for: subscription, known: try lists(context), in: context)
        #expect(added == 1)
        let stored = try lists(context)
        #expect(stored.count == 2)
        #expect(stored.first { $0.listID == 1 }?.isDismissed == true)
        #expect(stored.first { $0.listID == 2 }?.isDismissed == false)
    }

    @Test func dismissedListsStayDismissedAfterRefresh() throws {
        let context = try makeContext()
        let subscription = SubscriptionService.subscribe(owner: "alice", lists: [summary(1)], includePast: true, in: context)
        try lists(context).first?.isDismissed = true
        let added = SubscriptionService.merge([summary(1)], for: subscription, known: try lists(context), in: context)
        #expect(added == 0)
        #expect(try lists(context).first?.isDismissed == true)
    }

    @Test func mergeRefreshesDetailsOfKnownLists() throws {
        let context = try makeContext()
        let subscription = SubscriptionService.subscribe(owner: "alice", lists: [summary(1)], includePast: true, in: context)
        let renamed = DanceListSummary(id: 1, name: "Renamed", owner: "alice", ownerFullname: "Alice A", type: "Function", date: "2026-02-02", itemCount: 9)
        SubscriptionService.merge([renamed], for: subscription, known: try lists(context), in: context)
        let stored = try #require(try lists(context).first)
        #expect(stored.name == "Renamed")
        #expect(stored.itemCount == 9)
    }

    @Test func subscribedListShowsOwnerNameInsteadOfUsername() throws {
        let list = SubscribedList(summary: summary(1), isDismissed: false)
        #expect(list.subtitle.contains("Alice A"))
        #expect(!list.subtitle.contains("alice"))
    }

    @Test func mergeUpdatesSubscriptionOwnerName() throws {
        let context = try makeContext()
        let subscription = SubscriptionService.subscribe(owner: "alice", lists: [summary(1)], includePast: true, in: context)
        subscription.ownerName = ""
        SubscriptionService.merge([summary(1)], for: subscription, known: try lists(context), in: context)
        #expect(subscription.displayName == "Alice A")
    }

    @Test func unsubscribingOnlyRemovesThatOwnersLists() throws {
        let context = try makeContext()
        let alice = SubscriptionService.subscribe(owner: "alice", lists: [summary(1)], includePast: true, in: context)
        SubscriptionService.subscribe(owner: "bob", lists: [summary(2, owner: "bob")], includePast: true, in: context)
        SubscriptionService.unsubscribe(alice, lists: try lists(context), in: context)
        try context.save()
        #expect(try lists(context).map(\.owner) == ["bob"])
        #expect(try context.fetch(FetchDescriptor<ListSubscription>()).map(\.owner) == ["bob"])
    }
}
