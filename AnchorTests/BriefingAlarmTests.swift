import Foundation
import SwiftData
import XCTest
@testable import Anchor

/// Briefing times, alarm planning and the alarm scheduler with a fake AlarmKit (PLAN-007).
/// Thursday 10 September 2026, UTC.
@MainActor
final class BriefingAlarmTests: XCTestCase {
    private let planner = BriefingAlarmPlanner(calendar: briefingCalendar)

    // MARK: - Briefing times (P5-C)

    func testBriefingFollowsWakePlusTheOffsetAndSkipsPastMornings() {
        let nights = planner.mornings(from: briefingDate(10, 9, 0)).map { ($0.morning, normalNight(before: $0.morning)) }
        var settings = BriefingSettings.default
        settings.offsetMinutes = 15
        let slots = planner.slots(now: briefingDate(10, 9, 0), nights: nights, settings: settings)
        XCTAssertEqual(slots.count, BriefingAlarmPlanner.horizonDays - 1, "Today's 07:15 has passed")
        XCTAssertEqual(slots.first?.fireAt, briefingDate(11, 7, 15))
        XCTAssertEqual(slots.first?.day, briefingDate(11, 0, 0))
    }

    func testTheOffsetIsClampedToAnHour() {
        var settings = BriefingSettings.default
        settings.offsetMinutes = 500
        let slots = planner.slots(now: briefingDate(10, 1, 0), nights: [(briefingDate(10, 0, 0), normalNight(before: briefingDate(10, 0, 0)))], settings: settings)
        XCTAssertEqual(slots.first?.fireAt, briefingDate(10, 8, 0))
    }

    func testLateWorkMovesTheBriefingLaterNeverEarlier() {
        let late = SleepPlan.default.night(of: briefingDate(9, 12, 0), workEndsAt: briefingDate(10, 0, 30), calendar: briefingCalendar)
        let slots = planner.slots(now: briefingDate(9, 23, 0), nights: [(briefingDate(10, 0, 0), late)], settings: .default)
        XCTAssertEqual(slots.first?.fireAt, briefingDate(10, 7, 30))
        XCTAssertEqual(slots.first?.wakeMoved, true)

        let early = SleepPlan.default.night(of: briefingDate(9, 12, 0), workEndsAt: briefingDate(9, 18, 0), calendar: briefingCalendar)
        XCTAssertEqual(planner.slots(now: briefingDate(9, 23, 0), nights: [(briefingDate(10, 0, 0), early)], settings: .default).first?.fireAt, briefingDate(10, 7, 0))
    }

    func testTheBriefingOffGivesNothing() {
        var settings = BriefingSettings.default
        settings.enabled = false
        let slots = planner.slots(now: briefingDate(10, 1, 0), nights: [(briefingDate(10, 0, 0), normalNight(before: briefingDate(10, 0, 0)))], settings: settings)
        XCTAssertTrue(slots.isEmpty)
    }

    func testADaylightSavingMorningKeepsTheWallClockWake() throws {
        var london = Calendar(identifier: .gregorian)
        london.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/London"))
        let dstPlanner = BriefingAlarmPlanner(calendar: london)
        // Clocks go forward at 01:00 on Sunday 29 March 2026.
        let now = try XCTUnwrap(london.date(from: DateComponents(year: 2026, month: 3, day: 28, hour: 20)))
        let nights = dstPlanner.mornings(from: now).map { ($0.morning, SleepPlan.default.night(of: $0.evening, calendar: london)) }
        let sunday = try XCTUnwrap(dstPlanner.slots(now: now, nights: nights, settings: .default).first { london.component(.day, from: $0.fireAt) == 29 })
        XCTAssertEqual(london.component(.hour, from: sunday.fireAt), 7)
        XCTAssertEqual(london.component(.minute, from: sunday.fireAt), 0)
    }

    // MARK: - Which alarms (P5-B, P5-F)

