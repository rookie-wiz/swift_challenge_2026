// ============================================================
// WORKOUT TRACKER - Swift Student Challenge
// Full app: Gallery, Timeline, Dynamic Weekly Chart, All Fixes
// Compatible with iOS 16+ and Swift Playgrounds
// ============================================================

import SwiftUI
import Combine
import PhotosUI

// ============================================================
// MARK: - Exercise.swift
// ============================================================

struct Exercise: Identifiable, Codable {
    var id = UUID()
    var name: String
    var sets: Int
    var reps: Int
    var restSeconds: Int
    var iconName: String
    
    init(name: String, sets: Int, reps: Int, restSeconds: Int = 60, iconName: String = "figure.walk") {
        self.name = name
        self.sets = sets
        self.reps = reps
        self.restSeconds = restSeconds
        self.iconName = iconName
    }
}

// ============================================================
// MARK: - Workout.swift
// ============================================================

enum Difficulty: String, Codable, CaseIterable {
    case beginner = "Beginner"
    case intermediate = "Intermediate"
    case advanced = "Advanced"
    
    var color: Color {
        switch self {
        case .beginner: return .green
        case .intermediate: return .orange
        case .advanced: return .red
        }
    }
    
    var icon: String {
        switch self {
        case .beginner: return "1.circle.fill"
        case .intermediate: return "2.circle.fill"
        case .advanced: return "3.circle.fill"
        }
    }
}

struct Workout: Identifiable, Codable {
    var id = UUID()
    var title: String
    var description: String
    var durationMinutes: Int
    var difficulty: Difficulty
    var exercises: [Exercise]
    var iconName: String
    var colorHex: String
    
    var accentColor: Color {
        Color(hex: colorHex) ?? .blue
    }
}

// ============================================================
// MARK: - ProgressPhoto.swift
// Model for a single body transformation photo entry
// ============================================================

struct ProgressPhoto: Identifiable, Codable {
    var id = UUID()
    var fileName: String       // saved filename in documents directory
    var date: Date             // when photo was taken
    var workoutTitle: String   // which workout was just completed
    var note: String           // optional user note
    
    var dateString: String {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f.string(from: date)
    }
    
    var monthYearString: String {
        let f = DateFormatter()
        f.dateFormat = "MMMM yyyy"
        return f.string(from: date)
    }
}

// ============================================================
// MARK: - PhotoStorageManager
// Saves/loads photos using FileManager documents directory
// ============================================================

final class PhotoStorageManager: @unchecked Sendable {
    static let shared = PhotoStorageManager()
    
    private var documentsURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
    
    func saveImage(_ image: UIImage) -> String? {
        let fileName = UUID().uuidString + ".jpg"
        let fileURL = documentsURL.appendingPathComponent(fileName)
        guard let data = image.jpegData(compressionQuality: 0.8) else { return nil }
        do {
            try data.write(to: fileURL)
            return fileName
        } catch {
            print("Error saving image: \(error)")
            return nil
        }
    }
    
    func loadImage(fileName: String) -> UIImage? {
        let fileURL = documentsURL.appendingPathComponent(fileName)
        return UIImage(contentsOfFile: fileURL.path)
    }
    
    func deleteImage(fileName: String) {
        let fileURL = documentsURL.appendingPathComponent(fileName)
        try? FileManager.default.removeItem(at: fileURL)
    }
}

// ============================================================
// MARK: - Color Hex Extension
// ============================================================

extension Color {
    init?(hex: String) {
        let h = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        var rgb: UInt64 = 0
        guard Scanner(string: h).scanHexInt64(&rgb) else { return nil }
        self.init(
            red:   Double((rgb & 0xFF0000) >> 16) / 255,
            green: Double((rgb & 0x00FF00) >> 8)  / 255,
            blue:  Double( rgb & 0x0000FF)         / 255
        )
    }
}

// ============================================================
// MARK: - WorkoutViewModel.swift
// ============================================================

@MainActor
class WorkoutViewModel: ObservableObject {
    
    // MARK: Workout Data
    @Published var workouts: [Workout] = []
    @Published var completedWorkoutIDs: [UUID] = []
    @Published var currentStreak: Int = 0
    @Published var totalCompleted: Int = 0
    @Published var weeklyGoal: Int = 5
    @Published var weeklyCompleted: Int = 0
    
    // MARK: Active Workout State
    @Published var activeWorkout: Workout? = nil
    @Published var currentExerciseIndex: Int = 0
    @Published var currentSet: Int = 1
    @Published var isResting: Bool = false
    @Published var restTimeRemaining: Int = 0
    @Published var workoutFinished: Bool = false
    
    // MARK: Gallery
    @Published var progressPhotos: [ProgressPhoto] = []
    
    private var restTimer: Timer? = nil
    
    // MARK: AppStorage — persists across launches, all start at 0
    @AppStorage("totalCompletedCount") private var storedTotalCompleted: Int = 0
    @AppStorage("currentStreak")       private var storedStreak: Int = 0
    @AppStorage("weeklyCompleted")     private var storedWeeklyCompleted: Int = 0
    @AppStorage("weeklyData")          private var storedWeeklyData: String = "0,0,0,0,0,0,0"
    @AppStorage("lastWeekReset")       private var lastWeekReset: String = ""
    @AppStorage("progressPhotosData")  private var storedPhotosData: String = ""
    
    init() {
        loadMockData()
        totalCompleted  = storedTotalCompleted
        currentStreak   = storedStreak
        weeklyCompleted = storedWeeklyCompleted
        resetWeeklyDataIfNeeded()
        loadProgressPhotos()
    }
    
