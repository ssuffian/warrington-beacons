//
//  WarringtonTalkingTrailsUITests.swift
//  WarringtonTalkingTrailsUITests
//
//  Created by Kevin Grainer on 4/1/20.
//  Copyright © 2020 Chariot Solutions. All rights reserved.
//

import XCTest

class WarringtonTalkingTrailsUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // Walks the main flows: welcome -> park map -> trail tours -> trail detail
    // -> start tour. Also proves the remote JSON downloaded and decoded, since
    // the trail list is only populated after a successful load.
    func testWalkthrough() throws {
        let app = XCUIApplication()
        app.launch()

        // Auto-dismiss permission alerts (location, notifications, bluetooth)
        addUIInterruptionMonitor(withDescription: "System permission dialogs") { alert in
            for label in ["Allow While Using App", "Allow Once", "Allow", "OK"] {
                if alert.buttons[label].exists {
                    alert.buttons[label].tap()
                    return true
                }
            }
            return false
        }

        // Splash (2s) then welcome screen (first launch only — welcome_seen persists)
        let continueButton = app.buttons["Continue"]
        if continueButton.waitForExistence(timeout: 15) {
            attach(app, name: "1-welcome")
            continueButton.tap()
        }

        // Park map tab appears; nudge to flush any permission alerts
        app.swipeUp(velocity: .slow)
        // Map pins are accessibility elements titled by landmark; waiting for one
        // proves the JSON loaded AND the park map rendered its annotations
        let pin = app.otherElements.matching(
            NSPredicate(format: "label CONTAINS 'Trailhead'")).firstMatch
        XCTAssertTrue(pin.waitForExistence(timeout: 25), "Park map should show landmark pins once data loads")
        attach(app, name: "2-park-map")

        // Trail Tours tab: the row only exists if the JSON loaded + decoded
        app.tabBars.buttons["Trail Tours"].tap()
        let trailRow = app.buttons.matching(
            NSPredicate(format: "label CONTAINS 'points of interest'")).firstMatch
        XCTAssertTrue(trailRow.waitForExistence(timeout: 20), "Trail list should show at least one decoded trail")
        attach(app, name: "3-trail-list")

        trailRow.tap()
        let startTour = app.buttons["Start Tour"]
        XCTAssertTrue(startTour.waitForExistence(timeout: 10), "Trail details should show Start Tour")
        scrollToHittable(startTour, in: app)
        attach(app, name: "4-trail-detail")

        startTour.tap()
        let reverse = app.buttons["Reverse"]
        XCTAssertTrue(reverse.waitForExistence(timeout: 10), "Trail tour should start and show the Reverse button")
        attach(app, name: "5-trail-tour")
    }

    // A whole hunt: dot code, photo with the "are you sure" nudge, then the badge
    // and its photos. -hunt-test-data is an Active two-item hunt in a temporary folder.
    func testScavengerHunt() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-hunt-test-data", "-welcome_seen", "YES"]
        app.launch()

        let huntTab = app.tabBars.buttons["Hunt"]
        XCTAssertTrue(huntTab.waitForExistence(timeout: 15), "An active hunt should show its tab")
        // First launch: location, then Bluetooth, permission.
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for label in ["Allow While Using App", "Allow"] where system.buttons[label].waitForExistence(timeout: 3) {
            system.buttons[label].tap()
        }
        huntTab.tap()
        XCTAssertTrue(app.staticTexts["Test Park"].waitForExistence(timeout: 10))
        attach(app, name: "hunt-0-tab")
        app.staticTexts["Test Park"].tap()
        XCTAssertTrue(app.staticTexts["0 of 2 found"].waitForExistence(timeout: 5))
        attach(app, name: "hunt-1-checklist")

        app.buttons["Dot not scanning? Type its code."].tap()
        let code = app.alerts["Enter code"]
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        code.textFields.firstMatch.typeText("ab2 cd")
        code.buttons["Enter"].tap()
        XCTAssertTrue(app.staticTexts["1 of 2 found"].waitForExistence(timeout: 5))
        attach(app, name: "hunt-2-found")

        app.buttons["Choose photo"].tap()
        let photo = app.scrollViews.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo'")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 15), "The photo picker should show the simulator's sample photos")
        // The picker lists its photos behind a loading screen, and runs outside the app, where
        // XCTest can't tell when they become tappable. So tap the place until it is accepted.
        let nudge = app.alerts["Use this photo?"]
        for _ in 0..<6 where photo.exists && !nudge.exists {
            photo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            _ = nudge.waitForExistence(timeout: 5)
        }
        XCTAssertTrue(nudge.waitForExistence(timeout: 15), "No sample photo shows a spider web")
        attach(app, name: "hunt-3-nudge")
        nudge.buttons["Use photo"].tap()

        XCTAssertTrue(app.staticTexts["2 of 2 found"].waitForExistence(timeout: 5))
        let badge = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Test Spotter'")).firstMatch
        XCTAssertTrue(badge.waitForExistence(timeout: 5))
        attach(app, name: "hunt-4-badge")
        badge.tap()
        XCTAssertTrue(app.images["Photo for Test web"].waitForExistence(timeout: 5), "A badge should show its photos")
        attach(app, name: "hunt-5-badge-photos")
    }

    // XCUIApplication.open restarts the app, so a dot tapped while it is running goes
    // through the system with the debug link, as ios/simulate_hunt.sh does.
    // Messages last four seconds, so watch for the text and the system's prompt together.
    private func tapDot(_ code: String, in app: XCUIApplication, expect text: String) {
        XCUIDevice.shared.system.open(URL(string: "warringtontalkingtrails://hunt?c=\(code)")!)
        let open = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Open"]
        let deadline = Date(timeIntervalSinceNow: 15)
        while Date() < deadline {
            if app.staticTexts[text].exists { return }
            if open.exists { open.tap() }
        }
        XCTFail("Never showed: \(text)")
    }

    // A code for another park is counted only if the visitor says so.
    func testCodeForAnotherHunt() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-hunt-test-data", "-welcome_seen", "YES"]
        app.launch()
        let huntTab = app.tabBars.buttons["Hunt"]
        XCTAssertTrue(huntTab.waitForExistence(timeout: 15))
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for label in ["Allow While Using App", "Allow"] where system.buttons[label].waitForExistence(timeout: 3) {
            system.buttons[label].tap()
        }
        huntTab.tap()
        XCTAssertTrue(app.staticTexts["Test Park"].waitForExistence(timeout: 10))
        app.staticTexts["Test Park"].tap()

        let entry = app.alerts["Enter code"], other = app.alerts["That code is for another hunt"]
        func type(_ code: String) {
            XCTAssertTrue(entry.waitForExistence(timeout: 5))
            entry.textFields.firstMatch.typeText(code)
            entry.buttons["Enter"].tap()
        }
        app.buttons["Dot not scanning? Type its code."].tap()
        type("cd3ef")
        XCTAssertTrue(other.waitForExistence(timeout: 5))
        attach(app, name: "hunt-other-code")
        other.buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars["Test Park"].waitForExistence(timeout: 5))

        app.buttons["Dot not scanning? Type its code."].tap()
        type("cd3ef")
        XCTAssertTrue(other.waitForExistence(timeout: 5))
        other.buttons["Type it again"].tap()
        type("cd4ef")
        XCTAssertTrue(other.waitForExistence(timeout: 5))
        other.buttons["Count it"].tap()
        XCTAssertTrue(app.navigationBars["Other Park"].waitForExistence(timeout: 5), "Counting it should open its hunt")
        XCTAssertTrue(app.staticTexts["1 of 2 found"].waitForExistence(timeout: 5), "Only the code that was counted")
    }

    // A dot's link opens its hunt with the app closed, then again with the app open on
    // another tab.
    func testDotLinks() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-hunt-test-data", "-welcome_seen", "YES"]
        app.open(URL(string: "https://trails.warringtoneac.org/hunt/t/?c=AB2CD")!)

        XCTAssertTrue(app.staticTexts["1 of 2 found"].waitForExistence(timeout: 20), "A dot should count and open its hunt after the splash screen")

        app.buttons["Close"].tap()
        app.tabBars.buttons["Settings"].tap()
        tapDot("ab2cd", in: app, expect: "Already found")
        XCTAssertTrue(app.staticTexts["1 of 2 found"].exists)

        tapDot("ZZZZZ", in: app, expect: "This dot isn't part of a current hunt.")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5), "Close should return to the open tab")
    }

    // A dot tapped during a tour opens over it, so Close returns to the tour.
    func testDotDuringATour() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-hunt-test-data", "-welcome_seen", "YES"]
        app.launch()
        let tours = app.tabBars.buttons["Trail Tours"]
        // The tabs exist behind the splash screen before they can be tapped.
        expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: tours)
        waitForExpectations(timeout: 20)
        tours.tap()
        let trail = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Green Trail,'")).firstMatch
        XCTAssertTrue(trail.waitForExistence(timeout: 15))
        trail.tap()
        XCTAssertTrue(app.buttons["Start Tour"].waitForExistence(timeout: 5))
        app.buttons["Start Tour"].tap()
        XCTAssertTrue(app.navigationBars["Green Trail Tour"].waitForExistence(timeout: 5))

        tapDot("AB2CD", in: app, expect: "1 of 2 found")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.navigationBars["Green Trail Tour"].waitForExistence(timeout: 5), "Close should return to the tour")
    }

    // Exercises the remaining top-level navigation and the long landmark detail
    // sheet, including scrolling to text below the initially visible area.
    func testAllTabsAndScrollableLandmarkDetails() throws {
        let app = XCUIApplication()
        app.launch()

        addUIInterruptionMonitor(withDescription: "System permission dialogs") { alert in
            for label in ["Allow While Using App", "Allow Once", "Allow", "OK"] {
                if alert.buttons[label].exists { alert.buttons[label].tap(); return true }
            }
            return false
        }

        let continueButton = app.buttons["Continue"]
        if continueButton.waitForExistence(timeout: 5) { continueButton.tap() }

        waitForMapData(in: app)

        // The results list is lazy and only renders rows on screen, so filter to
        // the place rather than depend on where the published data lists it.
        let searchField = app.textFields["Search"]
        tap(app.buttons["Search"], until: searchField)
        searchField.tap()
        searchField.typeText("Park Entrance")

        let parkEntrance = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Park Entrance,'")).firstMatch
        XCTAssertTrue(parkEntrance.waitForExistence(timeout: 10))
        parkEntrance.tap()

        let detailsLink = app.buttons.matching(NSPredicate(
            format: "label == 'Park Entrance' AND NOT identifier BEGINSWITH 'landmark-map-pin-'"
        )).firstMatch
        XCTAssertTrue(detailsLink.waitForExistence(timeout: 10))
        detailsLink.tap()

        let closeDetails = app.buttons["Close landmark details"]
        XCTAssertTrue(closeDetails.waitForExistence(timeout: 10))
        app.swipeUp()
        XCTAssertTrue(closeDetails.exists, "Landmark details should remain available after scrolling")
        closeDetails.tap()

        let simplifiedText = app.switches["Simplified Text"]
        tap(app.tabBars.buttons["Settings"], until: simplifiedText)
        simplifiedText.tap()
        tap(app.buttons["About Warrington Talking Trails"], until: app.staticTexts["Warrington Talking Trails"])

        if app.tabBars.buttons["Beacons"].exists {
            app.tabBars.buttons["Beacons"].tap()
            XCTAssertTrue(app.navigationBars["Beacons"].waitForExistence(timeout: 5))
        }
    }

    // The cross-tab launch is the fragile flow: selecting a trailhead on the park
    // map shows a summary link that must jump to the Trail Tours tab and push the
    // trail detail (driven by forceStartTour → navigationDestination after the
    // NavigationStack migration). We reach the trailhead via Search rather than a
    // corner map pin (which XCUITest can't reliably tap), exercising the identical
    // selection → summary → forceStartTour code path.
    func testTrailheadCrossTabLaunch() throws {
        let app = XCUIApplication()
        app.launch()

        addUIInterruptionMonitor(withDescription: "System permission dialogs") { alert in
            for label in ["Allow While Using App", "Allow Once", "Allow", "OK"] {
                if alert.buttons[label].exists { alert.buttons[label].tap(); return true }
            }
            return false
        }

        let continueButton = app.buttons["Continue"]
        if continueButton.waitForExistence(timeout: 15) { continueButton.tap() }

        // Open Search from the park map and select the trailhead (a Trail landmark),
        // which sets it as the map's selected landmark just like tapping its pin.
        let search = app.buttons["Search"]
        XCTAssertTrue(search.waitForExistence(timeout: 25), "Search button should appear on the park map")
        search.tap()

        let trailRow = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Green Trail,'")).firstMatch
        XCTAssertTrue(trailRow.waitForExistence(timeout: 10), "Trailhead should be listed in Search (data loaded)")
        trailRow.tap()

        // Back on the map, the summary shows the trailhead name ("Green
        // Trailhead") as a tappable link; tapping it is the cross-tab launch into the
        // Trail Tours tab's detail screen.
        let trailheadLink = app.buttons.matching(NSPredicate(
            format: "label == 'Green Trailhead' AND NOT identifier BEGINSWITH 'landmark-map-pin-'"
        )).firstMatch
        XCTAssertTrue(trailheadLink.waitForExistence(timeout: 10), "Trailhead summary link should appear")
        trailheadLink.tap()

        // We should now be on the trail detail screen in the Trail Tours tab
        let startTour = app.buttons["Start Tour"]
        XCTAssertTrue(startTour.waitForExistence(timeout: 10),
                      "Cross-tab launch should push the trail detail (Start Tour) via forceStartTour")
        attach(app, name: "crosstab-detail")
    }

    /// Audits the screens needed to find a trail, choose its direction, and start
    /// navigation. These categories catch missing VoiceOver elements, labels,
    /// traits, and actions without mixing in visual-only contrast checks.
    func testVoiceOverCommonTasks() throws {
        let app = XCUIApplication()
        app.launch()

        addUIInterruptionMonitor(withDescription: "System permission dialogs") { alert in
            for label in ["Allow While Using App", "Allow Once", "Allow", "OK"] {
                if alert.buttons[label].exists { alert.buttons[label].tap(); return true }
            }
            return false
        }

        let continueButton = app.buttons["Continue"]
        if continueButton.waitForExistence(timeout: 15) { continueButton.tap() }

        waitForMapData(in: app)
        try auditVoiceOver(in: app)

        tap(app.tabBars.buttons["Settings"], until: app.switches["Simplified Text"])
        try auditVoiceOver(in: app)
        tap(app.buttons["About Warrington Talking Trails"], until: app.staticTexts["Warrington Talking Trails"])
        try auditVoiceOver(in: app)

        if app.tabBars.buttons["Beacons"].exists {
            app.tabBars.buttons["Beacons"].tap()
            XCTAssertTrue(app.navigationBars["Beacons"].waitForExistence(timeout: 5))
            try auditVoiceOver(in: app)
        }

        app.tabBars.buttons["Trail Tours"].tap()
        let trailRow = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Yellow Trail,'")).firstMatch
        XCTAssertTrue(trailRow.waitForExistence(timeout: 20))
        try auditVoiceOver(in: app)
        trailRow.tap()

        let startTour = app.buttons["Start Tour"]
        XCTAssertTrue(startTour.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Forward direction"].exists)
        XCTAssertTrue(app.buttons["Reverse direction"].exists)
        try auditVoiceOver(in: app)

        startTour.tap()
        XCTAssertTrue(app.buttons["Reverse"].waitForExistence(timeout: 10))
        try auditVoiceOver(in: app)
    }

    private func auditVoiceOver(in app: XCUIApplication) throws {
        app.activate()
        XCTAssertEqual(app.state, .runningForeground)

        do {
            try app.performAccessibilityAudit(for: [
                .elementDetection,
                .sufficientElementDescription,
                .trait
            ]) { issue in
                // MapKit renders geographic labels into map tiles. The audit's OCR
                // reports those pixels as text with no corresponding UI element;
                // there is no app-owned element to label. Keep every actionable
                // accessibility issue failing the test.
                if issue.auditType == .elementDetection && issue.element == nil {
                    return true
                }
                return false
            }
        } catch {
            let auditError = error as NSError
            guard auditError.domain == "com.apple.accessibilityAudit",
                  auditError.code == -902 else {
                throw error
            }

            // Xcode can intermittently lose the audit service's target process
            // while the app remains foregrounded and its accessibility tree stays
            // available. In that case, directly verify that every interactive
            // VoiceOver element exposed by the current screen has a spoken label.
            assertInteractiveElementsHaveLabels(in: app)
        }
    }

    private func assertInteractiveElementsHaveLabels(in app: XCUIApplication) {
        let interactiveTypes: [XCUIElement.ElementType] = [
            .button, .link, .switch, .textField, .secureTextField, .searchField
        ]

        for type in interactiveTypes {
            for element in app.descendants(matching: type).allElementsBoundByIndex where element.exists {
                XCTAssertFalse(
                    element.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                    "Every interactive VoiceOver element must have a spoken label (type: \(type.rawValue))"
                )
            }
        }
    }

    /// Waits until the park map shows pins, i.e. the trail data has loaded and the
    /// map has rendered. Taps sent before then are sometimes dropped.
    private func waitForMapData(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.buttons["Search"].waitForExistence(timeout: 25), file: file, line: line)
        let pin = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'landmark-map-pin-'")).firstMatch
        XCTAssertTrue(pin.waitForExistence(timeout: 25), "Park map should show pins once data loads", file: file, line: line)
    }

    /// Taps `element` until `target` appears. A single tap can be absorbed while
    /// the map is still settling or a system alert is being dismissed.
    private func tap(_ element: XCUIElement, until target: XCUIElement, attempts: Int = 3,
                     file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<attempts {
            if element.waitForExistence(timeout: 5) { element.tap() }
            if target.waitForExistence(timeout: 5) { return }
        }
        XCTFail("\(target) did not appear after tapping \(element) \(attempts) times", file: file, line: line)
    }

    private func attach(_ app: XCUIApplication, name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func scrollToHittable(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<4 where !element.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(element.isHittable)
    }
}
