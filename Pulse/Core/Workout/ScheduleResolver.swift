import Foundation

/// Computes the effective plan for a date by reconciling the per-date schedule
/// (`plan_entries`) with each workout's recurring `weekdays`. Pure + testable;
/// shared by Today and the Plan tab so they always agree.
enum ScheduleResolver {
    /// Gregorian weekday (1=Sun…7=Sat) → app weekday (Mon=1…Sun=7).
    static func appWeekday(of date: Date, calendar: Calendar) -> Int {
        let greg = calendar.component(.weekday, from: date)
        return ((greg + 5) % 7) + 1
    }

    /// Precedence: a specific `plan_entry` wins; else the recurring workout whose
    /// `weekdays` include this weekday (lowest `order`); else `nil` (no plan —
    /// callers map that to their own empty/rest state).
    ///
    /// Nothing stores that a day was completed, so `.done` comes from `sessions`.
    /// A rolling cycle has its own rule from the day it starts.
    static func plan(for date: Date, entry: DayPlan?,
                     workouts: [Workout], calendar: Calendar, cycle: RollingCycle? = nil,
                     sessions: [WorkoutSession] = [], today: Date = .now) -> DayPlan? {
        let day = calendar.startOfDay(for: date)
        if let cycle, day >= calendar.startOfDay(for: cycle.startedAt) {
            return cycle.plan(on: date, today: today, entry: entry, workouts: workouts,
                              sessions: sessions, calendar: calendar)
        }
        let planned = entry ?? weekdayPlan(for: date, workouts: workouts, calendar: calendar)
        if let session = completion(of: planned, on: day, sessions: sessions, today: today, calendar: calendar) {
            return .done(session.id)
        }
        return planned
    }

    private static func weekdayPlan(for date: Date, workouts: [Workout], calendar: Calendar) -> DayPlan? {
        let wd = appWeekday(of: date, calendar: calendar)
        return workouts.filter { $0.weekdays.contains(wd) }
            .min { $0.order < $1.order }
            .map { .workout($0.id) }
    }

    /// The logged workout that completes `day`, if there is one. Once a day is over,
    /// any workout counts, as it does for the streak. Until then, a different workout
    /// leaves the planned one ready to start.
    private static func completion(of planned: DayPlan?, on day: Date, sessions: [WorkoutSession],
                                   today: Date, calendar: Calendar) -> WorkoutSession? {
        let logged = sessions.filter {
            $0.endedAt != nil && !$0.sets.isEmpty && calendar.isDate($0.startedAt, inSameDayAs: day)
        }
        switch planned {
        case .workout(let id)?:
            if let match = logged.first(where: { $0.workoutID == id }) { return match }
            return day < calendar.startOfDay(for: today) ? logged.first : nil
        case nil:
            return logged.first
        case .rest?, .done?:
            return nil
        }
    }
}
