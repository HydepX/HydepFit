import AVFoundation
import ImageIO
import SwiftUI
import UIKit

extension FitnessStore {
    func sets(for session: WorkoutSession, item: Int? = nil) -> [CompletedSet] {
        all(CompletedSet.self).filter { $0.session == session.id && (item == nil || $0.item == item) }
            .sorted { ($0.item, $0.number) < ($1.item, $1.number) }
    }

    func record(_ session: WorkoutSession, kilograms: Double?, repetitions: Int?, now: Date = .now) {
        guard let current = active, current.id == session.id, current.index == session.index,
              !current.paused, current.restUntil == nil, current.pausedRest == nil,
              current.day.items.indices.contains(current.index) else { return }
        let item = current.day.items[current.index]
        guard kilograms != nil || repetitions != nil else { return }
        let number = sets(for: current, item: item.id).count + 1
        guard number <= item.sets else { return }
        let set = CompletedSet(session: current.id, item: item.id, exercise: item.exerciseID, number: number, date: now, kilograms: kilograms, repetitions: repetitions)
        var updated = current
        let last = number == item.sets
        if last { updated.index += 1 }
        if item.restSeconds > 0 {
            updated.restUntil = now.addingTimeInterval(Double(item.restSeconds))
        } else if updated.index == current.day.items.count {
            updated.finished = now
        }
        write(updated, set: set)
    }
}

struct TrainingView: View {
    let store: FitnessStore

    var body: some View {
        Group {
            if let active = store.active {
                ActiveWorkout(store: store, workout: active)
            } else {
                List {
                    let completed = Set(store.all(WorkoutSession.self).filter { $0.finished != nil }.map { $0.day.id })
                    let total = store.days.filter(\.canStart).count
                    Section {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Программа на 30 дней").font(.title2.bold())
                            Text("Силовые A / B / C · разминка · заминка").foregroundStyle(.secondary)
                            ProgressView(value: Double(completed.count), total: Double(max(1, total)))
                            Text("Завершено тренировок: \(completed.count) из \(total)").font(.subheadline)
                        }.padding(.vertical, 8)
                    }
                    Section("Расписание") {
                        ForEach(store.days) { day in
                            NavigationLink {
                                DayDetail(store: store, dayID: day.id)
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text("День \(day.id) · \(day.kind)").font(.headline)
                                        if completed.contains(day.id) {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundStyle(Color.accentColor)
                                                .accessibilityLabel("Завершено")
                                        }
                                    }
                                    Text("Неделя \(day.week) · \(day.steps) шагов").foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    Section("Правила программы") {
                        ForEach(store.plan.guidance, id: \.self) { Text($0) }
                    }
                }
            }
        }
        .navigationTitle("Тренировка")
    }
}

struct DayDetail: View {
    let store: FitnessStore
    let dayID: Int
    @Environment(\.dismiss) private var dismiss
    @State private var changing: WorkoutDay?

    var body: some View {
        if let day = store.days.first(where: { $0.id == dayID }) {
            List {
                Text("\(day.kind) · \(day.steps) шагов")
                ForEach(day.items) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.name).font(.headline)
                        Text("\(item.block) · \(item.sets) × \(item.reps)")
                        if item.weight != "—" { Text("Рекомендуемый вес: \(item.weight)") }
                        if item.restSeconds > 0 { Text("Отдых: \(item.rest)") }
                        if let instruction = item.instruction { Text(instruction).foregroundStyle(.secondary) }
                    }
                }
                if day.canStart {
                    Button("Начать тренировку") {
                        if store.active == nil && store.write(WorkoutSession(day: day)) { dismiss() }
                    }.buttonStyle(.borderedProminent)
                    Button("Изменить план") { changing = day }
                }
            }
            .navigationTitle("День \(day.id)")
            .sheet(item: $changing) { DayEditor(store: store, day: $0) }
        }
    }
}

