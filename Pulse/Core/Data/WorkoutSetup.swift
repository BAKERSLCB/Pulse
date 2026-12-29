import Foundation

/// Only working sets on this exact setup may seed its next working weight.
struct WorkoutSetup: Equatable, Hashable {
    let exerciseID: Exercise.ID
    let variationID: Variation.ID?
    let machineID: Machine.ID?
    let convention: LoadConvention

    /// Sessions fetched per setup: twice a week for the weeks a suggestion looks back.
    static let historyLimit = 8

    var cacheKey: String {
        "target.\(exerciseID.uuidString).\(variationID?.uuidString ?? "base").\(machineID?.uuidString ?? "none").\(convention.rawValue)"
    }

    func matches(_ set: SessionSet) -> Bool {
        set.exerciseID == exerciseID && set.variationID == variationID &&
        set.machineID == machineID && (set.loadConvention ?? .total) == convention
    }

    func latest(in groups: [HistoricSetGroup]) -> HistoricSetGroup? { matching(in: groups).first }

    /// Each session's working sets on this setup, newest session first.
    func matching(in groups: [HistoricSetGroup]) -> [HistoricSetGroup] {
        groups.sorted {
            $0.date == $1.date ? $0.id.uuidString > $1.id.uuidString : $0.date > $1.date
        }.compactMap { group in
            var result = group
            result.sets = group.sets.filter { matches($0) && $0.type == .working }
                .sorted { $0.order == $1.order ? $0.id.uuidString < $1.id.uuidString : $0.order < $1.order }
            return result.sets.isEmpty ? nil : result
        }
    }
}

/// An exercise done without a saved machine. The latest workout's sets say how the
/// lifter counts its load: in total, per hand or per leg.
struct MachineFreeLift: Hashable {
    let exerciseID: Exercise.ID
    let variationID: Variation.ID?

    /// Kept apart from "target." entries, which are dropped after each save: offline,
    /// an older answer is still better than falling back to total load.
    var cacheKey: String { "convention.\(exerciseID.uuidString).\(variationID?.uuidString ?? "base")" }

    func matches(_ set: SessionSet) -> Bool {
        set.exerciseID == exerciseID && set.variationID == variationID && set.machineID == nil
    }

    func latest(in groups: [HistoricSetGroup]) -> HistoricSetGroup? {
        groups.filter { $0.sets.contains(where: matches) }.max {
            $0.date == $1.date ? $0.id.uuidString < $1.id.uuidString : $0.date < $1.date
        }
    }

    /// How the last of these sets was counted. Sets with no marking are totals.
    func convention(in sets: some Sequence<SessionSet>) -> LoadConvention? {
        sets.filter(matches).max { $0.order < $1.order }.map { $0.loadConvention ?? .total }
    }
}

extension Machine {
    /// Sorting and validation at the boundary also tolerates older/imported stacks.
    /// Keep even imperial display safely inside the integer formatter's range.
    static func validLoad(_ kg: Double) -> Bool {
        kg.isFinite && kg >= 0 && kg < Double(Int.max) * Units.kilogramsPerPound
    }

    var stack: [Double] { Array(Set(loadsKg.filter(Self.validLoad))).sorted() }

    func selectable(_ weight: Double) -> Double {
        stack.min { abs($0 - weight) < abs($1 - weight) } ?? weight
    }

    func adjacent(to weight: Double, increasing: Bool, fallback: Double) -> Double {
        let loads = stack
        guard let first = loads.first, let last = loads.last else {
            return max(0, increasing ? weight + fallback : weight - fallback)
        }
        return increasing ? loads.first(where: { $0 > weight + 0.000001 }) ?? last
            : loads.last(where: { $0 < weight - 0.000001 }) ?? first
    }
}
