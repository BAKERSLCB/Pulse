import XCTest
@testable import Pulse

@MainActor
final class StartResolutionTests: XCTestCase {
    func testResolvesTodaysRecurringWorkout() async throws {
        let store = MockStore(); store.schedule = [:]   // recurrence-only path
        let cal = SampleData.calendar
        let monday = cal.date(from: DateComponents(year: 2026, month: 6, day: 15))!
        let w = try await TodayWorkoutResolver.workout(on: monday,
                  schedule: InMemoryScheduleRepository(store: store),
                  workouts: InMemoryWorkoutRepository(store: store), calendar: cal)
        XCTAssertEqual(w?.id, SampleData.pushWorkout.id)
    }

    func testAWorkoutAlreadyLoggedTodayIsNotStartedAgain() async throws {
        let store = MockStore(); store.schedule = [:]
        let cal = SampleData.calendar
        let monday = cal.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 18))!
        store.sessions = [WorkoutSession(
            workoutID: SampleData.pushWorkout.id, startedAt: monday, endedAt: monday.addingTimeInterval(3_600),
            sets: [SessionSet(exerciseID: UUID(), order: 0, reps: 8, weight: 60, type: .working)])]
        let w = try await TodayWorkoutResolver.workout(on: monday.addingTimeInterval(7_200),
                  schedule: InMemoryScheduleRepository(store: store),
                  workouts: InMemoryWorkoutRepository(store: store), calendar: cal,
                  sessions: InMemorySessionRepository(store: store))
        XCTAssertNil(w)
    }
}
