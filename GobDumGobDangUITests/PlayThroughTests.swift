import XCTest

/// Drives the real interface the way a player would. Deals are random, so these tests play by
/// reading the screen rather than following a script.
@MainActor
final class PlayThroughTests: XCTestCase {
    private let app = XCUIApplication()

    /// Shown only once the table is waiting for the player to pick a card. While their own play is
    /// still animating the status reads a bare "Your turn", which must not be mistaken for this.
    private let choosePrompt = "Your turn · choose a card"

    /// Overrides the saved card size for one launch, so a test does not inherit the last choice.
    private let standardCardSize = ["-settings.cardSize", "standard"]

    func testPlaysAHeadToHeadRoundToTheFinish() throws {
        continueAfterFailure = false
        app.launchArguments += standardCardSize
        app.launch()
        capture("menu")

        chooseSetup(opponents: "1 opponent", difficulty: "Tadpole", rounds: "1 round")
        setFasterAnimations(true)
        app.buttons["Deal the cards"].tap()

        XCTAssertTrue(waitForStatus(choosePrompt, timeout: 30), "The deal should end with the player to move")
        capture("dealt")

        var turns = 0
        let deadline = Date().addingTimeInterval(240)
        while !app.buttons["Play again"].exists {
            XCTAssertLessThan(Date(), deadline, "The round did not finish in time")
            let status = statusText

            if status == choosePrompt {
                rightmostHandCard().tap()
                turns += 1
                if turns == 1 || turns == 5 { capture("turn-\(turns)-selected") }

                // One tap finishes the move when there is nothing to choose; otherwise pick a target.
                if actionButton.waitForExistence(timeout: 1.5) {
                    actionButton.tap()
                } else {
                    targetCards.firstMatch.tap()
                }
                if turns == 2 || turns == 8 { capture("turn-\(turns)-played") }
            } else if status.contains("can take either") {
                capture("flip-choice")
                targetCards.firstMatch.tap()
            } else {
                usleep(150_000)
            }
        }

        XCTAssertEqual(turns, 12, "A two-player round is twelve plays each")
        capture("result")

        // Every card is captured. Rule mods can only raise the classic 218, never lower it.
        let totals = ["You", "Dum"].map(summaryPoints)
        XCTAssertGreaterThanOrEqual(totals.reduce(0, +), 218)

        app.buttons["Back to menu"].tap()
        XCTAssertTrue(app.buttons["Deal the cards"].waitForExistence(timeout: 5))
    }

