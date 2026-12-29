import Foundation

@MainActor
enum TodayWorkoutResolver {
    /// The hydrated workout to launch for `date`, or nil if today is rest/empty/done.
    static func workout(on date: Date, schedule: any ScheduleRepository,
                        workouts: any WorkoutRepository, calendar: Calendar,
                        rollingCycles: (any RollingCycleRepository)? = nil,
                        sessions: (any SessionRepository)? = nil,
                        bufferedSessions: [WorkoutSession] = []) async throws -> Workout? {
        let day = calendar.startOfDay(for: date)
        let entry = try await schedule.plan(for: day)
        let all = try await workouts.fetchWorkouts()
        let cycle = try await rollingCycles?.load()
        // A cycle can't tell what's next without the history. Any other plan can still
        // start when it fails to load, such as when offline.
        let synced: [WorkoutSession]
        if cycle != nil { synced = try await sessions?.fetchSessions(limit: nil) ?? [] }
        else { synced = (try? await sessions?.fetchSessions(limit: nil)) ?? [] }
        let history = WorkoutSession.mergingBuffered(bufferedSessions, into: synced)
        guard case let .workout(id)? = ScheduleResolver.plan(for: day, entry: entry,
                                                             workouts: all, calendar: calendar, cycle: cycle,
                                                             sessions: history, today: date)
        else { return nil }
        // Already loaded, and unlike a single workout, the list has an offline copy.
        if let workout = all.first(where: { $0.id == id }) { return workout }
        return try await workouts.fetchWorkout(id: id)
    }
}