    // MARK: - Mock Workout Data
    func loadMockData() {
        workouts = [
            Workout(
                title: "Morning Power",
                description: "Kickstart your day with this energizing full-body routine.",
                durationMinutes: 30, difficulty: .beginner,
                exercises: [
                    Exercise(name: "Jumping Jacks",     sets: 3, reps: 20, restSeconds: 30, iconName: "figure.jumprope"),
                    Exercise(name: "Push-Ups",           sets: 3, reps: 12, restSeconds: 45, iconName: "figure.strengthtraining.traditional"),
                    Exercise(name: "Bodyweight Squats",  sets: 3, reps: 15, restSeconds: 45, iconName: "figure.squat"),
                    Exercise(name: "Plank Hold",         sets: 3, reps: 1,  restSeconds: 60, iconName: "figure.core.training")
                ],
                iconName: "sunrise.fill", colorHex: "#FF6B35"),
            
            Workout(
                title: "Core Blast",
                description: "Strengthen your core with targeted ab exercises.",
                durationMinutes: 20, difficulty: .intermediate,
                exercises: [
                    Exercise(name: "Crunches",          sets: 4, reps: 20, restSeconds: 30, iconName: "figure.core.training"),
                    Exercise(name: "Leg Raises",        sets: 3, reps: 15, restSeconds: 45, iconName: "figure.pilates"),
                    Exercise(name: "Russian Twists",    sets: 3, reps: 20, restSeconds: 30, iconName: "figure.mixed.cardio"),
                    Exercise(name: "Mountain Climbers", sets: 3, reps: 30, restSeconds: 45, iconName: "figure.run")
                ],
                iconName: "flame.fill", colorHex: "#E63946"),
            
            Workout(
                title: "Upper Body Strength",
                description: "Build upper body muscle with compound movements.",
                durationMinutes: 45, difficulty: .intermediate,
                exercises: [
                    Exercise(name: "Push-Ups",         sets: 4, reps: 15, restSeconds: 60, iconName: "figure.strengthtraining.traditional"),
                    Exercise(name: "Pike Push-Ups",    sets: 3, reps: 10, restSeconds: 60, iconName: "figure.gymnastics"),
                    Exercise(name: "Diamond Push-Ups", sets: 3, reps: 10, restSeconds: 60, iconName: "figure.strengthtraining.functional"),
                    Exercise(name: "Tricep Dips",      sets: 3, reps: 12, restSeconds: 45, iconName: "figure.wrestling")
                ],
                iconName: "dumbbell.fill", colorHex: "#4361EE"),
            
            Workout(
                title: "HIIT Cardio",
                description: "High intensity intervals to torch calories.",
                durationMinutes: 25, difficulty: .advanced,
                exercises: [
                    Exercise(name: "Burpees",         sets: 5, reps: 10, restSeconds: 20, iconName: "figure.highintensity.intervaltraining"),
                    Exercise(name: "Jump Squats",     sets: 4, reps: 15, restSeconds: 20, iconName: "figure.jumprope"),
                    Exercise(name: "Sprint in Place", sets: 4, reps: 30, restSeconds: 15, iconName: "figure.run"),
                    Exercise(name: "Box Jumps",       sets: 4, reps: 12, restSeconds: 30, iconName: "figure.step.training")
                ],
                iconName: "bolt.fill", colorHex: "#7209B7"),
            
            Workout(
                title: "Leg Day",
                description: "Don't skip leg day! Comprehensive lower body workout.",
                durationMinutes: 40, difficulty: .advanced,
                exercises: [
                    Exercise(name: "Squats",        sets: 4, reps: 20, restSeconds: 60, iconName: "figure.squat"),
                    Exercise(name: "Lunges",        sets: 3, reps: 16, restSeconds: 45, iconName: "figure.walk"),
                    Exercise(name: "Glute Bridges", sets: 4, reps: 20, restSeconds: 45, iconName: "figure.pilates"),
                    Exercise(name: "Calf Raises",   sets: 3, reps: 25, restSeconds: 30, iconName: "figure.walk.motion")
                ],
                iconName: "figure.walk.circle.fill", colorHex: "#2DC653")
        ]
    }
    
    // MARK: - Computed Helpers
    var todaysWorkout: Workout? { workouts.first }
    
    var weeklyProgress: Double {
        min(Double(weeklyCompleted) / Double(weeklyGoal), 1.0)
    }
    
    // Parse stored comma-separated string into [Double] for the bar chart
    var weeklyChartData: [Double] {
        storedWeeklyData.split(separator: ",").compactMap { Double($0) }
    }
    
    // MARK: - Auto Weekly Reset (runs every app launch)
    private func resetWeeklyDataIfNeeded() {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        var components = Calendar.current.dateComponents([.yearForWeekOfYear, .weekOfYear], from: Date())
        components.weekday = 2 // Monday
        guard let thisMonday = Calendar.current.date(from: components) else { return }
        let thisMondayStr = formatter.string(from: thisMonday)
        if lastWeekReset != thisMondayStr {
            // New week — reset chart and weekly count
            storedWeeklyData      = "0,0,0,0,0,0,0"
            storedWeeklyCompleted = 0
            weeklyCompleted       = 0
            lastWeekReset         = thisMondayStr
        }
    }
    
    // Mark today's bar as completed (called after finishing a workout)
    private func markTodayComplete() {
        var data = weeklyChartData
        guard data.count == 7 else { return }
        let weekday = Calendar.current.component(.weekday, from: Date())
        let index = (weekday + 5) % 7  // Convert: Sun=1...Sat=7 → Mon=0...Sun=6
        data[index] = min(data[index] + 1, 1) // Cap at 1 per day
        storedWeeklyData = data.map { String($0) }.joined(separator: ",")
    }
    
    // MARK: - Workout Flow
    func startWorkout(_ workout: Workout) {
        activeWorkout = workout
        currentExerciseIndex = 0
        currentSet = 1
        isResting = false
        workoutFinished = false
        stopRestTimer()
    }
    
    var currentExercise: Exercise? {
        guard let w = activeWorkout, currentExerciseIndex < w.exercises.count else { return nil }
        return w.exercises[currentExerciseIndex]
    }
    
    func completeSet() {
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        guard let exercise = currentExercise else { return }
        if currentSet < exercise.sets {
            currentSet += 1
            startRest(seconds: exercise.restSeconds)
        } else {
            moveToNextExercise()
        }
    }
    
    func skipExercise() {
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        moveToNextExercise()
    }
    