struct DayEditor: View {
    let store: FitnessStore
    @State var day: WorkoutDay
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                ForEach($day.items) { $item in
                    Section(item.name) {
                        Stepper("Подходы: \(item.sets)", value: $item.sets, in: 1...20)
                        TextField("Повторения / время", text: $item.reps)
                        TextField("Рекомендуемый вес", text: $item.weight)
                        Stepper("Отдых: \(item.restSeconds) сек", value: $item.restSeconds, in: 0...600, step: 5)
                        TextField("Инструкция", text: Binding(get: { item.instruction ?? "" }, set: { item.instruction = $0 }))
                    }
                }
            }
            .navigationTitle("План дня")
            .toolbar {
                Button("Сохранить") {
                    var updated = day
                    for index in updated.items.indices {
                        let seconds = updated.items[index].restSeconds
                        let previous = store.days.first { $0.id == day.id }?.items.first { $0.id == updated.items[index].id }
                        if seconds != previous?.restSeconds {
                            updated.items[index].rest = seconds == 0 ? "—" : "\(seconds) сек"
                        }
                    }
                    let existing = store.all(DayOverride.self).first { $0.day.id == day.id }
                    if store.write(DayOverride(id: existing?.id ?? UUID(), day: updated)) { dismiss() }
                }
            }
        }
    }
}