    func testAlarmsNeedTheAlarmOnPermissionAndNotAway() {
        let slots = [BriefingSlot(day: briefingDate(11, 0, 0), fireAt: briefingDate(11, 7, 0), wakeMoved: false)]
        XCTAssertEqual(planner.alarmTimes(slots: slots, settings: .default, mode: .normal, authorization: .authorized), [briefingDate(11, 7, 0)])
        XCTAssertEqual(planner.alarmTimes(slots: slots, settings: .default, mode: .away, authorization: .authorized), [])
        XCTAssertEqual(planner.alarmTimes(slots: slots, settings: .default, mode: .normal, authorization: .notDetermined), [])
        XCTAssertEqual(planner.alarmTimes(slots: slots, settings: .default, mode: .normal, authorization: .denied), [])
        var off = BriefingSettings.default
        off.alarmEnabled = false
        XCTAssertEqual(planner.alarmTimes(slots: slots, settings: off, mode: .normal, authorization: .authorized), [])
        var briefingOff = BriefingSettings.default
        briefingOff.enabled = false
        XCTAssertEqual(planner.alarmTimes(slots: slots, settings: briefingOff, mode: .normal, authorization: .authorized), [])
    }

    func testReconcileKeepsMatchingAlarmsAndReplacesMovedOnes() {
        let keep = UUID(), moved = UUID()
        let changes = planner.reconcile(
            scheduled: [keep: briefingDate(11, 7, 0), moved: briefingDate(12, 7, 0)],
            planned: [briefingDate(11, 7, 0), briefingDate(12, 7, 30), briefingDate(13, 7, 0)]
        )
        XCTAssertEqual(changes.cancel, [moved])
        XCTAssertEqual(changes.add, [briefingDate(12, 7, 30), briefingDate(13, 7, 0)])
    }

    // MARK: - Scheduler with a fake AlarmKit

    func testSchedulingMovingAndCancelling() async {
        let client = FakeAlarmClient(authorization: .authorized)
        let first = slots(hours: [7, 7])
        var state = await BriefingAlarmScheduler.sync(slots: first, settings: .default, mode: .normal, client: client, calendar: briefingCalendar)
        XCTAssertEqual(Set(client.alarms.values), Set(first.map(\.fireAt)))
        XCTAssertEqual(state, .scheduled(next: briefingDate(11, 7, 0)))

        // Same plan again: nothing changes.
        let ids = Set(client.alarms.keys)
        await BriefingAlarmScheduler.sync(slots: first, settings: .default, mode: .normal, client: client, calendar: briefingCalendar)
        XCTAssertEqual(Set(client.alarms.keys), ids)
        XCTAssertEqual(client.scheduleCalls, 2)

        // Late work moves tomorrow's wake: that alarm is replaced, the other kept.
        let moved = slots(hours: [8, 7])
        await BriefingAlarmScheduler.sync(slots: moved, settings: .default, mode: .normal, client: client, calendar: briefingCalendar)
        XCTAssertEqual(Set(client.alarms.values), Set(moved.map(\.fireAt)))
        XCTAssertEqual(client.cancelled.count, 1)

        // Away mode: every alarm goes.
        state = await BriefingAlarmScheduler.sync(slots: moved, settings: .default, mode: .away, client: client, calendar: briefingCalendar)
        XCTAssertTrue(client.alarms.isEmpty)
        XCTAssertEqual(state, .away)
    }

    func testTurningTheAlarmOffCancelsIt() async {
        let client = FakeAlarmClient(authorization: .authorized)
        await BriefingAlarmScheduler.sync(slots: slots(hours: [7]), settings: .default, mode: .normal, client: client, calendar: briefingCalendar)
        var off = BriefingSettings.default
        off.alarmEnabled = false
        let state = await BriefingAlarmScheduler.sync(slots: slots(hours: [7]), settings: off, mode: .normal, client: client, calendar: briefingCalendar)
        XCTAssertTrue(client.alarms.isEmpty)
        XCTAssertEqual(state, .off)
    }