    private func moveToNextExercise() {
        stopRestTimer()
        guard let w = activeWorkout else { return }
        if currentExerciseIndex + 1 < w.exercises.count {
            currentExerciseIndex += 1
            currentSet = 1
            isResting = false
        } else {
            finishWorkout()
        }
    }
    
    func startRest(seconds: Int) {
        isResting = true
        restTimeRemaining = seconds
        restTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            Task { @MainActor in
                if self.restTimeRemaining > 0 {
                    self.restTimeRemaining -= 1
                } else {
                    self.stopRestTimer()
                    let generator = UINotificationFeedbackGenerator()
                    generator.notificationOccurred(.success)
                }
            }
        }
    }
    
    func stopRestTimer() {
        restTimer?.invalidate()
        restTimer = nil
        isResting = false
    }
    
    func skipRest() { stopRestTimer() }
    
    private func finishWorkout() {
        stopRestTimer()
        workoutFinished = true
        totalCompleted  += 1
        weeklyCompleted  = min(weeklyCompleted + 1, weeklyGoal)
        currentStreak   += 1
        // Persist all updated stats
        storedTotalCompleted  = totalCompleted
        storedWeeklyCompleted = weeklyCompleted
        storedStreak          = currentStreak
        markTodayComplete()
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        if let id = activeWorkout?.id { completedWorkoutIDs.append(id) }
    }
    
    func endWorkout() {
        stopRestTimer()
        activeWorkout   = nil
        workoutFinished = false
    }
    
    // MARK: - Progress Photo Management
    
    func addProgressPhoto(image: UIImage, workoutTitle: String, note: String = "") {
        guard let fileName = PhotoStorageManager.shared.saveImage(image) else { return }
        let photo = ProgressPhoto(fileName: fileName, date: Date(), workoutTitle: workoutTitle, note: note)
        progressPhotos.insert(photo, at: 0) // newest first
        saveProgressPhotos()
    }
    
    func deleteProgressPhoto(_ photo: ProgressPhoto) {
        let fileName = photo.fileName
        progressPhotos.removeAll { $0.id == photo.id }
        saveProgressPhotos()
        // Delete file synchronously — FileManager is safe to call here
        PhotoStorageManager.shared.deleteImage(fileName: fileName)
    }
    
    private func saveProgressPhotos() {
        if let data = try? JSONEncoder().encode(progressPhotos),
           let str = String(data: data, encoding: .utf8) {
            storedPhotosData = str
        }
    }
    
    private func loadProgressPhotos() {
        guard !storedPhotosData.isEmpty,
              let data = storedPhotosData.data(using: .utf8),
              let photos = try? JSONDecoder().decode([ProgressPhoto].self, from: data)
        else { return }
        progressPhotos = photos
    }
    
    // Group photos by "Month Year" string, sorted newest month first
    var photosGroupedByMonth: [(key: String, value: [ProgressPhoto])] {
        let grouped = Dictionary(grouping: progressPhotos) { $0.monthYearString }
        return grouped.sorted { a, b in
            let fmt = DateFormatter(); fmt.dateFormat = "MMMM yyyy"
            let dA = fmt.date(from: a.key) ?? .distantPast
            let dB = fmt.date(from: b.key) ?? .distantPast
            return dA > dB
        }
    }
}

// ============================================================
// MARK: - ContentView.swift
// Root TabView — 4 tabs including Journey gallery
// ============================================================

struct ContentView: View {
    @StateObject private var viewModel = WorkoutViewModel()
    
    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("Home",     systemImage: "house.fill") }
            
            WorkoutListView()
                .tabItem { Label("Workouts", systemImage: "list.bullet.rectangle.fill") }
            
            JourneyView()
                .tabItem { Label("Journey",  systemImage: "photo.stack.fill") }
            
            ProgressView()
                .tabItem { Label("Progress", systemImage: "chart.bar.fill") }
        }
        .environmentObject(viewModel)
        .tint(.blue)
    }
}

// ============================================================
// MARK: - HomeView.swift
// ============================================================

struct HomeView: View {
    @EnvironmentObject var viewModel: WorkoutViewModel
    @State private var showActiveWorkout = false
    @State private var animateProgress = false
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    
                    WeeklyProgressCard(
                        progress: viewModel.weeklyProgress,
                        completed: viewModel.weeklyCompleted,
                        goal: viewModel.weeklyGoal,
                        animate: $animateProgress
                    )
                    .padding(.horizontal)
                    
                    HStack(spacing: 16) {
                        StatCard(value: "\(viewModel.totalCompleted)", label: "Total Done",  icon: "checkmark.seal.fill", color: .blue)
                        StatCard(value: "\(viewModel.currentStreak)",  label: "Day Streak", icon: "flame.fill",           color: .orange)
                    }
                    .padding(.horizontal)
                    
                    if let w = viewModel.todaysWorkout {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Today's Workout").font(.headline).padding(.horizontal)
                            TodayWorkoutCard(workout: w) {
                                viewModel.startWorkout(w)
                                showActiveWorkout = true
                            }
                            .padding(.horizontal)
                        }
                    }
                    
                    Button {
                        if let w = viewModel.workouts.first {
                            viewModel.startWorkout(w)
                            showActiveWorkout = true
                        }
                    } label: {
                        HStack {
                            Image(systemName: "play.fill")
                            Text("Quick Start").fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.blue)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 8)
                }
                .padding(.top, 16)
            }
            .navigationTitle("Home")
            .onAppear {
                withAnimation(.easeOut(duration: 1.0).delay(0.3)) { animateProgress = true }
            }
            .fullScreenCover(isPresented: $showActiveWorkout) {
                ActiveWorkoutView().environmentObject(viewModel)
            }
        }
    }
}

// MARK: - Weekly Progress Card
struct WeeklyProgressCard: View {
    var progress: Double; var completed: Int; var goal: Int
    @Binding var animate: Bool
    
