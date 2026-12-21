import Foundation

// Small offline runner for Macs that have only Apple's Command Line Tools.
func XCTAssertTrue(_ value: Bool, file: StaticString = #file, line: UInt = #line) {
    precondition(value, "Expected true", file: file, line: line)
}
func XCTAssertFalse(_ value: Bool, file: StaticString = #file, line: UInt = #line) {
    precondition(!value, "Expected false", file: file, line: line)
}
func XCTAssertNil<T>(_ value: T?, file: StaticString = #file, line: UInt = #line) {
    precondition(value == nil, "Expected nil", file: file, line: line)
}
func XCTAssertEqual<T: Equatable>(_ lhs:T, _ rhs:T, file: StaticString = #file, line: UInt = #line) {
    precondition(lhs == rhs, "\(lhs) != \(rhs)", file: file, line: line)
}
func XCTAssertThrowsError<T>(_ expression: @autoclosure () throws -> T, file: StaticString = #file, line: UInt = #line) {
    do { _ = try expression(); fatalError("Expected error",file:file,line:line) } catch {}
}

@main
struct Check {
    static func main() throws {
        let t = TodayTests()
        let tests: [(String, () throws -> Void)] = [
            ("Weekdays, abbreviations and source-zone rollover", t.testWeekdayDeadlines),
            ("Deadlines, end of day and clock order", t.testCutoffWordOrder),
            ("Relative dates, ordinal and day-first dates", t.testRelativeAndWrittenDates),
            ("Chinese weekdays, clocks and deadlines", t.testChinesePhrases),
            ("Literal titles and conflicting dates", t.testLiteralAndInvalidPhrases),
            ("Deadlines in English and Chinese", t.testDeadlineCapture),
            ("AoE, year boundaries and local conversion", t.testAnywhereOnEarth),
            ("AoE appointments and deadline phrases", t.testAoEClocks),
            ("AoE through DST changes, year rollover and the last minute", t.testAoETransitions),
            ("Countdowns, DST and overdue states", t.testDeadlineBoundaries),
            ("Task and step deadlines in Markdown", t.testDeadlineNotebook),
            ("Priority metadata, reload and export", t.testPriorityMetadata),
            ("Hand-edited priority fields", t.testEditedPriorities),
            ("Focus across dates", t.testFocusAcrossDates),
            ("Unscheduled capture", t.testPlainCapture), ("Date and time hints", t.testCaptureTimes),
            ("Markdown round-trip", t.testRoundTrip), ("Reordering and notes", t.testMovement),
            ("Review and carry", t.testReviewAcrossGapsAndDismissal), ("Weekly window", t.testWeeklyWindow),
            ("Persistence", t.testPersistenceAndMove), ("External edits", t.testExternalEdit),
            ("Interrupted moves", t.testInterruptedMove),
            ("Meeting providers and URL boundaries", t.testInvitations),
            ("Meeting times, dates, Markdown and weekly reports", t.testMeetingCapture),
            ("Time zones and literal input", t.testZones), ("Local day boundaries", t.testRollover),
            ("M/D appointments, parenthesized zones and local fallback", t.testLocalAppointments),
            ("DST offsets, gaps and folds", t.testDaylightSaving), ("Nested Markdown and persistence", t.testSubtasks)
        ]
        for (name, body) in tests {
            defer { t.tearDown() }
            try body()
            print("PASS  \(name)")
        }
    }
}