struct ActiveWorkout: View {
    let store: FitnessStore
    let workout: WorkoutSession
    @Environment(\.scenePhase) private var scenePhase
    @State private var kg = ""
    @State private var reps = ""
    @State private var editing: CompletedSet?
    @State private var finish = false
    @State private var audio: AVAudioPlayer?

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Text("День \(workout.day.id) · \(workout.day.kind)").font(.headline)
                if workout.restUntil != nil || workout.pausedRest != nil {
                    TimelineView(.periodic(from: .now, by: 1)) { timeline in
                        let seconds = Int(ceil(workout.remaining(at: timeline.date)))
                        VStack(spacing: 12) {
                            Text("Отдых")
                            Text(String(format: "%02d:%02d", seconds / 60, seconds % 60))
                                .font(.system(size: 56, weight: .bold, design: .monospaced))
                            HStack {
                                Button(workout.pausedRest == nil ? "Пауза" : "Продолжить") { toggleRest() }
                                Button("+20 сек") { extendRest() }
                                Button("Пропустить") { endRest(feedback: false) }
                            }.buttonStyle(.bordered)
                        }
                        .card()
                        .onChange(of: seconds, initial: true) { _, value in
                            if value == 0 && workout.pausedRest == nil { endRest(feedback: true) }
                        }
                    }
                } else if workout.day.items.indices.contains(workout.index) {
                    exercise(workout.day.items[workout.index])
                }
                Button("Завершить тренировку", role: .destructive) { finish = true }
            }.padding()
        }
        .confirmationDialog("Завершить тренировку?", isPresented: $finish) {
            Button("Завершить", role: .destructive) {
                var updated = workout
                updated.finished = .now
                updated.restUntil = nil
                updated.pausedRest = nil
                store.write(updated)
            }
        }
        .sheet(item: $editing) { SetEditor(store: store, set: $0) }
        .onChange(of: workout.index) { kg = ""; reps = "" }
        .onChange(of: store.settings.awake, initial: true) { UIApplication.shared.isIdleTimerDisabled = store.settings.awake }
        .onChange(of: scenePhase) {
            if scenePhase == .active, workout.restUntil != nil, workout.remaining(at: .now) == 0 { endRest(feedback: true) }
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private func exercise(_ item: ExercisePrescription) -> some View {
        let history = store.sets(for: workout, item: item.id)
        let details = store.plan.exercises.first { $0.id == item.exerciseID }
        return VStack(alignment: .leading, spacing: 12) {
            Text(item.block).foregroundStyle(.secondary)
            Text(item.name).font(.title.bold())
            if let media = details?.animation { ExerciseAnimation(file: media.filename).frame(height: 220).accessibilityHidden(true) }
            Text("Подход \(history.count + 1) из \(item.sets) · \(item.reps)").font(.headline)
            Text("Рекомендуемый вес: \(item.weight)")
            if let instruction = item.instruction { Text(instruction).foregroundStyle(.secondary) }
            TextField("Фактический вес, кг", text: $kg).keyboardType(.decimalPad).textFieldStyle(.roundedBorder)
            TextField(item.reps.contains("сек") || item.reps.contains("мин") ? "Фактическое время, сек" : "Фактические повторения", text: $reps).keyboardType(.numberPad).textFieldStyle(.roundedBorder)
            Button("Сохранить подход") {
                store.record(workout, kilograms: decimal(kg), repetitions: Int(reps))
            }
            .buttonStyle(.borderedProminent)
            .disabled(workout.paused || (kg.isEmpty && reps.isEmpty) || (!kg.isEmpty && (decimal(kg) ?? -1) < 0) || (!reps.isEmpty && (Int(reps) ?? -1) < 0))
            Button(workout.paused ? "Продолжить" : "Пауза") {
                var updated = workout
                updated.paused.toggle()
                store.write(updated)
            }
            ForEach(history) { set in Button(set.label) { editing = set } }
        }.card()
    }

    private func toggleRest() {
        var updated = workout
        if let remaining = updated.pausedRest {
            updated.restUntil = Date().addingTimeInterval(remaining)
            updated.pausedRest = nil
        } else {
            updated.pausedRest = updated.remaining(at: .now)
            updated.restUntil = nil
        }
        store.write(updated)
    }

    private func extendRest() {
        var updated = workout
        let remaining = updated.remaining(at: .now) + 20
        if updated.pausedRest != nil { updated.pausedRest = remaining }
        else { updated.restUntil = Date().addingTimeInterval(remaining) }
        store.write(updated)
    }

    private func endRest(feedback: Bool) {
        guard var updated = store.active, updated.id == workout.id,
              updated.restUntil != nil || updated.pausedRest != nil else { return }
        updated.restUntil = nil
        updated.pausedRest = nil
        if updated.index == updated.day.items.count { updated.finished = .now }
        guard store.write(updated), feedback else { return }
        if store.settings.vibration { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        if store.settings.sounds,
           let url = Bundle.main.url(forResource: "Rest", withExtension: "wav") {
            audio = try? AVAudioPlayer(contentsOf: url)
            audio?.play()
        }
    }
}

func decimal(_ text: String) -> Double? {
    guard let value = Double(text.replacingOccurrences(of: ",", with: ".")), value.isFinite else { return nil }
    return value
}

extension CompletedSet {
    var label: String {
        let weight = kilograms.map { $0.formatted() + " кг" } ?? "— кг"
        let reps = repetitions.map { "\($0) повт." } ?? "— повт."
        return "Подход \(number) · \(weight) · \(reps)"
    }
}

struct SetEditor: View {
    let store: FitnessStore
    @State var set: CompletedSet
    @State private var weight = ""
    @State private var repetitions = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                TextField("Вес, кг", text: $weight).keyboardType(.decimalPad)
                TextField("Повторения", text: $repetitions).keyboardType(.numberPad)
            }
            .navigationTitle("Подход \(set.number)")
            .toolbar {
                Button("Сохранить") {
                    set.kilograms = decimal(weight)
                    set.repetitions = Int(repetitions)
                    if store.write(set) { dismiss() }
                }.disabled((!weight.isEmpty && (decimal(weight) ?? -1) < 0) || (!repetitions.isEmpty && (Int(repetitions) ?? -1) < 0))
            }
            .onAppear {
                weight = set.kilograms.map { String($0) } ?? ""
                repetitions = set.repetitions.map { String($0) } ?? ""
            }
        }
    }
}

struct ExerciseAnimation: UIViewRepresentable {
    let file: String
    func makeUIView(context: Context) -> UIImageView {
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        view.clipsToBounds = true
        return view
    }
    func updateUIView(_ view: UIImageView, context: Context) {
        guard view.accessibilityIdentifier != file,
              let url = Bundle.main.url(forResource: file, withExtension: nil, subdirectory: "Media"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return }
        view.accessibilityIdentifier = file
        var frames: [UIImage] = []
        var duration = 0.0
        for index in 0..<CGImageSourceGetCount(source) {
            let options: [CFString: Any] = [kCGImageSourceThumbnailMaxPixelSize: 440, kCGImageSourceCreateThumbnailFromImageAlways: true]
            guard let frame = CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary) else { continue }
            let gif = (CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any])?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let delay = max(0.02, gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double ?? gif?[kCGImagePropertyGIFDelayTime] as? Double ?? 0.1)
            let repeats = max(1, Int((delay / 0.02).rounded()))
            frames.append(contentsOf: Array(repeating: UIImage(cgImage: frame), count: repeats))
            duration += Double(repeats) * 0.02
        }
        view.image = frames.count == 1 ? frames.first : UIImage.animatedImage(with: frames, duration: duration)
    }
}
