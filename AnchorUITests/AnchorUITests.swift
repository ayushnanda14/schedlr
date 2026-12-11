import XCTest

/// PLAN-004 step 7: the acceptance flows, run against a fresh in-memory store (`-ui-testing`,
/// P2-C). Each test launches a new app, so no test depends on another's data, and the
/// simulator's real Anchor data is never opened.
final class AnchorUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        finishOnboardingIfShown()
    }

    // MARK: - Flows

    func testLaunchLandsOnToday() {
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.tabBars.buttons["Today"].isSelected)
        XCTAssertTrue(app.buttons["today.add"].exists, "Quick capture should be on Today")
        XCTAssertTrue(app.descendants(matching: .any)["today.glance"].exists, "Glance figures should show")
    }

    func testCompleteAndUndoChecklistItem() throws {
        let row = try firstUnfinishedChecklistRow()
        let title = row.label
        row.tap()

        let undo = app.buttons["Undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "Completing should offer Undo")
        // A completed item may fold into "Done earlier", so only Undo is checked here.

        undo.tap()
        let restored = app.buttons.matching(NSPredicate(format: "label == %@ AND value == %@", title, "Not done")).firstMatch
        XCTAssertTrue(restored.waitForExistence(timeout: 5), "Undo should restore \(title) as not done")
    }

    func testQuickCaptureAddsABlock() throws {
        // A fixed clock time would land on tomorrow when the test runs late, so use an hour
        // from now, and skip in the last hour of the day.
        let start = Date().addingTimeInterval(3600)
        guard Calendar.current.isDateInToday(start), Calendar.current.component(.hour, from: start) < 23 else {
            throw XCTSkip("Too close to midnight for a block later today.")
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "h:00a"
        let time = formatter.string(from: start).lowercased()

        app.buttons["today.add"].tap()
        let field = app.textViews["capture.text"].exists ? app.textViews["capture.text"] : app.textFields["capture.text"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Stretch \(time) 20 min")

        // Ambiguous drafts offer "Save as commitment" / "Save as task" instead of Save.
        let commitment = app.buttons["capture.saveCommitment"]
        let save = commitment.waitForExistence(timeout: 5) ? commitment : app.buttons["capture.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        let enabled = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: save)
        wait(for: [enabled], timeout: 5)
        save.tap()

        XCTAssertTrue(app.staticTexts["Stretch"].waitForExistence(timeout: 5), "The block should appear on Today")
    }

    func testSwitchingTabs() {
        app.tabBars.buttons["Plan"].tap()
        XCTAssertTrue(app.buttons["plan.workout"].waitForExistence(timeout: 5))

        app.buttons["plan.workout"].tap()
        XCTAssertTrue(app.navigationBars["Workout"].waitForExistence(timeout: 5))

        app.tabBars.buttons["Progress"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["progress.glance"].waitForExistence(timeout: 5))

        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))

        app.tabBars.buttons["Today"].tap()
        XCTAssertTrue(app.buttons["today.add"].waitForExistence(timeout: 5))
    }

    func testRemindersBannerOpensNotificationSettings() throws {
        let banner = app.buttons["today.remindersOff"]
        guard banner.waitForExistence(timeout: 5) else {
            throw XCTSkip("Reminders are allowed on this simulator, so Today shows no banner.")
        }
        banner.tap()
        XCTAssertTrue(app.navigationBars["Notifications"].waitForExistence(timeout: 5))
    }

    // MARK: - Status and Now actions (PLAN-005)

    func testSetAStatusThenUndo() {
        let line = app.buttons["today.status"]
        XCTAssertTrue(line.waitForExistence(timeout: 5))
        line.tap()

        let oneHour = app.buttons["status.estimate.60"]
        XCTAssertTrue(oneHour.waitForExistence(timeout: 5))
        oneHour.tap()
        app.buttons["status.kind.working"].tap()

        XCTAssertTrue(app.buttons["today.status"].waitForExistence(timeout: 5))
        let working = NSPredicate(format: "label == %@", "Status: Working")
        XCTAssertTrue(app.buttons.matching(working).firstMatch.waitForExistence(timeout: 5), "The line should show Working")

        let undo = app.buttons["Undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        undo.tap()
        let unset = NSPredicate(format: "label == %@", "Status not set")
        XCTAssertTrue(app.buttons.matching(unset).firstMatch.waitForExistence(timeout: 5), "Undo should clear the status")
    }

    func testExtendNowThenUndo() {
        app.terminate()
        app.launchArguments = ["-ui-testing", "-ui-testing-current-block"]
        app.launch()
        finishOnboardingIfShown()

        let more = app.buttons["today.now.more"]
        XCTAssertTrue(more.waitForExistence(timeout: 10), "The fixture block should be in Now")
        more.tap()
        let addThirty = app.buttons["Add 30 min"]
        XCTAssertTrue(addThirty.waitForExistence(timeout: 5))
        addThirty.tap()

        let added = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Added 30 min to")).firstMatch
        XCTAssertTrue(added.waitForExistence(timeout: 5), "Extending should confirm with Undo")
        app.buttons["Undo"].tap()
        XCTAssertFalse(added.waitForExistence(timeout: 2))
    }

    // MARK: - Goals (PLAN-006 step 9)

    func testCreateAnInterviewGoalAndAcceptItsWeek() {
        let goalsTab = app.tabBars.buttons["Goals"]
        XCTAssertTrue(goalsTab.waitForExistence(timeout: 10))
        goalsTab.tap()

        let add = app.buttons["goals.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let preset = app.buttons["Interview preparation"]
        XCTAssertTrue(preset.waitForExistence(timeout: 5))
        preset.tap()
        let save = app.buttons["goalEditor.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()

        let goal = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Interview preparation")).firstMatch
        XCTAssertTrue(goal.waitForExistence(timeout: 5), "The new goal should be listed")
        goal.tap()

        let planWeek = app.buttons["goal.planWeek"]
        XCTAssertTrue(planWeek.waitForExistence(timeout: 5))
        planWeek.tap()
        let accept = app.buttons["goalPlan.accept"]
        guard accept.waitForExistence(timeout: 5) else {
            // Late on a Sunday nothing fits; the sheet says so instead.
            XCTAssertTrue(app.staticTexts["No free time left this week"].exists)
            return
        }
        accept.tap()
        XCTAssertTrue(app.descendants(matching: .any)["goal.undo"].waitForExistence(timeout: 5), "Accepting confirms with Undo")
        XCTAssertTrue(app.staticTexts["Coming up"].waitForExistence(timeout: 5))
    }

    func testFinishAMockInterviewAndLeaveANote() {
        app.terminate()
        app.launchArguments = ["-ui-testing", "-ui-testing-goal-session", "mockInterview"]
        app.launch()
        finishOnboardingIfShown()

        let context = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Mock interview")).firstMatch
        XCTAssertTrue(context.waitForExistence(timeout: 10), "Now should say what kind of session it is")
        let done = app.buttons["today.now.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()

        let note = app.descendants(matching: .any)["sessionNote.text"]
        XCTAssertTrue(note.waitForExistence(timeout: 5), "A mock interview asks how it went")
        note.tap()
        note.typeText("Explain trade-offs sooner")
        app.buttons["Save"].tap()
        XCTAssertFalse(note.waitForExistence(timeout: 2))

        app.tabBars.buttons["Goals"].tap()
        let goal = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Interview preparation")).firstMatch
        XCTAssertTrue(goal.waitForExistence(timeout: 5))
        goal.tap()
        let saved = app.staticTexts["Explain trade-offs sooner"]
        for _ in 0..<4 where !saved.exists { app.swipeUp() }
        XCTAssertTrue(saved.exists, "The note should be in the goal's Notes")
    }

    func testFinishATopicSessionRecordsTheTopic() {
        app.terminate()
        app.launchArguments = ["-ui-testing", "-ui-testing-goal-session", "study"]
        app.launch()
        finishOnboardingIfShown()

        let context = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Study · Arrays and strings")).firstMatch
        XCTAssertTrue(context.waitForExistence(timeout: 10), "Now should name the topic")
        let done = app.buttons["today.now.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        XCTAssertFalse(app.descendants(matching: .any)["sessionNote.text"].waitForExistence(timeout: 2), "Only mock interviews ask for a note")

        app.tabBars.buttons["Goals"].tap()
        let goal = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Interview preparation")).firstMatch
        XCTAssertTrue(goal.waitForExistence(timeout: 5))
        goal.tap()
        let topic = app.descendants(matching: .any)["goal.topic.Arrays and strings"]
        for _ in 0..<4 where !topic.exists { app.swipeUp() }
        XCTAssertTrue(topic.exists)
        let learning = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Learning")).firstMatch
        XCTAssertTrue(learning.waitForExistence(timeout: 5), "The studied topic should be in Learning")
    }

    // MARK: - Morning briefing (PLAN-007)

    func testOpenTheMorningBriefingThenDone() {
        app.terminate()
        app.launchArguments = ["-ui-testing", "-ui-testing-morning"]
        app.launch()
        finishOnboardingIfShown()

        let open = app.buttons["today.morning.open"]
        XCTAssertTrue(open.waitForExistence(timeout: 10), "Today should show the Morning section")
        open.tap()
        XCTAssertTrue(app.descendants(matching: .any)["briefing.detail"].waitForExistence(timeout: 5))
        app.navigationBars["Morning briefing"].buttons["Done"].tap()
        XCTAssertTrue(open.waitForExistence(timeout: 5))

        // Done on the section hides it for today.
        app.buttons["Done with the morning briefing for today"].tap()
        XCTAssertTrue(open.waitForNonExistence(timeout: 5))
    }

    func testProposedTodayGalleryControls() {
        app.terminate()
        app.launchArguments = ["-ui-testing", "-anchor-gallery", "5"]
        app.launch()

        for id in ["done", "add15", "pause", "more"] {
            XCTAssertTrue(app.buttons["gallery.now.\(id)"].waitForExistence(timeout: 10), "gallery.now.\(id)")
        }
        let complete = app.buttons["gallery.complete.Lunch"]
        XCTAssertTrue(complete.exists)
        XCTAssertEqual(complete.value as? String, "Not done")
        complete.tap()
        let done = NSPredicate(format: "value == %@", "Done")
        expectation(for: done, evaluatedWith: complete)
        waitForExpectations(timeout: 5)
    }

    func testGalleryMotionControlsStillChangeState() {
        app.terminate()
        app.launchArguments = ["-ui-testing", "-anchor-gallery", "3"]
        app.launch()

        let check = app.buttons["gallery.motion.check"]
        XCTAssertTrue(check.waitForExistence(timeout: 10))
        XCTAssertEqual(check.value as? String, "Not done")
        check.tap()
        expectation(for: NSPredicate(format: "value == %@", "Done"), evaluatedWith: check)
        waitForExpectations(timeout: 5)

        let metric = app.descendants(matching: .any)["gallery.motion.metric"]
        XCTAssertTrue(metric.waitForExistence(timeout: 5))
        XCTAssertTrue(metric.label.contains("3"))
        app.buttons["gallery.motion.increment"].tap()
        expectation(for: NSPredicate(format: "label CONTAINS %@", "4"), evaluatedWith: metric)
        waitForExpectations(timeout: 5)
    }

    // MARK: - One-tap Today (PLAN-018)

    func testAddFifteenMinutesDirectlyOnTheNowCard() {
        launchWithCurrentBlock()
        let add = app.buttons["today.now.add15"]
        XCTAssertTrue(add.waitForExistence(timeout: 10), "+15 min is on the card, not in a menu")
        let range = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "left", "–")).firstMatch
        XCTAssertTrue(range.waitForExistence(timeout: 5))
        let before = range.label
        add.tap()
        let changed = NSPredicate(format: "label != %@", before)
        expectation(for: changed, evaluatedWith: range)
        waitForExpectations(timeout: 5)
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 5))
    }

    func testCompleteANextRowInOneTapThenUndo() throws {
        try skipNearMidnight()
        launchWithCurrentBlock()
        let complete = app.buttons["Mark Next block done"]
        XCTAssertTrue(complete.waitForExistence(timeout: 10), "The Next row has a complete button")
        XCTAssertTrue(complete.identifier.hasPrefix("today.timeline.complete."))
        complete.tap()
        XCTAssertTrue(complete.waitForNonExistence(timeout: 5), "The completed row leaves the timeline")
        let undo = app.buttons["Undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        undo.tap()
        XCTAssertTrue(complete.waitForExistence(timeout: 5), "Undo restores the row")
    }

    func testNextRowLeadingPartIsAButtonThatOpensEdit() throws {
        try skipNearMidnight()
        launchWithCurrentBlock()
        let complete = app.buttons["Mark Next block done"]
        XCTAssertTrue(complete.waitForExistence(timeout: 10))
        XCTAssertTrue(complete.identifier.hasPrefix("today.timeline.complete."), "The complete button stays separate")
        let leading = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "Next block", "30 min")).firstMatch
        XCTAssertTrue(leading.exists, "The row's leading part is a button")
        XCTAssertNotEqual(leading.identifier, complete.identifier)
        // Content scrolls under the glass bottom bar (it is inset, so the row can always clear it);
        // on short phones the row starts beneath the bar, where XCUITest still calls it hittable.
        let barTop = app.buttons["today.add"].frame.minY
        for _ in 0..<4 where leading.frame.maxY > barTop { app.swipeUp() }
        XCTAssertLessThanOrEqual(leading.frame.maxY, barTop, "The row scrolls clear of the bottom bar")
        leading.tap()
        XCTAssertTrue(app.descendants(matching: .any)["schedule.edit.save"].waitForExistence(timeout: 5), "Edit opens")
    }

    func testMoreMenuOnTheNowCardOffersTheRareActions() {
        launchWithCurrentBlock()
        let more = app.buttons["today.now.more"]
        XCTAssertTrue(more.waitForExistence(timeout: 10))
        more.tap()
        for title in ["Done for now", "Edit or move…", "I'm cleaning"] {
            XCTAssertTrue(app.buttons[title].waitForExistence(timeout: 5), title)
        }
    }

    func testAnswerTheSleepQuestionThenUndo() {
        app.terminate()
        app.launchArguments = ["-ui-testing", "-ui-testing-morning"]
        app.launch()
        finishOnboardingIfShown()

        let question = app.buttons["today.morning.sleepQuestion"]
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        question.tap()
        let onTime = app.buttons["sleepQuestion.onTime"]
        XCTAssertTrue(onTime.waitForExistence(timeout: 5))
        onTime.tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        let undo = app.buttons["Undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "Undo notice shows")
        undo.tap()
        XCTAssertTrue(question.waitForExistence(timeout: 5), "Undo brings the question back")
    }

    /// PLAN-019 P19-A: after a night up, the sleep question's Going to bed now logs last night's
    /// bedtime. The app runs in a time zone where it is 9-something in the morning: after the
    /// usual wake, before noon.
    func testGoingToBedAfterANightUpLogsLastNight() {
        app.terminate()
        app.launchArguments = ["-ui-testing", "-ui-testing-morning"]
        app.launchEnvironment["TZ"] = Self.timeZoneWhereItIsNineAM()
        app.launch()
        finishOnboardingIfShown()

        let question = app.buttons["today.morning.sleepQuestion"]
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        question.tap()
        let bed = app.buttons["sleepQuestion.goingToBed"]
        XCTAssertTrue(bed.waitForExistence(timeout: 5), "Still up after a night up: the question offers it")
        bed.tap()
        func containing(_ text: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        }
        XCTAssertTrue(containing("Bedtime logged for last night").waitForExistence(timeout: 5), "Undo notice")
        XCTAssertTrue(containing("In bed at ").waitForExistence(timeout: 5), "Tonight shows when you went to bed")
        XCTAssertFalse(app.buttons["today.goingToBed"].exists, "Tonight's wind down doesn't offer it again")

        // Final fix: with the Morning section dismissed, the wind-down row still offers it.
        app.buttons["Undo"].tap()
        let done = app.buttons["Done with the morning briefing for today"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5), "Morning dismissed")
        let rowBed = app.buttons["today.goingToBed"]
        for _ in 0..<4 where !rowBed.isHittable { app.swipeUp() }
        XCTAssertTrue(rowBed.waitForExistence(timeout: 5), "Going to bed stays reachable until noon")
        rowBed.tap()
        XCTAssertTrue(containing("Bedtime logged for last night").waitForExistence(timeout: 5), "Filed as last night, no confirmation")
        XCTAssertTrue(containing("In bed at ").waitForExistence(timeout: 5))
    }

    func testWakeCheckDelayAppearsOnlyWhileAskIfImUpIsOn() {
        // setUp left the wake alarm off, which disables the wake check; turn it on first.
        app.tabBars.buttons["Settings"].tap()
        let reminders = app.staticTexts["Quiet hours and reminder types"]
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        for _ in 0..<6 where !reminders.isHittable { app.swipeUp() }
        reminders.tap()
        let alarm = app.switches["settings.wakeAlarm"]
        for _ in 0..<3 where !alarm.exists { app.swipeUp() }
        XCTAssertTrue(alarm.waitForExistence(timeout: 5))
        alarm.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertEqual(alarm.value as? String, "1")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        for _ in 0..<6 where !app.staticTexts["Sleep schedule"].isHittable { app.swipeDown() }
        let link = app.staticTexts["Sleep schedule"]
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        for _ in 0..<6 where !link.isHittable { app.swipeUp() }
        link.tap()
        let toggle = app.switches["sleep.wakeCheck.toggle"]
        for _ in 0..<4 where !toggle.exists { app.swipeUp() }
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        let delay = app.steppers["sleep.wakeCheck.delay"]
        XCTAssertTrue(delay.exists, "On by default")
        // The switch sits at the right edge; a centre tap lands on its label.
        let thumb = toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5))
        thumb.tap()
        XCTAssertTrue(delay.waitForNonExistence(timeout: 5))
        thumb.tap()
        XCTAssertTrue(delay.waitForExistence(timeout: 5))
    }

    func testNotNowOnTheAlarmOfferLeavesTheAlarmOff() {
        // setUp answered the offer with Not now.
        XCTAssertFalse(app.descendants(matching: .any)["today.alarmOffer"].exists, "Answered once, never asked again")
        app.tabBars.buttons["Settings"].tap()
        let link = app.staticTexts["Quiet hours and reminder types"]
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        for _ in 0..<6 where !link.isHittable { app.swipeUp() }
        link.tap()
        let toggle = app.switches["settings.wakeAlarm"]
        for _ in 0..<3 where !toggle.exists { app.swipeUp() }
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "0")
    }

    /// PLAN-018 close: iOS's accessibility audit on Today with a block in progress, at the
    /// largest accessibility text size, in light and dark mode (labels, contrast, clipping, targets).
    func testTodayPassesTheAccessibilityAuditAtLargestTextInBothAppearances() throws {
        defer { XCUIDevice.shared.appearance = .light }
        for appearance in [XCUIDevice.Appearance.light, .dark] {
            XCUIDevice.shared.appearance = appearance
            app.terminate()
            app.launchArguments = ["-ui-testing", "-ui-testing-current-block",
                                   "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
            app.launch()
            finishOnboardingIfShown()
            app.tabBars.buttons["Today"].tap()
            XCTAssertTrue(app.buttons["today.now.more"].waitForExistence(timeout: 10), "The fixture block should be in Now")
            // Skip only elements partly off screen or under the tab bar: the audit samples
            // whatever covers them, so their contrast result is about the wrong pixels.
            try app.performAccessibilityAudit { issue in
                guard let element = issue.element else { return false }
                return !self.app.windows.firstMatch.frame.contains(element.frame)
                    || self.app.tabBars.firstMatch.frame.intersects(element.frame)
            }
        }
    }

    /// Edit on "Turn off workout reminders?" opens Notification settings, and Today still
    /// responds after coming back (it used to freeze).
    func testEditingAReminderSuggestionOpensNotificationSettings() {
        app.terminate()
        app.launchArguments = ["-ui-testing", "-ui-testing-ignored-workout"]
        app.launch()
        finishOnboardingIfShown()

        app.tabBars.buttons["Today"].tap()
        let offer = app.otherElements["today.goalOffer"]
        if offer.waitForExistence(timeout: 3) { offer.buttons["Not now"].tap() }
        let notice = app.staticTexts["Turn off workout reminders?"]
        XCTAssertTrue(notice.waitForExistence(timeout: 10), "Today should suggest turning workout reminders off")
        app.buttons["Review"].tap()
        let edit = app.buttons["evidence.edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.tap()
        let walks = app.descendants(matching: .any)["notifications.walk.toggle"]
        XCTAssertTrue(app.navigationBars["Notifications"].waitForExistence(timeout: 5)
                      || walks.waitForExistence(timeout: 1), "Edit opens Notification settings")
        app.navigationBars["Notifications"].buttons["Done"].tap()
        app.tabBars.buttons["Progress"].tap()
        XCTAssertTrue(app.tabBars.buttons["Progress"].isSelected, "The app still responds")
    }

    /// PLAN-008: a goal whose sessions keep running over gets one suggestion; Edit changes the
    /// proposed length, and Undo puts the goal back.
    func testEditAndUndoASuggestionForLongerSessions() {
        app.terminate()
        app.launchArguments = ["-ui-testing", "-ui-testing-overrun"]
        app.launch()
        finishOnboardingIfShown()

        let before = studyTarget()
        XCTAssertTrue(before.contains("a week"), "Reads the goal's target line")

        app.tabBars.buttons["Today"].tap()
        // A goal offer outranks a suggestion; early in the day the seeded Fitness goal makes one.
        let offer = app.otherElements["today.goalOffer"]
        if offer.waitForExistence(timeout: 3) { offer.buttons["Not now"].tap() }
        let notice = app.staticTexts["Plan longer Study sessions?"]
        XCTAssertTrue(notice.waitForExistence(timeout: 10), "Today should suggest longer Study sessions")
        app.buttons["Review"].tap()
        let edit = app.buttons["evidence.edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.tap()
        let shorter = app.buttons["evidence.edit.sessionMinutes-Decrement"]
        XCTAssertTrue(shorter.waitForExistence(timeout: 5))
        XCTAssertTrue(shorter.label.contains("90 min"), "Proposes 90 min")
        shorter.tap()
        XCTAssertTrue(shorter.label.contains("75 min"))
        app.buttons["evidence.edit.save"].tap()
        let banner = app.descendants(matching: .any)["undo.banner"]
        XCTAssertTrue(banner.waitForExistence(timeout: 5))

        let edited = studyTarget()
        XCTAssertNotEqual(edited, before, "The goal's session length changed")
        XCTAssertFalse(edited.contains("1 h 30"), "Your edited length, not the proposed one")

        app.tabBars.buttons["Today"].tap()
        XCTAssertTrue(banner.waitForExistence(timeout: 5))
        banner.buttons["Undo"].tap()
        XCTAssertEqual(studyTarget(), before, "Undo put it back")
    }

    /// The Study goal's "5 × 1 h a week · Mornings" line, read from its detail screen.
    private func studyTarget() -> String {
        let goalsTab = app.tabBars.buttons["Goals"]
        XCTAssertTrue(goalsTab.waitForExistence(timeout: 10))
        goalsTab.tap()
        let row = app.buttons["goals.row.Study"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        let target = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", " a week")).firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: 5))
        let text = target.label
        app.navigationBars.buttons.element(boundBy: 0).tap()
        return text
    }

    // MARK: - Home training (PLAN-016, PLAN-019 task 6)

    /// Since PLAN-019 task 6 home has no program: Today offers Log workout, not the day's list.
    func testSwitchToHomeShowsTheHomeWorkoutOnToday() {
        switchToHomeOnAWorkoutDay()
        app.tabBars.buttons["Today"].tap()
        let row = app.buttons["today.logWorkout"]
        for _ in 0..<5 where !(row.exists && row.isHittable) {
            app.swipeUp()
        }
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Today should offer Log workout")
        XCTAssertTrue(row.label.hasPrefix("Log workout"), row.label)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Home workout · ")).firstMatch.exists)
    }

    func testLoggingATypedHomeWorkoutTicksWorkoutAndShowsInHistory() {
        switchToHomeOnAWorkoutDay()
        app.tabBars.buttons["Today"].tap()
        let row = app.buttons["today.logWorkout"]
        for _ in 0..<5 where !(row.exists && row.isHittable) {
            app.swipeUp()
        }
        row.tap()

        let field = app.textViews["workoutLog.text"].exists ? app.textViews["workoutLog.text"] : app.textFields["workoutLog.text"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("3 sets of 12 squats")
        XCTAssertTrue(app.staticTexts["Squats · 3 sets × 12 reps"].waitForExistence(timeout: 5), "The parsed line shows as you type")
        let save = app.buttons["workoutLog.save"]
        XCTAssertTrue(save.isEnabled)
        save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5), "Save closes the sheet")
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 5), "Save offers Undo")

        // The checklist row may sit in a folded section, depending on the time of day; the glance
        // breakdown lists every item. A fresh store has no other completions.
        let glance = app.descendants(matching: .any)["today.glance"]
        for _ in 0..<5 where !(glance.exists && glance.isHittable) { app.swipeDown() }
        glance.tap()
        XCTAssertTrue(app.staticTexts["Workout"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == %@", "1-day streak")).count, 1, "Logging ticks Workout, and only it")
        app.buttons["Done"].tap()

        app.tabBars.buttons["Progress"].tap()
        let entry = app.descendants(matching: .any)
            .matching(NSPredicate(format: "value CONTAINS %@", "Squats · 12 reps")).firstMatch
        for _ in 0..<8 where !(entry.exists && entry.isHittable) { app.swipeUp() }
        XCTAssertTrue(entry.waitForExistence(timeout: 5), "History should show Squats · 12 reps")
    }

    private func switchToHomeOnAWorkoutDay() {
        app.terminate()
        app.launchArguments = ["-ui-testing", "-ui-testing-workout-day"]
        app.launch()
        finishOnboardingIfShown()

        app.tabBars.buttons["Settings"].tap()
        let home = app.buttons["Home"]
        for _ in 0..<5 where !(home.exists && home.isHittable) {
            app.swipeUp()
        }
        XCTAssertTrue(home.waitForExistence(timeout: 5), "Settings should offer Where I train")
        home.tap()
    }

    // MARK: - Checklist you control (PLAN-019)

    func testTurningOffAMSkincareRemovesItFromToday() {
        // The glance breakdown lists all of today's items, whatever the time of day.
        let glance = app.descendants(matching: .any)["today.glance"]
        XCTAssertTrue(glance.waitForExistence(timeout: 10))
        glance.tap()
        XCTAssertTrue(app.staticTexts["AM skincare"].waitForExistence(timeout: 5), "On by default")
        app.buttons["Done"].tap()

        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        let link = app.buttons["settings.checklist"]
        for _ in 0..<6 where !(link.exists && link.isHittable) { app.swipeUp() }
        link.tap()
        let toggle = app.switches["checklist.toggle.AM skincare"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        // The switch sits at the right edge; a centre tap could land beside it.
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5)).tap()
        XCTAssertEqual(toggle.value as? String, "0")

        app.tabBars.buttons["Today"].tap()
        XCTAssertTrue(glance.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["AM skincare"].exists, "Gone from the checklist rows")
        glance.tap()
        XCTAssertTrue(app.staticTexts["Hit protein target"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["AM skincare"].exists, "Gone from today's checklist")
    }

    // MARK: - Walks (PLAN-016)

    func testTodayShowsTheWalkRowAndDoneMarksItDone() {
        let row = app.descendants(matching: .any)["today.walk"]
        for _ in 0..<6 where !(row.exists && row.isHittable) {
            app.swipeUp()
        }
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Today should show the walk row")
        XCTAssertEqual(row.label, "Walk, aim for 8,000 steps")

        let done = app.buttons["today.walk.done"]
        for _ in 0..<2 where !done.isHittable {
            app.swipeUp()
        }
        done.tap()
        let walked = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Walk, done for today")).firstMatch
        XCTAssertTrue(walked.waitForExistence(timeout: 5), "Done should mark the walk done")
        XCTAssertFalse(app.buttons["today.walk.done"].exists)
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 5), "Done should offer Undo")
    }

    /// PLAN-016 task 5: the toggle asks first; Not now leaves it off. The iOS prompt isn't driven.
    func testCountMyStepsAsksFirstAndNotNowLeavesItOff() {
        app.tabBars.buttons["Settings"].tap()
        let link = app.staticTexts["Quiet hours and reminder types"]
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        for _ in 0..<6 where !link.isHittable { app.swipeUp() }
        link.tap()
        let toggle = app.switches["notifications.walk.steps"]
        for _ in 0..<8 where !(toggle.exists && toggle.isHittable) { app.swipeUp() }
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "Settings should offer Count my steps")
        XCTAssertEqual(toggle.value as? String, "0")

        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts["Count your steps?"].waitForExistence(timeout: 5), "The explainer comes first")
        app.buttons["steps.notNow"].tap()
        XCTAssertTrue(app.staticTexts["Count your steps?"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "0")
    }

    // MARK: - Suggested day (PLAN-019 task 7)

    func testSetUpMyUsualDayThenAcceptAndUndoTheSuggestedDay() {
        let zone = Self.timeZoneWhereItIsNineAM()
        app.terminate()
        app.launchArguments = ["-ui-testing"]
        app.launchEnvironment["TZ"] = zone
        app.launch()
        finishOnboardingIfShown()

        let setUp = app.buttons["Set up my usual day"]
        XCTAssertTrue(setUp.waitForExistence(timeout: 10), "Without a usual day, Today offers to set one up")
        setUp.tap()
        // The defaults (work Monday to Friday); make today a work day whatever the weekday.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        let today = app.buttons["usualDay.\(calendar.component(.weekday, from: Date()))"]
        XCTAssertTrue(today.waitForExistence(timeout: 5), "My usual day lists the week")
        today.tap()
        let workDay = app.switches["usualDay.workDay"]
        XCTAssertTrue(workDay.waitForExistence(timeout: 5))
        if workDay.value as? String == "0" {
            workDay.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        }
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["usualDay.done"].tap()

        let accept = app.buttons["today.dayPlan.accept"]
        XCTAssertTrue(accept.waitForExistence(timeout: 5), "Today shows Your day, suggested")
        XCTAssertTrue(app.staticTexts["Your day, suggested"].exists)
        let work = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", ", Work, until ")).firstMatch
        XCTAssertTrue(work.exists, "A row reads its time, title and end")
        accept.tap()

        XCTAssertTrue(accept.waitForNonExistence(timeout: 5), "Accepting hides the card")
        XCTAssertFalse(app.staticTexts["Your day, suggested"].exists)
        XCTAssertTrue(app.staticTexts["Work"].waitForExistence(timeout: 5), "Today lists Work")
        XCTAssertTrue(app.staticTexts["Lunch"].exists, "Today lists Lunch")

        app.buttons["Undo"].tap()
        XCTAssertTrue(accept.waitForExistence(timeout: 5), "Undo brings the suggestion back")
    }

    // MARK: - Helpers

    private func launchWithCurrentBlock() {
        app.terminate()
        app.launchArguments = ["-ui-testing", "-ui-testing-current-block"]
        app.launch()
        finishOnboardingIfShown()
    }

    /// A fixed-offset zone (for the app's `TZ`) where the local hour is now 9.
    private static func timeZoneWhereItIsNineAM() -> String {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        var offset = 9 - utc.component(.hour, from: Date())
        if offset < -12 { offset += 24 }
        // Etc/GMT signs are inverted: Etc/GMT-9 is UTC+9.
        return offset == 0 ? "Etc/GMT" : "Etc/GMT\(offset > 0 ? "-" : "+")\(abs(offset))"
    }

    /// The fixture's Next block starts two hours from now; it needs to still be today.
    private func skipNearMidnight() throws {
        guard Calendar.current.isDateInToday(Date().addingTimeInterval(125 * 60)) else {
            throw XCTSkip("Too close to midnight for a Next block today.")
        }
    }

    /// Setup's last step is the alarm offer (PLAN-007); tests answer Not now, so nothing prompts.
    private func finishOnboardingIfShown() {
        let proceed = app.buttons["onboarding.continue"]
        if proceed.waitForExistence(timeout: 5) {
            proceed.tap()
            let notNow = app.buttons["onboarding.alarm.notNow"]
            XCTAssertTrue(notNow.waitForExistence(timeout: 5), "Setup should end with the alarm offer")
            notNow.tap()
        }
    }

    /// The first checklist row that isn't done, opening the "Later today" fold if the
    /// current time-of-day window has none.
    private func firstUnfinishedChecklistRow() throws -> XCUIElement {
        let notDone = NSPredicate(format: "value == %@", "Not done")
        var row = app.buttons.matching(notDone).firstMatch
        if !row.waitForExistence(timeout: 5) {
            let fold = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", "Later today")).firstMatch
            if fold.exists { fold.tap() }
            row = app.buttons.matching(notDone).firstMatch
        }
        guard row.waitForExistence(timeout: 5) else {
            throw XCTSkip("No unfinished checklist item is visible at this time of day.")
        }
        return row
    }
}
