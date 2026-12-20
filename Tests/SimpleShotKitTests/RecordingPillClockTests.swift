import Foundation
import Testing
@testable import SimpleShotKit

@Suite("RecordingPillClock")
struct RecordingPillClockTests {
    @Test func formatsElapsedAndLimit() {
        #expect(RecordingPillClock.display(elapsed: 0, limit: 45) == "0:00 / 0:45")
        #expect(RecordingPillClock.display(elapsed: 32.4, limit: 45) == "0:32 / 0:45")
        #expect(RecordingPillClock.display(elapsed: 59.9, limit: nil) == "0:59")
        #expect(RecordingPillClock.display(elapsed: 60, limit: nil) == "1:00")
        #expect(RecordingPillClock.display(elapsed: 125.2, limit: nil) == "2:05")
    }

    @Test func clampsElapsedToLimit() {
        #expect(RecordingPillClock.display(elapsed: 45, limit: 45) == "0:45 / 0:45")
        #expect(RecordingPillClock.display(elapsed: 45.8, limit: 45) == "0:45 / 0:45")
        #expect(RecordingPillClock.display(elapsed: 90, limit: 45) == "0:45 / 0:45")
    }

    @Test func handlesNegativeAndNonFiniteValues() {
        #expect(RecordingPillClock.display(elapsed: -3, limit: 45) == "0:00 / 0:45")
        #expect(RecordingPillClock.display(elapsed: -3, limit: nil) == "0:00")
        #expect(RecordingPillClock.timeString(from: .nan) == "0:00")
        #expect(RecordingPillClock.timeString(from: .infinity) == "0:00")
    }

    @Test func widthReferenceTextCoversFullLimitString() {
        #expect(RecordingPillClock.widthReferenceText(limit: 45) == "0:45 / 0:45")
        #expect(RecordingPillClock.widthReferenceText(limit: 3661) == "61:01 / 61:01")
        #expect(RecordingPillClock.widthReferenceText(limit: nil) == "59:59")
        #expect(RecordingPillClock.widthReferenceText(limit: 45).count == 11)
    }
}
