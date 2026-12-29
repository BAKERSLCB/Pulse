import XCTest
@testable import Pulse

@MainActor
final class PlanScheduleResolutionTests: XCTestCase {
    func testRecurringWorkoutAppearsOnItsWeekdayWithoutAPlanEntry() async throws {
        let store = MockStore()
        store.schedule = [:]                    // no per-date entries
        // SampleData.program already contains Push (weekdays:[1]) / Pull (weekdays:[3]) /
        // Legs (weekdays:[5]). MockStore(seeded:true) puts them in store.programs, so
        // InMemoryWorkoutRepository.fetchWorkouts() returns all three via store.allWorkouts.
        let cal = SampleData.calendar
        let now = cal.date(from: DateComponents(year: 2026, month: 6, day: 15))!  // Monday
        let model = PlanModel(schedule: InMemoryScheduleRepository(store: store),
                              workouts: InMemoryWorkoutRepository(store: store),
                              calendar: cal, now: now)
        await model.load()
        XCTAssertEqual(model.agenda.first?.name, "Push")   // Push recurs on Monday
    }

    func testALoggedWorkoutMarksItsWeekdayDoneWithoutACycle() async {
        let store = MockStore()
        store.schedule = [:]
        let cal = SampleData.calendar
        let monday = cal.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 20))!
        store.sessions = [WorkoutSession(
            workoutID: SampleData.pushWorkout.id, startedAt: monday, endedAt: monday.addingTimeInterval(3_600),
            sets: [SessionSet(exerciseID: UUID(), order: 0, reps: 8, weight: 60, type: .working)])]
        let model = PlanModel(schedule: InMemoryScheduleRepository(store: store),
                              workouts: InMemoryWorkoutRepository(store: store),
                              sessions: InMemorySessionRepository(store: store),
                              calendar: cal, now: monday.addingTimeInterval(7_200))
        await model.load()
        XCTAssertEqual(model.schedule[15]?.state, .done)
        XCTAssertEqual(model.agenda.first?.isDone, true)
        XCTAssertEqual(model.summary.done, 1)
    }
}