    var body: some View {
        RoundedRectangle(cornerRadius: 20)
            .fill(LinearGradient(colors: [.blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(height: 140)
            .overlay {
                HStack {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Weekly Goal").font(.headline).foregroundStyle(.white.opacity(0.9))
                        Text("\(completed) of \(goal) workouts").font(.title2.bold()).foregroundStyle(.white)
                        Text("Keep it up! 💪").font(.subheadline).foregroundStyle(.white.opacity(0.8))
                    }
                    Spacer()
                    ZStack {
                        Circle().stroke(Color.white.opacity(0.3), lineWidth: 10)
                        Circle()
                            .trim(from: 0, to: animate ? progress : 0)
                            .stroke(Color.white, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .animation(.easeOut(duration: 1.0), value: animate)
                        Text("\(Int(progress * 100))%")
                            .font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                    }
                    .frame(width: 80, height: 80)
                }
                .padding(24)
            }
    }
}

struct StatCard: View {
    var value: String; var label: String; var icon: String; var color: Color
    var body: some View {
        RoundedRectangle(cornerRadius: 16)
            .fill(Color(.secondarySystemBackground))
            .frame(height: 90)
            .overlay {
                HStack {
                    Image(systemName: icon).font(.title2).foregroundStyle(color)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(value).font(.title2.bold())
                        Text(label).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding().frame(maxWidth: .infinity, alignment: .leading)
            }
    }
}

struct TodayWorkoutCard: View {
    var workout: Workout; var onStart: () -> Void
    var body: some View {
        RoundedRectangle(cornerRadius: 20)
            .fill(Color(.secondarySystemBackground))
            .overlay {
                HStack(spacing: 16) {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(workout.accentColor.opacity(0.15))
                        .frame(width: 56, height: 56)
                        .overlay { Image(systemName: workout.iconName).font(.title2).foregroundStyle(workout.accentColor) }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(workout.title).font(.headline)
                        HStack {
                            Image(systemName: "clock").font(.caption)
                            Text("\(workout.durationMinutes) min").font(.caption)
                            Text("·").font(.caption).foregroundStyle(.secondary)
                            Text(workout.difficulty.rawValue).font(.caption).foregroundStyle(workout.difficulty.color)
                        }
                        .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(action: onStart) {
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 36)).foregroundStyle(workout.accentColor)
                    }
                }
                .padding(16)
            }
            .frame(height: 90)
    }
}

// ============================================================
// MARK: - WorkoutListView.swift
// ============================================================

struct WorkoutListView: View {
    @EnvironmentObject var viewModel: WorkoutViewModel
    @State private var searchText = ""
    
    var filteredWorkouts: [Workout] {
        searchText.isEmpty ? viewModel.workouts :
        viewModel.workouts.filter {
            $0.title.localizedCaseInsensitiveContains(searchText) ||
            $0.difficulty.rawValue.localizedCaseInsensitiveContains(searchText)
        }
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 16) {
                    ForEach(filteredWorkouts) { workout in
                        NavigationLink {
                            WorkoutDetailView(workout: workout).environmentObject(viewModel)
                        } label: {
                            WorkoutRowCard(workout: workout)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding()
            }
            .navigationTitle("Workouts")
            .searchable(text: $searchText, prompt: "Search workouts")
        }
    }
}

struct WorkoutRowCard: View {
    var workout: Workout
    var body: some View {
        RoundedRectangle(cornerRadius: 20)
            .fill(Color(.secondarySystemBackground))
            .overlay {
                HStack(spacing: 16) {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(LinearGradient(colors: [workout.accentColor, workout.accentColor.opacity(0.6)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 64, height: 64)
                        .overlay { Image(systemName: workout.iconName).font(.title2).foregroundStyle(.white) }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(workout.title).font(.headline).foregroundStyle(.primary)
                        Text(workout.description).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        HStack(spacing: 12) {
                            Label("\(workout.durationMinutes) min",    systemImage: "clock.fill")
                            Label("\(workout.exercises.count) exercises", systemImage: "list.number")
                        }
                        .font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack {
                        Image(systemName: workout.difficulty.icon).foregroundStyle(workout.difficulty.color)
                        Text(workout.difficulty.rawValue)
                            .font(.system(size: 9, weight: .semibold)).foregroundStyle(workout.difficulty.color)
                    }
                    .padding(.trailing, 4)
                }
                .padding(16)
            }
            .frame(height: 100)
    }
}

// ============================================================
// MARK: - WorkoutDetailView.swift
// ============================================================

struct WorkoutDetailView: View {
    @EnvironmentObject var viewModel: WorkoutViewModel
    var workout: Workout
    @State private var showActiveWorkout = false
    @State private var appeared = false
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                
                RoundedRectangle(cornerRadius: 24)
                    .fill(LinearGradient(colors: [workout.accentColor, workout.accentColor.opacity(0.6)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(height: 200)
                    .overlay {
                        VStack(spacing: 12) {
                            Image(systemName: workout.iconName).font(.system(size: 50)).foregroundStyle(.white)
                            Text(workout.title).font(.title2.bold()).foregroundStyle(.white)
                        }
                    }
                    .padding(.horizontal)
                    .scaleEffect(appeared ? 1 : 0.9)
                    .opacity(appeared ? 1 : 0)
                    .animation(.spring(response: 0.5, dampingFraction: 0.7), value: appeared)
                
                HStack(spacing: 0) {
                    InfoChip(icon: "clock.fill",      label: "\(workout.durationMinutes) min", color: .blue)
                    Divider().frame(height: 30)
                    InfoChip(icon: workout.difficulty.icon, label: workout.difficulty.rawValue, color: workout.difficulty.color)
                    Divider().frame(height: 30)
                    InfoChip(icon: "figure.run",      label: "\(workout.exercises.count) exercises", color: .purple)
                }
                .padding(.horizontal)
                
                VStack(alignment: .leading, spacing: 8) {
                    Text("About").font(.headline)
                    Text(workout.description).font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(.horizontal)
                
                VStack(alignment: .leading, spacing: 12) {
                    Text("Exercises").font(.headline).padding(.horizontal)
                    ForEach(Array(workout.exercises.enumerated()), id: \.element.id) { index, exercise in
                        ExerciseRow(exercise: exercise, index: index + 1)
                            .padding(.horizontal)
                            .offset(x: appeared ? 0 : 60)
                            .opacity(appeared ? 1 : 0)
                            .animation(.spring(response: 0.5, dampingFraction: 0.8).delay(Double(index) * 0.1), value: appeared)
                    }
                }
                
                Button {
                    viewModel.startWorkout(workout)
                    showActiveWorkout = true
                } label: {
                    HStack {
                        Image(systemName: "play.fill")
                        Text("Start Workout").fontWeight(.bold)
                    }
                    .frame(maxWidth: .infinity).padding(18)
                    .background(workout.accentColor).foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                }
                .padding(.horizontal).padding(.bottom, 24)
            }
            .padding(.top, 8)
        }
        .navigationTitle(workout.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { withAnimation { appeared = true } }
        .fullScreenCover(isPresented: $showActiveWorkout) {
            ActiveWorkoutView().environmentObject(viewModel)
        }
    }
}

struct InfoChip: View {
    var icon: String; var label: String; var color: Color
    var body: some View {
        HStack { Spacer()
            VStack(spacing: 4) {
                Image(systemName: icon).foregroundStyle(color)
                Text(label).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            }
            Spacer()
        }
    }
}

struct ExerciseRow: View {
    var exercise: Exercise; var index: Int
    var body: some View {
        RoundedRectangle(cornerRadius: 14)
            .fill(Color(.tertiarySystemBackground))
            .overlay {
                HStack(spacing: 14) {
                    ZStack {
                        Circle().fill(Color.blue.opacity(0.15)).frame(width: 36, height: 36)
                        Text("\(index)").font(.system(size: 14, weight: .bold)).foregroundStyle(.blue)
                    }
                    Image(systemName: exercise.iconName).foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(exercise.name).font(.subheadline.weight(.semibold))
                        Text("\(exercise.sets) sets × \(exercise.reps) reps").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Image(systemName: "timer").font(.caption).foregroundStyle(.secondary)
                        Text("\(exercise.restSeconds)s").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .padding(12)
            }
            .frame(height: 64)
    }
}

// ============================================================
// MARK: - ActiveWorkoutView.swift
// ============================================================

struct ActiveWorkoutView: View {
    @EnvironmentObject var viewModel: WorkoutViewModel
    @Environment(\.dismiss) var dismiss
    @State private var showExitAlert = false
    @State private var pulseRest = false
    
    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            
            if viewModel.workoutFinished {
                WorkoutCompletionView(workoutTitle: viewModel.activeWorkout?.title ?? "Workout") {
                    viewModel.endWorkout()
                    dismiss()
                }
                .transition(.scale.combined(with: .opacity))
                
            } else if let exercise = viewModel.currentExercise, let workout = viewModel.activeWorkout {
                VStack(spacing: 0) {
                    
                    // Header
                    HStack {
                        Button { showExitAlert = true } label: {
                            Image(systemName: "xmark.circle.fill").font(.title2).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(workout.title).font(.headline)
                        Spacer()
                        Text("\(viewModel.currentExerciseIndex + 1)/\(workout.exercises.count)")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .padding()
                    
                    // Progress bar
                    GeometryReader { geo in
                        RoundedRectangle(cornerRadius: 2).fill(Color(.systemGray5))
                            .overlay(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 2).fill(workout.accentColor)
                                    .frame(width: geo.size.width * (Double(viewModel.currentExerciseIndex) / Double(workout.exercises.count)))
                                    .animation(.easeInOut, value: viewModel.currentExerciseIndex)
                            }
                    }
                    .frame(height: 4).padding(.horizontal)
                    
                    if viewModel.isResting {
                        RestView(timeRemaining: viewModel.restTimeRemaining,
                                 restTotal: exercise.restSeconds,
                                 accentColor: workout.accentColor) { viewModel.skipRest() }
                            .transition(.opacity)
                    } else {
                        VStack(spacing: 24) {
                            Spacer()
                            ZStack {
                                Circle().fill(workout.accentColor.opacity(0.1)).frame(width: 140, height: 140)
                                Image(systemName: exercise.iconName).font(.system(size: 60)).foregroundStyle(workout.accentColor)
                            }
                            .scaleEffect(pulseRest ? 1.05 : 1.0)
                            .animation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true), value: pulseRest)
                            
                            Text(exercise.name).font(.system(size: 32, weight: .bold)).multilineTextAlignment(.center)
                            Text("Set \(viewModel.currentSet) of \(exercise.sets)").font(.title3).foregroundStyle(.secondary)
                            
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.2.circlepath")
                                Text("\(exercise.reps) reps").fontWeight(.semibold)
                            }
                            .font(.title2)
                            .padding(.horizontal, 24).padding(.vertical, 10)
                            .background(workout.accentColor.opacity(0.1)).clipShape(Capsule())
                            
                            Spacer()
                            
                            VStack(spacing: 14) {
                                Button {
                                    withAnimation(.spring(response: 0.4)) { viewModel.completeSet() }
                                } label: {
                                    HStack {
                                        Image(systemName: "checkmark.circle.fill")
                                        Text("Complete Set").fontWeight(.bold)
                                    }
                                    .frame(maxWidth: .infinity).padding(18)
                                    .background(workout.accentColor).foregroundStyle(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 18))
                                }
                                Button { withAnimation { viewModel.skipExercise() } } label: {
                                    Text("Skip Exercise").fontWeight(.medium).foregroundStyle(.secondary)
                                }
                            }
                            .padding(.horizontal, 24).padding(.bottom, 32)
                        }
                        .transition(.asymmetric(
                            insertion: .move(edge: .trailing).combined(with: .opacity),
                            removal:   .move(edge: .leading).combined(with: .opacity)
                        ))
                    }
                }
                .onAppear { pulseRest = true }
            }
        }
        .alert("Exit Workout?", isPresented: $showExitAlert) {
            Button("Exit", role: .destructive) { viewModel.endWorkout(); dismiss() }
            Button("Continue", role: .cancel) {}
        } message: { Text("Your progress will not be saved.") }
    }
}

// MARK: - Rest View
struct RestView: View {
    var timeRemaining: Int
    var restTotal: Int
    var accentColor: Color
    var onSkip: () -> Void
    
    private var progress: Double { 1.0 - (Double(timeRemaining) / Double(max(restTotal, 1))) }
    
    var body: some View {
        VStack(spacing: 32) {
            Spacer()
            Text("Rest Time").font(.title2.bold())
            ZStack {
                Circle().stroke(accentColor.opacity(0.15), lineWidth: 16).frame(width: 180, height: 180)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(accentColor, style: StrokeStyle(lineWidth: 16, lineCap: .round))
                    .rotationEffect(.degrees(-90)).frame(width: 180, height: 180)
                    .animation(.linear(duration: 1), value: timeRemaining)
                VStack(spacing: 4) {
                    Text("\(timeRemaining)").font(.system(size: 52, weight: .bold, design: .rounded))
                    Text("seconds").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            Text("Get ready for the next set!").font(.subheadline).foregroundStyle(.secondary)
            Spacer()
            Button(action: onSkip) {
                Text("Skip Rest").fontWeight(.semibold).foregroundStyle(accentColor)
                    .padding(.horizontal, 32).padding(.vertical, 12)
                    .overlay { RoundedRectangle(cornerRadius: 12).stroke(accentColor, lineWidth: 2) }
            }
            .padding(.bottom, 40)
        }
    }
}

// ============================================================
// MARK: - WorkoutCompletionView
// Trophy screen + option to add progress photo right after workout
// ============================================================

struct WorkoutCompletionView: View {
    @EnvironmentObject var viewModel: WorkoutViewModel
    var workoutTitle: String
    var onDone: () -> Void
    
    @State private var appeared = false
    @State private var selectedPhoto: PhotosPickerItem? = nil
    @State private var noteText = ""
    @State private var photoAdded = false
    
    var body: some View {
        VStack(spacing: 28) {
            Spacer()
            
            // Trophy animation
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [.yellow, .orange], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 140, height: 140)
                    .shadow(color: .orange.opacity(0.4), radius: 20)
                Image(systemName: "trophy.fill").font(.system(size: 60)).foregroundStyle(.white)
            }
            .scaleEffect(appeared ? 1 : 0.3)
            .opacity(appeared ? 1 : 0)
            .animation(.spring(response: 0.6, dampingFraction: 0.6).delay(0.1), value: appeared)
            
            VStack(spacing: 8) {
                Text("Workout Complete!").font(.system(size: 30, weight: .bold))
                Text("Amazing work! 💪").font(.subheadline).foregroundStyle(.secondary)
            }
            .offset(y: appeared ? 0 : 30).opacity(appeared ? 1 : 0)
            .animation(.easeOut(duration: 0.5).delay(0.3), value: appeared)
            
            // Photo section
            VStack(spacing: 12) {
                if photoAdded {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        Text("Progress photo saved!").font(.subheadline).foregroundStyle(.green)
                    }
                    .padding(12)
                    .background(Color.green.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                } else {
                    // Optional note
                    TextField("Add a note (optional)", text: $noteText)
                        .textFieldStyle(.roundedBorder)
                        .padding(.horizontal, 32)
                    
                    // Photo picker
                    PhotosPicker(selection: $selectedPhoto, matching: .images) {
                        HStack {
                            Image(systemName: "camera.fill")
                            Text("Add Progress Photo").fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity).padding(16)
                        .background(Color.blue.opacity(0.1)).foregroundStyle(.blue)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .overlay { RoundedRectangle(cornerRadius: 16).stroke(Color.blue.opacity(0.3), lineWidth: 1) }
                    }
                    .padding(.horizontal, 32)
                    .onChange(of: selectedPhoto) { newItem in
                        guard let newItem = newItem else { return }
                        Task { @MainActor in
                            if let data = try? await newItem.loadTransferable(type: Data.self),
                               let image = UIImage(data: data) {
                                viewModel.addProgressPhoto(image: image, workoutTitle: workoutTitle, note: noteText)
                                withAnimation { photoAdded = true }
                            }
                        }
                    }
                }
            }
            .offset(y: appeared ? 0 : 20).opacity(appeared ? 1 : 0)
            .animation(.easeOut(duration: 0.5).delay(0.5), value: appeared)
            
            Spacer()
            
            Button(action: onDone) {
                Text("Done").fontWeight(.bold)
                    .frame(maxWidth: .infinity).padding(18)
                    .background(Color.green).foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
            }
            .padding(.horizontal, 32).padding(.bottom, 40)
            .offset(y: appeared ? 0 : 30).opacity(appeared ? 1 : 0)
            .animation(.easeOut(duration: 0.5).delay(0.6), value: appeared)
        }
        .onAppear { appeared = true }
    }
}

// ============================================================
// MARK: - JourneyView.swift
// Body transformation gallery — Timeline sorted by Month
// ============================================================

struct JourneyView: View {
    @EnvironmentObject var viewModel: WorkoutViewModel
    @State private var selectedPhoto: PhotosPickerItem? = nil
    @State private var selectedPhotoForDetail: ProgressPhoto? = nil
    @State private var noteText = ""
    @State private var showNoteSheet = false
    @State private var pendingImage: UIImage? = nil
    
    var body: some View {
        NavigationStack {
            Group {
                if viewModel.progressPhotos.isEmpty {
                    emptyState
                } else {
                    timelineList
                }
            }
            .navigationTitle("My Journey")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    PhotosPicker(selection: $selectedPhoto, matching: .images) {
                        Image(systemName: "plus.circle.fill").font(.title3).foregroundStyle(.blue)
                    }
                }
            }
            .onChange(of: selectedPhoto) { newItem in
                guard let newItem = newItem else { return }
                Task { @MainActor in
                    if let data = try? await newItem.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        pendingImage = image
                        selectedPhoto = nil
                        showNoteSheet = true
                    }
                }
            }
            .sheet(isPresented: $showNoteSheet) {
                AddPhotoNoteSheet(note: $noteText) {
                    if let img = pendingImage {
                        viewModel.addProgressPhoto(image: img, workoutTitle: "Manual Entry", note: noteText)
                        noteText = ""
                        pendingImage = nil
                    }
                }
            }
            .sheet(item: $selectedPhotoForDetail) { photo in
                PhotoDetailView(photo: photo) {
                    viewModel.deleteProgressPhoto(photo)
                    selectedPhotoForDetail = nil
                }
            }
        }
    }
    
    // MARK: Empty State
    private var emptyState: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "figure.walk.motion")
                .font(.system(size: 64)).foregroundStyle(.secondary)
            VStack(spacing: 8) {
                Text("No Photos Yet").font(.title2.bold())
                Text("Complete a workout and add your\nfirst progress photo to start\nyour transformation journey.")
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            PhotosPicker(selection: $selectedPhoto, matching: .images) {
                HStack {
                    Image(systemName: "plus.circle.fill")
                    Text("Add First Photo").fontWeight(.semibold)
                }
                .padding(.horizontal, 32).padding(.vertical, 14)
                .background(Color.blue).foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 16))
            }
            Spacer()
        }
        .padding()
    }
    
    // MARK: Timeline List grouped by Month
    private var timelineList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(viewModel.photosGroupedByMonth, id: \.key) { monthKey, photos in
                    
                    // Month header
                    HStack {
                        Text(monthKey).font(.headline.bold())
                        Spacer()
                        Text("\(photos.count) photo\(photos.count == 1 ? "" : "s")")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal)
                    .padding(.top, 24).padding(.bottom, 12)
                    
                    // Timeline entries
                    ForEach(photos) { photo in
                        TimelinePhotoRow(photo: photo) {
                            selectedPhotoForDetail = photo
                        } onDelete: {
                            withAnimation { viewModel.deleteProgressPhoto(photo) }
                        }
                        .padding(.horizontal)
                        .padding(.bottom, 16)
                    }
                }
            }
            .padding(.bottom, 32)
        }
    }
}