    func testWithoutPermissionNothingIsScheduledOrAsked() async {
        let client = FakeAlarmClient(authorization: .notDetermined)
        var state = await BriefingAlarmScheduler.sync(slots: slots(hours: [7]), settings: .default, mode: .normal, client: client, calendar: briefingCalendar)
        XCTAssertEqual(state, .needsPermission)
        XCTAssertEqual(client.authorizationRequests, 0, "Sync never prompts")
        client.authorization = .denied
        state = await BriefingAlarmScheduler.sync(slots: slots(hours: [7]), settings: .default, mode: .normal, client: client, calendar: briefingCalendar)
        XCTAssertEqual(state, .denied)
        XCTAssertEqual(client.scheduleCalls, 0)
    }

    func testTheAlarmLimitStopsSchedulingAndIsReported() async {
        let client = FakeAlarmClient(authorization: .authorized)
        client.limit = 1
        let state = await BriefingAlarmScheduler.sync(slots: slots(hours: [7, 7, 7]), settings: .default, mode: .normal, client: client, calendar: briefingCalendar)
        XCTAssertEqual(state, .failed)
        XCTAssertEqual(client.alarms.count, 1)
        XCTAssertEqual(client.scheduleCalls, 2, "Stops at the first limit error")
    }

    func testTwoAllowTapsAskOnce() async {
        let client = FakeAlarmClient(authorization: .notDetermined)
        client.grantsOnRequest = true
        async let first = BriefingAlarmScheduler.requestAuthorization(client: client)
        async let second = BriefingAlarmScheduler.requestAuthorization(client: client)
        let results = await [first, second]
        XCTAssertEqual(results, [.authorized, .authorized])
        XCTAssertEqual(client.authorizationRequests, 1)
    }

    // MARK: - The alarm offer

    func testAllowOnTheOfferKeepsTheAlarmOnAndAsksOnce() async throws {
        let container = try ModelContainer(for: AnchorSchema.make(), configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        let context = container.mainContext
        let client = FakeAlarmClient(authorization: .notDetermined)
        await BriefingAlarmScheduler.answerOffer(allow: true, context: context, client: client)
        let prefs = try XCTUnwrap(try context.fetch(FetchDescriptor<NotificationPreferences>()).first)
        XCTAssertTrue(prefs.briefingAlarmCardAnswered)
        XCTAssertTrue(prefs.briefingAlarmEnabled)
        XCTAssertEqual(client.authorizationRequests, 1)
    }

    func testNotNowOnTheOfferTurnsTheAlarmOffWithoutAsking() async throws {
        let container = try ModelContainer(for: AnchorSchema.make(), configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        let context = container.mainContext
        let client = FakeAlarmClient(authorization: .notDetermined)
        await BriefingAlarmScheduler.answerOffer(allow: false, context: context, client: client)
        let prefs = try XCTUnwrap(try context.fetch(FetchDescriptor<NotificationPreferences>()).first)
        XCTAssertTrue(prefs.briefingAlarmCardAnswered)
        XCTAssertFalse(prefs.briefingAlarmEnabled)
        XCTAssertTrue(prefs.briefingEnabled, "The briefing notification stays on")
        XCTAssertEqual(client.authorizationRequests, 0)
    }

    // MARK: - Through the notification refresh

    func testRefreshPlansTheBriefingNotificationAndAlarms() async throws {
        let container = try ModelContainer(for: AnchorSchema.make(), configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        let context = container.mainContext
        try SeedData.seedIfNeeded(context: context)
        let profile = UserProfile(age: 30, currentMode: .normal)
        context.insert(profile)
        try context.save()
        let center = FakeNotificationCenter()
        let client = FakeAlarmClient(authorization: .authorized)
        let now = briefingDate(10, 5, 0)

        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: briefingCalendar, alarmClient: client)

        let briefings = center.pending.filter { $0.payload.kind == .morningBriefing }.sorted { ($0.fireAt ?? .distantPast) < ($1.fireAt ?? .distantPast) }
        XCTAssertEqual(briefings.count, BriefingAlarmPlanner.horizonDays)
        XCTAssertEqual(briefings.first?.identifier, "anchor.briefing.morning.20260910")
        XCTAssertEqual(briefings.first?.fireAt, briefingDate(10, 7, 0))
        XCTAssertEqual(briefings.first?.title, "Good morning")
        XCTAssertFalse(briefings.first?.body.isEmpty ?? true)
        XCTAssertEqual(client.alarms.count, BriefingAlarmPlanner.horizonDays)
        XCTAssertTrue(center.categoryIdentifiers.contains("anchor.briefing"))

        // Away: the notification stays, the alarms go (P5-F).
        profile.currentMode = .away
        try context.save()
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: briefingCalendar, alarmClient: client)
        XCTAssertEqual(center.pending.filter { $0.payload.kind == .morningBriefing }.count, BriefingAlarmPlanner.horizonDays)
        XCTAssertTrue(client.alarms.isEmpty)

        // Briefing off: both go.
        let prefs = try XCTUnwrap(try context.fetch(FetchDescriptor<NotificationPreferences>()).first)
        prefs.briefingEnabled = false
        profile.currentMode = .normal
        try context.save()
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: briefingCalendar, alarmClient: client)
        XCTAssertTrue(center.pending.filter { $0.payload.kind == .morningBriefing }.isEmpty)
        XCTAssertTrue(client.alarms.isEmpty)
    }

