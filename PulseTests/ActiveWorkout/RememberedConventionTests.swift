import XCTest
@testable import Pulse

/// A lift logged per hand or per leg starts the same way in later workouts.
@MainActor
final class RememberedConventionTests: XCTestCase {
    private let dumbbells = Variation(name: "DBs", equipment: "Dumbbells")
    private let smith = Variation(name: "Smith", equipment: "Smith Machine")
    private lazy var press = Exercise(name: "Incline Press", muscleGroup: "Chest", variations: [dumbbells, smith])
    private let store = MockStore(seeded: false)

    private func set(_ weight: Double, _ convention: LoadConvention?, order: Int = 0, type: SetType = .working,
                     variation: Variation? = nil, machine: Machine? = nil) -> SessionSet {
        SessionSet(exerciseID: press.id, variationID: (variation ?? dumbbells).id, order: order, reps: 8,
                   weight: weight, type: type, machineID: machine?.id, loadConvention: convention)
    }

    private func log(daysAgo: Double, _ sets: SessionSet...) {
        let day = Date.now.addingTimeInterval(-daysAgo * 86_400)
        store.sessions.append(WorkoutSession(workoutID: nil, startedAt: day, endedAt: day, sets: sets))
    }

    private func workout(_ variation: Variation? = nil, weight: Double? = nil, slots: Int = 1) -> Workout {
        Workout(name: "Press", order: 0, exercises: (0..<slots).map { _ in
            WorkoutExercise(exercise: press, variationID: (variation ?? dumbbells).id,
                            sets: Array(repeating: SetSpec(reps: 8, rir: 2, type: .working, weight: weight), count: 2))
        })
    }

    private func model(history: (any HistoryRepository)? = nil) -> ActiveWorkoutModel {
        ActiveWorkoutModel(exerciseRepo: MockSwapAlternativesRepository(),
                           historyRepo: history ?? SessionHistory(sessions: InMemorySessionRepository(store: store)),
                           sessionWriter: MockSessionWriter(), machineRepo: InMemoryMachineRepository(store: store))
    }

    private func started(_ workout: Workout) async -> ActiveWorkoutModel {
        let m = model()
        m.startWorkout(workout)
        m.beginSets()
        await m.awaitSuggestion()
        return m
    }

    /// The older total is about twice the per-hand weight. Carrying it over as per
    /// hand would ask for double the load.
    func testTheLastChoiceComesBackWithItsOwnWeight() async {
        log(daysAgo: 7, set(40, .total))
        log(daysAgo: 3, set(20, .perHand))
        let m = await started(workout(weight: 44))
        XCTAssertEqual(m.setup(for: 0).convention, .perHand)
        XCTAssertEqual(m.targetHistory?.sets.map(\.weight), [20])
        XCTAssertTrue((20...22.5).contains(m.seedWeight), "\(m.seedWeight)")
        m.logSet(reps: 8, weight: m.seedWeight)
        XCTAssertEqual(m.loggedSets[0]?.loadConvention, .perHand)
    }

    func testChoosingTotalAgainIsRememberedToo() async {
        log(daysAgo: 7, set(20, .perHand))
        log(daysAgo: 3, set(40, .total))
        let m = await started(workout())
        XCTAssertEqual(m.setup(for: 0).convention, .total)
        XCTAssertEqual(m.targetHistory?.sets.map(\.weight), [40])
    }

    func testUnmarkedAndUnknownLiftsStartAsTotal() async {
        var m = await started(workout(weight: 30))
        XCTAssertEqual(m.setup(for: 0).convention, .total)
        XCTAssertEqual(m.seedWeight, 30)
        log(daysAgo: 3, set(40, nil))
        m = await started(workout())
        XCTAssertEqual(m.setup(for: 0).convention, .total)
        XCTAssertEqual(m.targetHistory?.sets.map(\.weight), [40])
    }

    /// Any kind of set shows how the lift is counted, and the last one wins.
    func testTheLastSetOfTheWorkoutDecides() async {
        log(daysAgo: 3, set(40, .total), set(20, .perHand, order: 1, type: .failure))
        let m = await started(workout())
        XCTAssertEqual(m.setup(for: 0).convention, .perHand)
    }

    func testOtherVariationsAndMachinesKeepTheirOwnConvention() async {
        let machine = Machine(exerciseID: press.id, name: "Smith", preferredAt: .distantPast)
        store.machines = [machine]
        log(daysAgo: 4, set(20, .perHand))
        log(daysAgo: 2, set(60, .total, variation: smith, machine: machine))
        let m = await started(workout(smith))
        XCTAssertEqual(m.selectedMachineID(forExercise: 0), machine.id)
        XCTAssertEqual(m.setup(for: 0).convention, .total)
        m.swap(exerciseIndex: 0, to: press, variationID: dumbbells.id)
        await m.awaitSuggestion()
        XCTAssertEqual(m.setup(for: 0).convention, .perHand)
        XCTAssertEqual(m.targetHistory?.sets.map(\.weight), [20])
    }