    func testFourPlayerTableSheetsAndLeaving() throws {
        continueAfterFailure = false
        app.launchArguments += standardCardSize
        app.launch()

        chooseSetup(opponents: "3 opponents", difficulty: "Frog King", rounds: "3 rounds")
        setFasterAnimations(false)
        capture("menu-four-players")
        app.buttons["Deal the cards"].tap()

        XCTAssertTrue(waitForStatus(choosePrompt, timeout: 30))
        XCTAssertEqual(handCards.count, 6, "Four players hold six cards each")
        XCTAssertEqual(tableCards.count, 4, "Four cards start face up")
        capture("four-players-dealt")

        rightmostHandCard().tap()
        capture("four-players-selected")
        if actionButton.waitForExistence(timeout: 1.5) {
            actionButton.tap()
        } else {
            targetCards.firstMatch.tap()
        }
        // The three opponents each play and flip before the turn comes back round.
        XCTAssertTrue(waitForStatus(choosePrompt, timeout: 60))
        XCTAssertEqual(handCards.count, 5)
        capture("four-players-second-turn")

        app.buttons["How to play"].tap()
        XCTAssertTrue(app.staticTexts["Scoring"].waitForExistence(timeout: 5))
        capture("rules")
        app.swipeUp()
        capture("rules-scoring")
        app.buttons["Done"].tap()

        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'You'")).firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Captured cards"].waitForExistence(timeout: 5))
        capture("captured")
        app.buttons["Done"].tap()

        app.buttons["Leave match"].tap()
        app.alerts.buttons["Leave"].tap()
        XCTAssertTrue(app.buttons["Deal the cards"].waitForExistence(timeout: 5))
    }

    func testCardSizeSettingEnlargesHandAndTable() throws {
        continueAfterFailure = false
        app.launch()

        // Twelve cards is the fullest a hand gets, so this is the tightest fit for big cards.
        chooseSetup(opponents: "1 opponent", difficulty: "Tadpole", rounds: "1 round")
        setCardSize("Standard")
        app.buttons["Deal the cards"].tap()
        XCTAssertTrue(waitForStatus(choosePrompt, timeout: 30))
        let standardHand = handCardHeight()
        let standardTable = tableCardHeight()

        setCardSize("Large", screenshot: "card-size-setting")
        XCTAssertGreaterThan(handCardHeight(), standardHand * 1.12)
        XCTAssertGreaterThan(tableCardHeight(), standardTable * 1.12)
        capture("cards-large")

        setCardSize("Extra large")
        XCTAssertGreaterThan(handCardHeight(), standardHand * 1.3)
        XCTAssertGreaterThan(tableCardHeight(), standardTable * 1.3)
        XCTAssertEqual(handCards.count, 12)
        let window = app.windows.firstMatch.frame
        for card in handCards.allElementsBoundByIndex {
            XCTAssertTrue(window.insetBy(dx: -1, dy: -1).contains(card.frame), "A hand card runs off the screen")
        }
        capture("cards-extra-large")

        // The enlarged cards still play: one full turn, then the opponent's reply.
        rightmostHandCard().tap()
        capture("cards-extra-large-selected")
        if actionButton.waitForExistence(timeout: 1.5) {
            actionButton.tap()
        } else {
            targetCards.firstMatch.tap()
        }
        XCTAssertTrue(waitForStatus(choosePrompt, timeout: 60))
        XCTAssertEqual(handCards.count, 11)
        capture("cards-extra-large-second-turn")

        app.buttons["Leave match"].tap()
        app.alerts.buttons["Leave"].tap()
        XCTAssertTrue(app.buttons["Deal the cards"].waitForExistence(timeout: 5))

        // Three opponents leave the least room around the table.
        chooseSetup(opponents: "3 opponents", difficulty: "Tadpole", rounds: "1 round")
        app.buttons["Deal the cards"].tap()
        XCTAssertTrue(waitForStatus(choosePrompt, timeout: 30))
        capture("cards-extra-large-four-players")

        setCardSize("Standard")
        XCTAssertEqual(handCardHeight(), standardHand, accuracy: standardHand * 0.25)
    }

    // MARK: Reading the table

    private var handCards: XCUIElementQuery {
        app.descendants(matching: .any).matching(identifier: "hand-card")
    }

    private var targetCards: XCUIElementQuery {
        app.descendants(matching: .any).matching(identifier: "target-card")
    }

    /// Face-up table cards, whether or not they can be captured right now.
    private var tableCards: XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier IN {'table-card', 'target-card'}"))
    }

    /// Height of the most upright card in the fan; the tilted ones have taller bounding boxes.
    private func handCardHeight() -> CGFloat {
        handCards.allElementsBoundByIndex.map(\.frame.height).min() ?? 0
    }

    private func tableCardHeight() -> CGFloat {
        tableCards.allElementsBoundByIndex.map(\.frame.height).min() ?? 0
    }

    /// The status line as a gold button, shown when one tap would complete the move.
    private var actionButton: XCUIElement {
        app.buttons["status"]
    }

    private var statusText: String {
        let text = app.staticTexts["status"]
        return text.exists ? text.label : ""
    }

    private func waitForStatus(_ expected: String, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if statusText == expected { return true }
            usleep(150_000)
        }
        return false
    }

    /// Cards in the fan overlap, so only the rightmost one has its centre uncovered.
    private func rightmostHandCard() -> XCUIElement {
        let cards = handCards.allElementsBoundByIndex
        XCTAssertFalse(cards.isEmpty, "The player should still hold cards on their turn")
        return cards.max { $0.frame.midX < $1.frame.midX }!
    }

    private func summaryPoints(for name: String) -> Int {
        let row = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label MATCHES %@", "\(name), [0-9]+ points"))
            .firstMatch
        XCTAssertTrue(row.exists, "No summary row for \(name)")
        return Int(row.label.dropFirst(name.count + 2).prefix { $0.isNumber }) ?? -1
    }

    // MARK: Setup

    private func chooseSetup(opponents: String, difficulty: String, rounds: String) {
        app.buttons[opponents].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", difficulty)).firstMatch.tap()
        app.buttons[rounds].tap()
    }

    private func setFasterAnimations(_ isOn: Bool) {
        app.buttons["Settings"].tap()
        let toggle = app.switches["Faster animations"]
        // The sheet opens at half height with this row below the fold.
        for _ in 0..<3 where !(toggle.waitForExistence(timeout: 2) && toggle.isHittable) {
            app.swipeUp()
        }
        XCTAssertTrue(toggle.isHittable)
        if (toggle.value as? String == "1") != isOn {
            // The switch itself sits at the trailing edge of the row.
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        }
        app.buttons["Done"].tap()
    }

    /// Works from the menu and from the table: both have a Settings button.
    private func setCardSize(_ title: String, screenshot: String? = nil) {
        app.buttons["Settings"].tap()
        let choice = app.buttons[title]
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        choice.tap()
        if let screenshot { capture(screenshot) }
        app.buttons["Done"].tap()
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
