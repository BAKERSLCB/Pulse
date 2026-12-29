import XCTest
@testable import Pulse

final class ScheduleResolverTests: XCTestCase {
    private let cal = SampleData.calendar
    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d))!
    }
    private func workout(_ name: String, order: Int, weekdays: [Int]) -> Workout {
        Workout(name: name, weekdays: weekdays, order: order, exercises: [])
    }
    func testAppWeekdayMapsMondayTo1AndSundayTo7() {
        XCTAssertEqual(ScheduleResolver.appWeekday(of: date(2026, 6, 15), calendar: cal), 1) // Mon
        XCTAssertEqual(ScheduleResolver.appWeekday(of: date(2026, 6, 21), calendar: cal), 7) // Sun
    }
    func testSpecificEntryWins() {
        let w = workout("A", order: 0, weekdays: [1])
        XCTAssertEqual(ScheduleResolver.plan(for: date(2026, 6, 15), entry: .rest, workouts: [w], calendar: cal), .rest)
    }
    func testRecurringWeekdayWhenNoEntry() {
        let w = workout("A", order: 0, weekdays: [1])
        XCTAssertEqual(ScheduleResolver.plan(for: date(2026, 6, 15), entry: nil, workouts: [w], calendar: cal), .workout(w.id))
    }
    func testEmptyWhenNeither() {
        let w = workout("A", order: 0, weekdays: [3])
        XCTAssertNil(ScheduleResolver.plan(for: date(2026, 6, 15), entry: nil, workouts: [w], calendar: cal)) // Mon; w is Wed-only
    }
    // MARK: Completed days (issue #115)

    private func session(_ workout: UUID?, on day: Int, sets: Int = 1, finished: Bool = true) -> WorkoutSession {
        let start = date(2026, 6, day).addingTimeInterval(18 * 3_600)
        return WorkoutSession(workoutID: workout, startedAt: start,
                              endedAt: finished ? start.addingTimeInterval(3_600) : nil,
                              sets: (0..<sets).map {
                                  SessionSet(exerciseID: UUID(), order: $0, reps: 8, weight: 60, type: .working)
                              })
    }
    /// The plan for `day` June 2026, seen on Tuesday 16 June.
    private func plan(_ day: Int, entry: DayPlan? = nil, workouts: [Workout] = [], cycle: RollingCycle? = nil,
                      sessions: [WorkoutSession]) -> DayPlan? {
        ScheduleResolver.plan(for: date(2026, 6, day), entry: entry, workouts: workouts, calendar: cal,
                              cycle: cycle, sessions: sessions, today: date(2026, 6, 16).addingTimeInterval(72_000))
    }

    func testAPlannedDayIsDoneOnceItsWorkoutIsLogged() {
        let w = workout("A", order: 0, weekdays: [1, 2])
        let monday = session(w.id, on: 15), today = session(w.id, on: 16)
        XCTAssertEqual(plan(15, workouts: [w], sessions: [today, monday]), .done(monday.id))
        XCTAssertEqual(plan(16, workouts: [w], sessions: [today, monday]), .done(today.id))
        XCTAssertEqual(plan(16, entry: .workout(w.id), sessions: [today]), .done(today.id))
        XCTAssertEqual(plan(16, workouts: [w], sessions: [monday]), .workout(w.id))
    }

    func testADifferentWorkoutCompletesAPastDayButNotToday() {
        let w = workout("A", order: 0, weekdays: [1, 2])
        let monday = session(UUID(), on: 15), today = session(UUID(), on: 16)
        XCTAssertEqual(plan(15, workouts: [w], sessions: [monday]), .done(monday.id))
        XCTAssertEqual(plan(16, workouts: [w], sessions: [today]), .workout(w.id))
    }

    func testAnUnplannedDayWithAWorkoutIsDoneButARestDayStaysRest() {
        let logged = session(UUID(), on: 16)
        XCTAssertEqual(plan(16, sessions: [logged]), .done(logged.id))
        XCTAssertEqual(plan(16, entry: .rest, sessions: [logged]), .rest)
    }

    func testUnfinishedAndEmptyWorkoutsDoNotCompleteADay() {
        let w = workout("A", order: 0, weekdays: [1])
        XCTAssertEqual(plan(15, workouts: [w], sessions: [session(w.id, on: 15, finished: false),
                                                         session(w.id, on: 15, sets: 0)]), .workout(w.id))
    }

    func testDaysBeforeACycleStartedStayDone() {
        let w = workout("A", order: 0, weekdays: [1])
        let cycle = RollingCycle(workoutIDs: [w.id], restWeekdays: [], startedAt: date(2026, 6, 16))
        let monday = session(w.id, on: 15)
        XCTAssertEqual(plan(15, workouts: [w], cycle: cycle, sessions: [monday]), .done(monday.id))
        XCTAssertEqual(plan(15, workouts: [w], cycle: cycle, sessions: []), .workout(w.id))
    }

    func testTiebreakByLowestOrder() {
        let a = workout("A", order: 1, weekdays: [1])
        let b = workout("B", order: 0, weekdays: [1])
        XCTAssertEqual(ScheduleResolver.plan(for: date(2026, 6, 15), entry: nil, workouts: [a, b], calendar: cal), .workout(b.id))
    }
}