    func testAChoiceMadeTodayWinsAndReachesALaterSlot() async {
        log(daysAgo: 3, set(40, .total))
        let m = await started(workout(slots: 2))
        m.setConvention(.perHand, forExercise: 0)
        await m.awaitSuggestion()
        m.logSet(reps: 8, weight: 20)
        m.jump(toExerciseIndex: 1)
        await m.awaitSuggestion()
        XCTAssertEqual(m.setup(for: 0).convention, .perHand)
        XCTAssertEqual(m.setup(for: 1).convention, .perHand)
        m.setConvention(.total, forExercise: 1)
        await m.awaitSuggestion()
        XCTAssertEqual(m.setup(for: 1).convention, .total)
    }

    func testItSurvivesResumingTheWorkout() async {
        log(daysAgo: 3, set(20, .perHand))
        let m = await started(workout())
        let resumed = model(history: OfflineHistory())
        resumed.restore(from: m.snapshot)
        await resumed.awaitSuggestion()
        XCTAssertEqual(resumed.setup(for: 0).convention, .perHand)
    }

    /// The set was on screen as a total. Untouched, it starts again per hand.
    func testALateAnswerRestartsAnUntouchedSet() async {
        log(daysAgo: 3, set(20, .perHand))
        let m = model()
        m.startWorkout(workout(weight: 44))
        m.beginSets()
        let shown = m.targetRevision, watch = m.watchTargetID
        XCTAssertEqual(m.setup(for: 0).convention, .total)
        await m.prefetchTargets()
        await m.awaitSuggestion()
        XCTAssertEqual(m.setup(for: 0).convention, .perHand)
        XCTAssertNotEqual(m.targetRevision, shown)
        XCTAssertNotEqual(m.watchTargetID, watch)
        XCTAssertTrue(m.targetLoaded)
        XCTAssertLessThanOrEqual(m.seedWeight, 22.5)
    }

    /// Once edited, the set keeps its numbers and stays a total. The next one follows
    /// the remembered choice, not the total this one had to assume.
    func testALateAnswerLeavesAnEditedSetAloneUntilTheNextOne() async {
        log(daysAgo: 3, set(20, .perHand))
        let m = model()
        m.startWorkout(workout(weight: 44))
        m.beginSets()
        m.entryEdited = true
        let shown = m.targetRevision
        await m.prefetchTargets()
        await m.awaitSuggestion()
        XCTAssertEqual(m.targetRevision, shown, "restarting would clear what was typed")
        XCTAssertEqual(m.setup(for: 0).convention, .total)
        m.logSet(reps: 8, weight: 42)
        XCTAssertEqual(m.loggedSets[0]?.loadConvention, .total)
        m.afterRest()
        await m.awaitSuggestion()
        XCTAssertEqual(m.setup(for: 0).convention, .perHand)
        XCTAssertLessThanOrEqual(m.seedWeight, 22.5)
    }

    func testASetLoggedBeforeTheAnswerDoesNotReplaceTheRememberedChoice() async {
        log(daysAgo: 3, set(20, .perHand))
        let m = model()
        m.startWorkout(workout(weight: 44))
        m.beginSets()
        m.logSet(reps: 8, weight: 44)
        m.afterRest()
        await m.awaitSuggestion()
        XCTAssertEqual(m.loggedSets[0]?.loadConvention, .total)
        XCTAssertEqual(m.setup(for: 0).convention, .perHand)
    }

    func testAFailedLookupShowsNoHistory() async {
        let m = model(history: OfflineHistory())
        m.startWorkout(workout())
        await m.awaitSuggestion()
        XCTAssertTrue(m.targetLoaded)
        XCTAssertTrue(m.historyUnavailable)
        XCTAssertTrue(m.conventionOverrides.isEmpty, "total was not chosen, only shown")
    }

    func testAWorkoutStillWaitingToUploadIsRemembered() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let waiting = PendingSessionStore(directory: directory)
        waiting.enqueue(WorkoutSession(workoutID: nil, startedAt: .now, endedAt: .now, sets: [set(20, .perHand)]))
        let pending = PendingWorkoutHistory(store: waiting) { _ in throw URLError(.notConnectedToInternet) }
        let lift = MachineFreeLift(exerciseID: press.id, variationID: dumbbells.id)
        let older = HistoricSetGroup(id: UUID(), date: .now.addingTimeInterval(-86_400), sets: [set(40, .total)])
        let online = try await pending.latestGroup(for: lift) { older }
        XCTAssertEqual(lift.convention(in: online?.sets ?? []), .perHand)
        let offline = try await pending.latestGroup(for: lift) { throw URLError(.notConnectedToInternet) }
        XCTAssertEqual(lift.convention(in: offline?.sets ?? []), .perHand)
    }
}

private struct OfflineHistory: HistoryRepository {
    func recentSetGroups(exerciseID: Exercise.ID) async throws -> [HistoricSetGroup] {
        throw URLError(.notConnectedToInternet)
    }
}