// MARK: - Timeline Photo Row
struct TimelinePhotoRow: View {
    var photo: ProgressPhoto
    var onTap: () -> Void
    var onDelete: () -> Void
    
    @State private var loadedImage: UIImage? = nil
    
    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            
            // Timeline dot + line
            VStack(spacing: 0) {
                Circle().fill(Color.blue).frame(width: 12, height: 12).padding(.top, 6)
                Rectangle().fill(Color.blue.opacity(0.2)).frame(width: 2)
            }
            
            // Photo card
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.secondarySystemBackground))
                .overlay {
                    VStack(alignment: .leading, spacing: 0) {
                        
                        // Thumbnail
                        Group {
                            if let img = loadedImage {
                                Image(uiImage: img).resizable().scaledToFill()
                            } else {
                                ZStack {
                                    Color(.systemGray5)
                                    Image(systemName: "photo").font(.largeTitle).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .frame(height: 180).clipped()
                        .clipShape(UnevenRoundedRectangle(
                            topLeadingRadius: 16, bottomLeadingRadius: 0,
                            bottomTrailingRadius: 0, topTrailingRadius: 16))
                        
                        // Info row
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(photo.workoutTitle).font(.subheadline.bold())
                                    Text(photo.dateString).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button(role: .destructive) { onDelete() } label: {
                                    Image(systemName: "trash").font(.caption).foregroundStyle(.red.opacity(0.7))
                                }
                            }
                            if !photo.note.isEmpty {
                                Text(photo.note).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                            }
                        }
                        .padding(12)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .onTapGesture { onTap() }
        }
        .onAppear {
            DispatchQueue.global(qos: .userInitiated).async {
                let img = PhotoStorageManager.shared.loadImage(fileName: photo.fileName)
                DispatchQueue.main.async { loadedImage = img }
            }
        }
    }
}