    func testAlarmsStillSyncWhenNotificationsAreDenied() async throws {
        let container = try ModelContainer(for: AnchorSchema.make(), configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        let context = container.mainContext
        try SeedData.seedIfNeeded(context: context)
        context.insert(UserProfile(age: 30, currentMode: .normal))
        try context.save()
        let center = FakeNotificationCenter()
        center.status = .denied
        let client = FakeAlarmClient(authorization: .authorized)
        await NotificationScheduler.refresh(context: context, center: center, now: briefingDate(10, 5, 0), calendar: briefingCalendar, alarmClient: client)
        XCTAssertTrue(center.pending.isEmpty)
        XCTAssertEqual(client.alarms.count, BriefingAlarmPlanner.horizonDays)
    }

    func testUnitTestsNeverGetTheRealAlarmClient() {
        XCTAssertNil(BriefingAlarmScheduler.systemClient)
    }

    // MARK: - First V4 run (your decision: all reminders off keeps the briefing off)

    func testAllRemindersOffTurnsTheBriefingOffOnce() throws {
        let (context, container, defaults, suite) = try upgradeFixture()
        defer { defaults.removePersistentDomain(forName: suite); withExtendedLifetime(container) {} }
        let prefs = NotificationPreferences(gymEnabled: false, movementEnabled: false, bedtimeEnabled: false, periodicTasksEnabled: false)
        prefs.blockRemindersEnabled = false
        context.insert(prefs)

        XCTAssertTrue(BriefingUpgrade.applyOnce(in: context, defaults: defaults))
        XCTAssertFalse(prefs.briefingEnabled)
        XCTAssertFalse(prefs.briefingAlarmEnabled)
        XCTAssertTrue(prefs.briefingAlarmCardAnswered, "The alarm card won't ask")

        // You turn it back on later: it stays on.
        prefs.briefingEnabled = true
        XCTAssertFalse(BriefingUpgrade.applyOnce(in: context, defaults: defaults))
        XCTAssertTrue(prefs.briefingEnabled)
        XCTAssertNil(BriefingUpgrade.markerDefaults, "Tests never use the app's real defaults")
    }

    func testAnyReminderOnKeepsTheBriefingOn() throws {
        let (context, container, defaults, suite) = try upgradeFixture()
        defer { defaults.removePersistentDomain(forName: suite); withExtendedLifetime(container) {} }
        let prefs = NotificationPreferences(gymEnabled: false, movementEnabled: false, bedtimeEnabled: true, periodicTasksEnabled: false)
        context.insert(prefs)
        XCTAssertFalse(BriefingUpgrade.applyOnce(in: context, defaults: defaults))
        XCTAssertTrue(prefs.briefingEnabled)
        XCTAssertTrue(prefs.briefingAlarmEnabled)
        XCTAssertTrue(defaults.bool(forKey: BriefingUpgrade.markerKey), "Decided once, even when nothing changes")

        // Turning everything off afterwards doesn't touch the briefing.
        prefs.bedtimeEnabled = false
        prefs.blockRemindersEnabled = false
        XCTAssertFalse(BriefingUpgrade.applyOnce(in: context, defaults: defaults))
        XCTAssertTrue(prefs.briefingEnabled)
    }

    func testWakeCheckStartsOnlyWhereTheAlarmWasOnAndOnlyOnce() throws {
        for alarmOn in [true, false] {
            let (context, container, defaults, suite) = try upgradeFixture()
            defer { defaults.removePersistentDomain(forName: suite); withExtendedLifetime(container) {} }
            let prefs = NotificationPreferences()
            prefs.briefingAlarmEnabled = alarmOn
            context.insert(prefs)

            WakeCheckUpgrade.applyOnce(in: context, defaults: defaults)
            XCTAssertEqual(prefs.wakeCheckEnabled, alarmOn)
            XCTAssertEqual(prefs.sleepQuestionEnabled, alarmOn)
            XCTAssertTrue(prefs.followUpEnabled, "Untouched")

            // You change them later: the rule has already run.
            prefs.wakeCheckEnabled = !alarmOn
            prefs.sleepQuestionEnabled = !alarmOn
            WakeCheckUpgrade.applyOnce(in: context, defaults: defaults)
            XCTAssertEqual(prefs.wakeCheckEnabled, !alarmOn)
            XCTAssertEqual(prefs.sleepQuestionEnabled, !alarmOn)
        }
    }

    func testWakeCheckUpgradeWaitsForPreferences() throws {
        let (context, container, defaults, suite) = try upgradeFixture()
        defer { defaults.removePersistentDomain(forName: suite); withExtendedLifetime(container) {} }
        WakeCheckUpgrade.applyOnce(in: context, defaults: defaults)
        XCTAssertFalse(defaults.bool(forKey: WakeCheckUpgrade.markerKey))
    }

    func testWithoutPreferencesTheRuleWaits() throws {
        let (context, container, defaults, suite) = try upgradeFixture()
        defer { defaults.removePersistentDomain(forName: suite); withExtendedLifetime(container) {} }
        XCTAssertFalse(BriefingUpgrade.applyOnce(in: context, defaults: defaults))
        XCTAssertFalse(defaults.bool(forKey: BriefingUpgrade.markerKey))
    }

    private func upgradeFixture() throws -> (ModelContext, ModelContainer, UserDefaults, String) {
        let container = try ModelContainer(for: AnchorSchema.make(), configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        let suite = "BriefingUpgradeTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        return (container.mainContext, container, defaults, suite)
    }

    // MARK: - Helpers

    private func normalNight(before morning: Date) -> SleepWindow {
        let evening = briefingCalendar.date(byAdding: .day, value: -1, to: morning)!
        return SleepPlan.default.night(of: evening, calendar: briefingCalendar)
    }

    /// One slot per hour given, on consecutive mornings from 11 September.
    private func slots(hours: [Int]) -> [BriefingSlot] {
        hours.enumerated().map { index, hour in
            BriefingSlot(day: briefingDate(11 + index, 0, 0), fireAt: briefingDate(11 + index, hour, 0), wakeMoved: false)
        }
    }
}

/// In-memory stand-in for AlarmKit.
final class FakeAlarmClient: AlarmClient, @unchecked Sendable {
    var authorization: AlarmAuthorization
    var grantsOnRequest = true
    var limit = Int.max
    private(set) var alarms: [UUID: Date] = [:]
    private(set) var cancelled: [UUID] = []
    private(set) var scheduleCalls = 0
    private(set) var authorizationRequests = 0

    init(authorization: AlarmAuthorization) {
        self.authorization = authorization
    }

    func requestAuthorization() async -> AlarmAuthorization {
        authorizationRequests += 1
        // Let a second caller arrive while this request is "showing".
        await Task.yield()
        authorization = grantsOnRequest ? .authorized : .denied
        return authorization
    }

    func scheduledAlarms() -> [UUID: Date] { alarms }

    func schedule(id: UUID, at date: Date, title: String) async throws {
        scheduleCalls += 1
        guard alarms.count < limit else { throw AlarmClientError.limitReached }
        alarms[id] = date
    }

    func cancel(id: UUID) {
        alarms[id] = nil
        cancelled.append(id)
    }
}
