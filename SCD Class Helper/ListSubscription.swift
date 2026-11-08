import Foundation
import SwiftData

/// A person whose newly published lists should show up in the Subscriptions tab.
@Model
final class ListSubscription {
    // CloudKit sync needs defaults on every property and no unique constraints.
    var owner: String = ""
    var ownerName: String = ""
    var subscribedAt: Date = Date.now
    var lastChecked: Date?

    init(owner: String, ownerName: String) {
        self.owner = owner
        self.ownerName = ownerName
    }

    var displayName: String { ownerName.isEmpty ? owner : ownerName }
}

/// A public list that arrived through a subscription. Only the summary is kept; the full list is
/// fetched when opened. A dismissed list stays on record so a later refresh doesn't bring it back.
@Model
final class SubscribedList {
    var listID: Int = 0
    var owner: String = ""
    var ownerName: String = ""
    var name: String = ""
    var type: String = ""
    var date: String?
    var itemCount: Int = 0
    var addedAt: Date = Date.now
    var isDismissed: Bool = false

    init(summary: DanceListSummary, isDismissed: Bool) {
        listID = summary.id
        owner = summary.owner
        ownerName = summary.ownerFullname ?? ""
        name = summary.name
        type = summary.type
        date = summary.date
        itemCount = summary.itemCount
        self.isDismissed = isDismissed
    }

    func update(from summary: DanceListSummary) {
        name = summary.name
        if let ownerFullname = summary.ownerFullname, !ownerFullname.isEmpty { ownerName = ownerFullname }
        type = summary.type
        date = summary.date
        itemCount = summary.itemCount
    }
}

enum SubscriptionService {
    /// Looks up everything an owner has published. The API's owner filter may match loosely, so
    /// results are narrowed to the exact username.
    static func publishedLists(owner: String) async throws -> [DanceListSummary] {
        let pageSize = 50
        var all: [DanceListSummary] = []
        for page in 0..<10 {
            let result = try await StrathspeyClient.shared.searchLists(owner: owner, limit: pageSize, offset: page * pageSize)
            all += result.items
            if result.items.count < pageSize { break }
        }
        return all.filter { $0.owner.caseInsensitiveCompare(owner) == .orderedSame }
    }

    /// Starts following `owner`. Existing lists are recorded as dismissed unless `includePast`, so
    /// only lists published later appear.
    @MainActor
    @discardableResult
    static func subscribe(owner: String, lists: [DanceListSummary], includePast: Bool, in context: ModelContext) -> ListSubscription {
        let subscription = ListSubscription(owner: lists.first?.owner ?? owner, ownerName: lists.first?.ownerFullname ?? "")
        subscription.lastChecked = .now
        context.insert(subscription)
        Telemetry.shared.event("list.subscribe", attributes: ["list.count": lists.count, "list.include_past": includePast])
        for summary in lists {
            context.insert(SubscribedList(summary: summary, isDismissed: !includePast))
        }
        return subscription
    }

    /// Adds lists the subscription hasn't seen before and refreshes details of known ones.
    /// Returns the number of new lists.
    @MainActor
    @discardableResult
    static func merge(_ summaries: [DanceListSummary], for subscription: ListSubscription, known: [SubscribedList], in context: ModelContext) -> Int {
        var byID: [Int: SubscribedList] = [:]
        for list in known where list.owner.caseInsensitiveCompare(subscription.owner) == .orderedSame {
            byID[list.listID] = list
        }
        var added = 0
        for summary in summaries {
            if let ownerFullname = summary.ownerFullname, !ownerFullname.isEmpty {
                subscription.ownerName = ownerFullname
            }
            if let existing = byID[summary.id] {
                existing.update(from: summary)
            } else {
                let list = SubscribedList(summary: summary, isDismissed: false)
                context.insert(list)
                byID[summary.id] = list
                added += 1
            }
        }
        subscription.lastChecked = .now
        return added
    }

    /// Checks every subscription for new lists. Returns an error message if any check failed.
    /// Unless `force`, subscriptions checked in the last 15 minutes are skipped.
    @MainActor
    static func refreshDue(_ subscriptions: [ListSubscription], known: [SubscribedList], force: Bool, in context: ModelContext) async -> String? {
        #if DEBUG
        if TestMode.isUITesting { return nil }
        #endif
        let due = subscriptions.filter { force || ($0.lastChecked ?? .distantPast).timeIntervalSinceNow < -15 * 60 }
        guard !due.isEmpty else { return nil }
        return await refresh(due, known: known, in: context)
    }

    @MainActor
    static func refresh(_ subscriptions: [ListSubscription], known: [SubscribedList], in context: ModelContext) async -> String? {
        #if DEBUG
        if TestMode.isUITesting { return nil }
        #endif
        var failure: String?
        for subscription in subscriptions {
            do {
                let summaries = try await publishedLists(owner: subscription.owner)
                merge(summaries, for: subscription, known: known, in: context)
            } catch {
                Telemetry.shared.error("list.subscription.refresh.failed", error)
                failure = "Couldn't check \(subscription.displayName): \(error.localizedDescription)"
            }
        }
        return failure
    }

    /// Stops following and forgets everything that came from the subscription.
    @MainActor
    static func unsubscribe(_ subscription: ListSubscription, lists: [SubscribedList], in context: ModelContext) {
        for list in lists where list.owner.caseInsensitiveCompare(subscription.owner) == .orderedSame {
            context.delete(list)
        }
        context.delete(subscription)
    }
}