// MARK: - Add Photo Note Sheet
struct AddPhotoNoteSheet: View {
    @Binding var note: String
    var onSave: () -> Void
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Image(systemName: "note.text").font(.system(size: 48)).foregroundStyle(.blue)
                Text("Add a Note").font(.title2.bold())
                Text("Optionally describe how you feel\nor what you want to remember.")
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                TextField("e.g. Feeling stronger today!", text: $note, axis: .vertical)
                    .textFieldStyle(.roundedBorder).lineLimit(3).padding(.horizontal)
                Spacer()
            }
            .padding(.top, 32)
            .navigationTitle("Progress Photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { onSave(); dismiss() }.fontWeight(.semibold)
                }
            }
        }
    }
}

// MARK: - Photo Detail View (full screen)
struct PhotoDetailView: View {
    var photo: ProgressPhoto
    var onDelete: () -> Void
    @Environment(\.dismiss) var dismiss
    @State private var loadedImage: UIImage? = nil
    @State private var showDeleteAlert = false
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    if let img = loadedImage {
                        Image(uiImage: img).resizable().scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 16)).padding(.horizontal)
                    } else {
                        RoundedRectangle(cornerRadius: 16).fill(Color(.systemGray5)).frame(height: 300)
                            .overlay { ProgressView() }.padding(.horizontal)
                    }
                    
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Image(systemName: "dumbbell.fill").foregroundStyle(.blue)
                            Text(photo.workoutTitle).font(.headline)
                        }
                        HStack {
                            Image(systemName: "calendar").foregroundStyle(.secondary)
                            Text(photo.dateString).font(.subheadline).foregroundStyle(.secondary)
                        }
                        if !photo.note.isEmpty {
                            Divider()
                            Text(photo.note).font(.body)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .padding(.horizontal)
                }
                .padding(.top, 8)
            }
            .navigationTitle("Progress Photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .destructiveAction) {
                    Button { showDeleteAlert = true } label: {
                        Image(systemName: "trash").foregroundStyle(.red)
                    }
                }
            }
            .alert("Delete Photo?", isPresented: $showDeleteAlert) {
                Button("Delete", role: .destructive) { onDelete(); dismiss() }
                Button("Cancel", role: .cancel) {}
            } message: { Text("This cannot be undone.") }
        }
        .onAppear {
            DispatchQueue.global(qos: .userInitiated).async {
                let img = PhotoStorageManager.shared.loadImage(fileName: photo.fileName)
                DispatchQueue.main.async { loadedImage = img }
            }
        }
    }
}

