import Foundation

extension FitnessStore {
    func sets(for session: WorkoutSession, item: Int? = nil) -> [CompletedSet] {
        all(CompletedSet.self).filter { $0.session == session.id && (item == nil || $0.item == item) }
            .sorted { ($0.item, $0.number) < ($1.item, $1.number) }
    }

    // Use the saved prescription to exclude rehearsal sets, even after a plan edit.
    func lastWorkingWeight(for item: ExercisePrescription, before session: WorkoutSession) -> Double? {
        guard session.day.month == .second, item.block == "Основное", item.weight != "—" else { return nil }
        let past = all(WorkoutSession.self).filter { $0.finished != nil && $0.started <= session.started }
        let sessions = Dictionary(uniqueKeysWithValues: past.map { ($0.id, $0.day) })
        return all(CompletedSet.self).filter { set in
            set.exercise == item.exerciseID && (set.kilograms ?? 0) > 0 &&
            sessions[set.session]?.items.contains(where: {
                $0.id == set.item && $0.exerciseID == set.exercise && $0.block == "Основное"
            }) == true
        }.max { $0.date < $1.date }?.kilograms
    }

    func startWorkout(_ day: WorkoutDay) -> WorkoutSession? {
        guard active == nil, day.month == month, day.canStart, !day.items.isEmpty else { return nil }
        let session = WorkoutSession(day: day)
        return write(session) ? session : nil
    }

    @discardableResult
    func record(_ session: WorkoutSession, kilograms: Double?, repetitions: Int?, now: Date = .now) -> Bool {
        guard var current = matchingWorkout(session), !current.isResting, let item = current.exercise,
              kilograms != nil || repetitions != nil,
              kilograms.map({ $0.isFinite && $0 >= 0 }) ?? true,
              repetitions.map({ $0 >= 0 }) ?? true else { return false }
        let number = (sets(for: current, item: item.id).last?.number ?? 0) + 1
        let set = CompletedSet(session: current.id, item: item.id, exercise: item.exerciseID,
                               number: number, date: now, kilograms: kilograms, repetitions: repetitions)
        current.resetClock()
        let previous = current.index
        if number == item.sets, current.day.items.indices.contains(current.index + 1) {
            current.index += 1
        }
        if item.restSeconds > 0 {
            current.restPreviousIndex = previous
            current.restUntil = now.addingTimeInterval(Double(item.restSeconds))
        }
        return write(current, set: set)
    }

    func moveWorkout(_ session: WorkoutSession, by direction: Int, now: Date = .now) {
        guard var current = matchingWorkout(session), !current.isResting, let item = current.exercise,
              current.day.items.indices.contains(current.index + direction) else { return }
        let from = current.index
        current.index += direction
        current.resetClock()
        if direction > 0, item.restSeconds > 0, sets(for: current, item: item.id).count < item.sets {
            current.restPreviousIndex = from
            current.restUntil = now.addingTimeInterval(Double(item.restSeconds))
        }
        write(current)
    }

    func startManualRest(_ session: WorkoutSession, now: Date = .now) {
        guard var current = matchingWorkout(session), !current.isResting, let item = current.exercise else { return }
        current.resetClock()
        current.manualRest = true
        current.restPreviousIndex = current.index
        current.restUntil = now.addingTimeInterval(Double(item.restSeconds > 0 ? item.restSeconds : 60))
        write(current)
    }

    func toggleWorkoutClock(_ session: WorkoutSession, now: Date = .now) {
        guard var current = matchingWorkout(session), !current.isResting else { return }
        if current.clockStarted == nil {
            current.clockStarted = now
            current.paused = false
        } else {
            current.clockAccumulated = current.elapsed(at: now)
            current.clockStarted = nil
            current.paused = true
        }
        write(current)
    }

    func resetWorkoutClock(_ session: WorkoutSession) {
        guard var current = matchingWorkout(session), !current.isResting else { return }
        current.resetClock()
        write(current)
    }

    func toggleWorkoutRest(_ session: WorkoutSession, now: Date = .now) {
        guard var current = matchingWorkout(session), current.isResting else { return }
        if let remaining = current.pausedRest {
            current.restUntil = now.addingTimeInterval(remaining)
            current.pausedRest = nil
        } else {
            current.pausedRest = current.remaining(at: now)
            current.restUntil = nil
        }
        write(current)
    }

    func extendWorkoutRest(_ session: WorkoutSession, now: Date = .now) {
        guard var current = matchingWorkout(session), current.isResting else { return }
        let seconds = current.remaining(at: now) + 20
        if current.pausedRest != nil { current.pausedRest = seconds }
        else { current.restUntil = now.addingTimeInterval(seconds) }
        write(current)
    }

    @discardableResult
    func endWorkoutRest(_ session: WorkoutSession, expired: Bool, now: Date = .now) -> WorkoutSession? {
        guard var current = matchingWorkout(session), current.isResting,
              !expired || (current.pausedRest == nil && current.remaining(at: now) == 0) else { return nil }
        current.clearRest()
        // Builds before 1.1 advanced past the last exercise before starting its rest.
        if current.exercise == nil { current.finished = now }
        return write(current) ? current : nil
    }

    func finishWorkout(_ session: WorkoutSession, endedEarly: Bool = false, now: Date = .now) -> WorkoutSession? {
        guard var current = matchingWorkout(session) else { return nil }
        current.clearRest()
        current.resetClock()
        current.endedEarly = endedEarly ? true : nil
        current.finished = now
        return write(current) ? current : nil
    }

    private func matchingWorkout(_ session: WorkoutSession) -> WorkoutSession? {
        guard let current = active, current.id == session.id, current.index == session.index else { return nil }
        return current
    }
}