// ============================================================
// MARK: - ProgressView.swift
// ============================================================

struct ProgressView: View {
    @EnvironmentObject var viewModel: WorkoutViewModel
    @State private var barAnimate = false
    let weekDays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    
                    // Summary cards
                    HStack(spacing: 14) {
                        BigStatCard(value: "\(viewModel.totalCompleted)", label: "Total\nWorkouts",
                                    icon: "figure.run.circle.fill", gradient: [.blue, .cyan])
                        BigStatCard(value: "\(viewModel.currentStreak)🔥", label: "Day\nStreak",
                                    icon: "flame.circle.fill", gradient: [.orange, .red])
                    }
                    .padding(.horizontal)
                    
                    // Dynamic weekly bar chart
                    VStack(alignment: .leading, spacing: 16) {
                        Text("This Week").font(.headline).padding(.horizontal)
                        RoundedRectangle(cornerRadius: 20)
                            .fill(Color(.secondarySystemBackground))
                            .overlay {
                                HStack(alignment: .bottom, spacing: 12) {
                                    ForEach(Array(zip(weekDays, viewModel.weeklyChartData)), id: \.0) { day, value in
                                        VStack(spacing: 6) {
                                            RoundedRectangle(cornerRadius: 6)
                                                .fill(value > 0 ? Color.blue : Color(.systemGray5))
                                                .frame(width: 32, height: barAnimate ? max(CGFloat(value * 80), 4) : 4)
                                                .animation(
                                                    .spring(response: 0.6, dampingFraction: 0.7)
                                                    .delay(weekDays.firstIndex(of: day).map { Double($0) * 0.08 } ?? 0),
                                                    value: barAnimate
                                                )
                                            Text(day).font(.caption2).foregroundStyle(.secondary)
                                        }
                                    }
                                }
                                .frame(height: 100, alignment: .bottom)
                                .padding(16)
                            }
                            .frame(height: 160).padding(.horizontal)
                    }
                    
                    // Weekly goal progress bar
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Weekly Goal").font(.headline).padding(.horizontal)
                        RoundedRectangle(cornerRadius: 20)
                            .fill(Color(.secondarySystemBackground))
                            .overlay {
                                VStack(alignment: .leading, spacing: 12) {
                                    HStack {
                                        Text("\(viewModel.weeklyCompleted) of \(viewModel.weeklyGoal) workouts")
                                            .font(.subheadline.weight(.semibold))
                                        Spacer()
                                        Text("\(Int(viewModel.weeklyProgress * 100))%")
                                            .font(.subheadline).foregroundStyle(.blue)
                                    }
                                    GeometryReader { geo in
                                        RoundedRectangle(cornerRadius: 6).fill(Color(.systemGray5))
                                            .overlay(alignment: .leading) {
                                                RoundedRectangle(cornerRadius: 6)
                                                    .fill(LinearGradient(colors: [.blue, .purple],
                                                                         startPoint: .leading, endPoint: .trailing))
                                                    .frame(width: barAnimate ? geo.size.width * viewModel.weeklyProgress : 0)
                                                    .animation(.spring(response: 0.8, dampingFraction: 0.7).delay(0.2), value: barAnimate)
                                            }
                                    }
                                    .frame(height: 12)
                                }
                                .padding(20)
                            }
                            .frame(height: 100).padding(.horizontal)
                    }
                    
                    // Achievements (includes photo milestone)
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Achievements").font(.headline).padding(.horizontal)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 14) {
                                AchievementBadge(icon: "flame.fill",       label: "On Fire",    unlocked: viewModel.currentStreak >= 3,        color: .orange)
                                AchievementBadge(icon: "star.fill",        label: "First Step", unlocked: viewModel.totalCompleted >= 1,       color: .yellow)
                                AchievementBadge(icon: "bolt.fill",        label: "Power 5",    unlocked: viewModel.totalCompleted >= 5,       color: .purple)
                                AchievementBadge(icon: "crown.fill",       label: "Champion",   unlocked: viewModel.totalCompleted >= 10,      color: .blue)
                                AchievementBadge(icon: "photo.stack.fill", label: "Documenter", unlocked: viewModel.progressPhotos.count >= 3, color: .pink)
                            }
                            .padding(.horizontal)
                        }
                    }
                    
                    Spacer(minLength: 24)
                }
                .padding(.top, 8)
            }
            .navigationTitle("Progress")
            .onAppear { withAnimation { barAnimate = true } }
        }
    }
}

struct BigStatCard: View {
    var value: String; var label: String; var icon: String; var gradient: [Color]
    var body: some View {
        RoundedRectangle(cornerRadius: 20)
            .fill(LinearGradient(colors: gradient, startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(height: 120)
            .overlay {
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: icon).font(.title2).foregroundStyle(.white.opacity(0.8))
                    Spacer()
                    Text(value).font(.system(size: 28, weight: .bold)).foregroundStyle(.white)
                    Text(label).font(.caption).foregroundStyle(.white.opacity(0.8)).multilineTextAlignment(.leading)
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            }
    }
}

struct AchievementBadge: View {
    var icon: String; var label: String; var unlocked: Bool; var color: Color
    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle().fill(unlocked ? color.opacity(0.15) : Color(.systemGray5)).frame(width: 64, height: 64)
                Image(systemName: icon).font(.title2).foregroundStyle(unlocked ? color : Color(.systemGray3))
            }
            Text(label).font(.caption.weight(.medium)).foregroundStyle(unlocked ? .primary : .secondary)
        }
    }
}

// ============================================================
// MARK: - App Entry Point
// ============================================================

@main
struct WorkoutTrackerApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

