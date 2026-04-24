import SwiftUI
import Speech
import AVFoundation

// MARK: - Scan View (Main Test Flow)

@MainActor
class ScanViewModel: ObservableObject {
    @Published var currentTestIndex: Int = 0
    @Published var currentPhaseIndex: Int = 0
    @Published var isAllComplete: Bool = false
    @Published var isListening: Bool = false
    @Published var lastHeardText: String = ""
    @Published var speechGranted: Bool = false
    @Published var currentEye: TestingEye = .none
    var results = TestResults()
    
    private var speechRecognizer: SFSpeechRecognizer?
    private var audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    
    var currentTest: EyeTest { allTests[min(currentTestIndex, allTests.count - 1)] }
    var currentPhase: EyeTestPhase { currentTest.phases[min(currentPhaseIndex, currentTest.phases.count - 1)] }
    
    func requestSpeechPermission() {
        // 1. Request Speech Recognition
        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            // 2. Request Microphone Access
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                Task { @MainActor [weak self] in
                    self?.speechGranted = (status == .authorized) && granted
                }
            }
        }
    }
    
    func startListening() {
        guard speechGranted else { return }
        stopListening()
        
        speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
        
        let audioSession = AVAudioSession.sharedInstance()
        try? audioSession.setCategory(.record, mode: .measurement, options: .duckOthers)
        try? audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        
        recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        guard let recognitionRequest else { return }
        recognitionRequest.shouldReportPartialResults = true
        
        recognitionTask = speechRecognizer?.recognitionTask(with: recognitionRequest) { [weak self] result, error in
            guard let self = self, let result = result else { return }
            let text = result.bestTranscription.formattedString.lowercased()
            
            Task { @MainActor [weak self] in
                self?.lastHeardText = text
                self?.checkSpeechResult(text)
            }
        }
        
        let inputNode = audioEngine.inputNode
        let inputFormat = inputNode.outputFormat(forBus: 0)
        
        // --- SIMULATOR / HARDWARE SAFETY BYPASS ---
        // If sample rate is 0 (Simulator bug), we fallback to a mock "Listening" state
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            #if targetEnvironment(simulator)
            isListening = true
            lastHeardText = "Simulator Mode: Use manual buttons"
            #else
            print("ERROR: Invalid audio format")
            #endif
            return
        }
        
        inputNode.removeTap(onBus: 0) // Clean up any old taps
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { [weak self] buffer, _ in
            self?.recognitionRequest?.append(buffer)
        }
        
        audioEngine.prepare()
        do {
            try audioEngine.start()
            isListening = true
        } catch {
            print("ERROR: Could not start audio engine: \(error)")
            #if targetEnvironment(simulator)
            isListening = true // Mock as listening anyway
            #endif
        }
    }
    
    func stopListening() {
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        recognitionRequest = nil
        recognitionTask = nil
        isListening = false
    }
    
    private func checkSpeechResult(_ text: String) {
        let expected = currentPhase.expect.lowercased()
        let cleanText = text.replacingOccurrences(of: " ", with: "")
        
        if cleanText.contains(expected) || text.contains(expected) ||
           text.contains("skip") || text.contains("can't read") {
            advancePhase()
        }
    }
    
    func advancePhase() {
        stopListening()
        
        if currentPhaseIndex < currentTest.phases.count - 1 {
            currentPhaseIndex += 1
        } else {
            // Record result for this test
            switch currentTestIndex {
            case 0: 
                if currentEye == .right { results.acuityLevelsOD = currentPhaseIndex + 1 }
                else { results.acuityLevelsOS = currentPhaseIndex + 1 }
                results.acuityLevelsReached = currentPhaseIndex + 1
            case 1: results.contrastLevelsReached = currentPhaseIndex + 1
            case 2: results.nearLevelsReached = currentPhaseIndex + 1
            case 3: results.amslerGrade = "Normal"
            default: break
            }
            
            if currentTestIndex < allTests.count - 1 {
                currentTestIndex += 1
                currentPhaseIndex = 0
            } else {
                isAllComplete = true
            }
        }
    }
    
    func restartAll() {
        stopListening()
        currentTestIndex = 0
        currentPhaseIndex = 0
        isAllComplete = false
        lastHeardText = ""
        results = TestResults()
    }
}

// MARK: - Scan View

struct ScanView: View {
    @StateObject private var viewModel = ScanViewModel()
    @StateObject private var cameraManager = CameraManager()
    @Environment(\.dismiss) var dismiss
    
    var currentTest: EyeTest { viewModel.currentTest }
    var isPerfect: Bool {
        let d = cameraManager.distanceCm
        return d > 0 && abs(d - currentTest.targetDistanceCm) <= currentTest.toleranceCm
    }
    
    var body: some View {
        ZStack {
            Color(hex: "0a1628").ignoresSafeArea()
            
            if viewModel.isAllComplete {
                AllCompleteView(results: viewModel.results, onRetake: viewModel.restartAll)
            } else if viewModel.currentEye == .none {
                EyeSelectionOverlay(onSelect: { eye in
                    viewModel.currentEye = eye
                })
            } else {
                VStack(spacing: 0) {
                    // Progress bar header
                    ScanHeaderBar(
                        currentTestIndex: viewModel.currentTestIndex,
                        currentPhaseIndex: viewModel.currentPhaseIndex,
                        totalTests: allTests.count,
                        totalPhases: currentTest.phases.count
                    )
                    
                    ScrollView {
                        VStack(spacing: 16) {
                            // Camera tracker
                            WebcamTrackerView(
                                cameraManager: cameraManager,
                                targetDistance: currentTest.targetDistanceCm,
                                tolerance: currentTest.toleranceCm
                            )
                            .frame(height: 260)
                            .padding(.horizontal, 16)
                            
                            // Test chart area
                            if !isPerfect {
                                DistanceLockView(
                                    currentDistance: cameraManager.distanceCm,
                                    targetDistance: currentTest.targetDistanceCm
                                )
                                .padding(.horizontal, 16)
                            } else if currentTest.id == "AMSLER" {
                                VStack(spacing: 20) {
                                    AmslerGridView(cameraManager: cameraManager)
                                        .padding(.top, 20)
                                    
                                    HStack(spacing: 12) {
                                        Button(action: { 
                                            viewModel.results.amslerGrade = "Wavy/Distorted"
                                            viewModel.advancePhase() 
                                        }) {
                                            Label("Lines are Wavy", systemImage: "waveform")
                                                .font(.system(size: 15, weight: .semibold))
                                                .frame(maxWidth: .infinity)
                                                .padding(.vertical, 14)
                                                .foregroundStyle(.orange)
                                                .background(.orange.opacity(0.1))
                                                .clipShape(RoundedRectangle(cornerRadius: 14))
                                        }
                                        
                                        Button(action: { 
                                            viewModel.results.amslerGrade = "Normal"
                                            viewModel.results.gazeStabilityScore = cameraManager.gazeStabilityScore
                                            viewModel.advancePhase() 
                                        }) {
                                            Label("Grid is Normal", systemImage: "checkmark")
                                                .font(.system(size: 15, weight: .bold))
                                                .frame(maxWidth: .infinity)
                                                .padding(.vertical, 14)
                                                .foregroundStyle(.black)
                                                .background(.orange)
                                                .clipShape(RoundedRectangle(cornerRadius: 14))
                                        }
                                    }
                                }
                                .padding(.horizontal, 16)
                            } else {
                                TestChartView(
                                    viewModel: viewModel,
                                    currentTest: currentTest,
                                    isPerfect: isPerfect
                                )
                                .padding(.horizontal, 16)
                            }
                        }
                        .padding(.bottom, 40)
                    }
                }
            }
        }
        .navigationBarHidden(true)
        .onAppear {
            viewModel.requestSpeechPermission()
        }
    }
}

// MARK: - Eye Selection
struct EyeSelectionOverlay: View {
    let onSelect: (TestingEye) -> Void
    
    var body: some View {
        VStack(spacing: 30) {
            VStack(spacing: 12) {
                ZStack {
                    Circle().fill(.cyan.opacity(0.1)).frame(width: 80, height: 80)
                    Image(systemName: "eye.trianglebadge.exclamationmark")
                        .font(.system(size: 30))
                        .foregroundStyle(.cyan)
                }
                Text("Select Testing Eye")
                    .font(.system(size: 24, weight: .black))
                    .foregroundStyle(.white)
                Text("Clinical standard: We test each eye independently for maximum accuracy.")
                    .font(.subheadline)
                    .foregroundStyle(.gray)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }
            
            HStack(spacing: 20) {
                SelectionCard(title: "Right Eye", subtitle: "Ocular Dexter (OD)", icon: "r.circle.fill", color: .cyan) {
                    onSelect(.right)
                }
                SelectionCard(title: "Left Eye", subtitle: "Ocular Sinister (OS)", icon: "l.circle.fill", color: .purple) {
                    onSelect(.left)
                }
            }
            .padding(.horizontal, 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: "0a1628"))
    }
}

struct SelectionCard: View {
    let title: String
    let subtitle: String
    let icon: String
    let color: Color
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.system(size: 32))
                    .foregroundStyle(color)
                VStack(spacing: 4) {
                    Text(title)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                    Text(subtitle)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.gray)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 30)
            .background(GlassCard())
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(color.opacity(0.3), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Sub Views

struct ScanHeaderBar: View {
    let currentTestIndex: Int
    let currentPhaseIndex: Int
    let totalTests: Int
    let totalPhases: Int
    
    var progress: Double {
        let testProgress = Double(currentTestIndex) / Double(totalTests)
        let phaseProgress = Double(currentPhaseIndex) / Double(totalPhases) / Double(totalTests)
        return testProgress + phaseProgress
    }
    
    var body: some View {
        VStack(spacing: 8) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "eye.fill")
                        .font(.caption)
                        .foregroundStyle(.cyan)
                    Text("Vision AI")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                }
                Spacer()
                Text("Test \(currentTestIndex + 1) of \(totalTests)")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.gray)
            }
            
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(.white.opacity(0.1))
                    RoundedRectangle(cornerRadius: 2)
                        .fill(LinearGradient(colors: [.cyan, Color(hex: "3b82f6")], startPoint: .leading, endPoint: .trailing))
                        .frame(width: geo.size.width * progress)
                        .animation(.spring(duration: 0.5), value: progress)
                }
            }
            .frame(height: 4)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.black.opacity(0.3))
    }
}

struct DistanceLockView: View {
    let currentDistance: Double
    let targetDistance: Double
    var isTooClose: Bool { currentDistance > 0 && currentDistance < targetDistance }
    
    var body: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle()
                    .fill(.orange.opacity(0.1))
                    .frame(width: 80, height: 80)
                Circle()
                    .strokeBorder(.orange.opacity(0.4), lineWidth: 2)
                    .frame(width: 80, height: 80)
                Image(systemName: isTooClose ? "arrow.down.circle" : "arrow.up.circle")
                    .font(.system(size: 36))
                    .foregroundStyle(.orange)
            }
            
            VStack(spacing: 8) {
                Text("Distance Lock Engaged")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                Text(isTooClose ? "Move further back from screen" : "Move closer to the screen")
                    .font(.body)
                    .foregroundStyle(.gray)
                    .multilineTextAlignment(.center)
                
                HStack(spacing: 20) {
                    VStack {
                        Text(currentDistance > 0 ? "\(Int(currentDistance))cm" : "--")
                            .font(.system(size: 28, weight: .black, design: .monospaced))
                            .foregroundStyle(.white)
                        Text("Current")
                            .font(.caption)
                            .foregroundStyle(.gray)
                    }
                    Text("→")
                        .foregroundStyle(.gray)
                    VStack {
                        Text("\(Int(targetDistance))cm")
                            .font(.system(size: 28, weight: .black, design: .monospaced))
                            .foregroundStyle(.cyan)
                        Text("Target")
                            .font(.caption)
                            .foregroundStyle(.cyan)
                    }
                }
                .padding(20)
                .background(GlassCard())
                .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(GlassCard())
    }
}

struct TestChartView: View {
    @ObservedObject var viewModel: ScanViewModel
    let currentTest: EyeTest
    let isPerfect: Bool
    
    var accentColor: Color {
        switch currentTest.accentColor {
        case "cyan": return .cyan
        case "purple": return .purple
        case "emerald": return Color(hex: "10b981")
        default: return .cyan
        }
    }
    
    // Contrast opacity levels
    var contrastOpacity: Double {
        guard currentTest.id == "CONTRAST" else { return 1.0 }
        let levels = [0.9, 0.45, 0.18, 0.06]
        return levels[min(viewModel.currentPhaseIndex, levels.count - 1)]
    }
    
    var fontSize: CGFloat {
        switch currentTest.id {
        case "ACUITY":
            let sizes: [CGFloat] = [100, 72, 48, 36]
            return sizes[min(viewModel.currentPhaseIndex, sizes.count - 1)]
        case "CONTRAST": return 80
        case "NEAR_VISION":
            let sizes: [CGFloat] = [22, 17, 14]
            return sizes[min(viewModel.currentPhaseIndex, sizes.count - 1)]
        default: return 60
        }
    }
    
    var body: some View {
        VStack(spacing: 20) {
            // Test name pill
            HStack {
                Text(currentTest.title.uppercased())
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(accentColor)
                    .tracking(2)
                Spacer()
                Text("Phase \(viewModel.currentPhaseIndex + 1)/\(currentTest.phases.count)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.gray)
            }
            
            // Instruction
            Text(currentTest.id == "NEAR_VISION" ? "Read the text aloud" : "Cover your LEFT eye and say what you see")
                .font(.subheadline)
                .foregroundStyle(.gray)
                .multilineTextAlignment(.center)
            
            // The test display
            VStack {
                Text(viewModel.currentPhase.display)
                    .font(.system(size: fontSize, weight: .black, design: currentTest.id == "NEAR_VISION" ? .default : .serif))
                    .foregroundStyle(.white.opacity(contrastOpacity))
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .minimumScaleFactor(0.5)
                    .padding(.vertical, 20)
            }
            .frame(maxWidth: .infinity, minHeight: 160)
            
            // Manual buttons
            HStack(spacing: 12) {
                Button(action: { viewModel.advancePhase() }) {
                    Label("Failed", systemImage: "xmark")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .foregroundStyle(.red.opacity(0.9))
                        .background(.red.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.red.opacity(0.3), lineWidth: 1))
                }
                
                Button(action: { viewModel.advancePhase() }) {
                    Label("Passed", systemImage: "checkmark")
                        .font(.system(size: 15, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .foregroundStyle(.black)
                        .background(accentColor)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .shadow(color: accentColor.opacity(0.4), radius: 10, y: 4)
                }
            }
            
            // Divider with "OR VOICE"
            HStack {
                Rectangle().fill(.white.opacity(0.1)).frame(height: 1)
                Text("OR")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.gray)
                    .padding(.horizontal, 8)
                Rectangle().fill(.white.opacity(0.1)).frame(height: 1)
            }
            
            // Voice button
            if !viewModel.isListening {
                Button(action: { viewModel.startListening() }) {
                    Label("Tap to Read with Voice", systemImage: "mic.fill")
                        .font(.system(size: 15, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .foregroundStyle(.cyan)
                        .background(.cyan.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14)
                                .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6]))
                                .foregroundStyle(.cyan.opacity(0.5))
                        )
                }
            } else {
                HStack(spacing: 10) {
                    // Pulsing mic
                    ZStack {
                        Circle().fill(.cyan.opacity(0.2)).frame(width: 36, height: 36)
                        Circle().fill(.cyan.opacity(0.1)).frame(width: 36, height: 36)
                            .scaleEffect(1.4)
                            .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: viewModel.isListening)
                        Image(systemName: "mic.fill")
                            .foregroundStyle(.cyan)
                            .font(.system(size: 16))
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Listening...")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.cyan)
                        if !viewModel.lastHeardText.isEmpty {
                            Text("Heard: \"\(viewModel.lastHeardText)\"")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.gray)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }
                    Spacer()
                    Button(action: { viewModel.stopListening() }) {
                        Image(systemName: "stop.fill")
                            .foregroundStyle(.red)
                    }
                }
                .padding(14)
                .background(GlassCard())
            }
        }
        .padding(20)
        .background(GlassCard())
    }
}

struct AllCompleteView: View {
    let results: TestResults
    let onRetake: () -> Void
    @State private var navigateToReport = false
    
    var body: some View {
        VStack(spacing: 28) {
            Spacer()
            
            ZStack {
                Circle()
                    .fill(Color(hex: "10b981").opacity(0.15))
                    .frame(width: 110, height: 110)
                Circle()
                    .strokeBorder(Color(hex: "10b981").opacity(0.4), lineWidth: 2)
                    .frame(width: 110, height: 110)
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 50))
                    .foregroundStyle(Color(hex: "10b981"))
            }
            
            VStack(spacing: 8) {
                Text("Assessment Complete!")
                    .font(.system(size: 28, weight: .black))
                    .foregroundStyle(.white)
                Text("All 3 tests finished. Vision AI is ready to generate your clinical report.")
                    .font(.body)
                    .foregroundStyle(.gray)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
            }
            
            Spacer()
            
            VStack(spacing: 12) {
                NavigationLink(value: AppRoute.report(results)) {
                    Text("Generate AI Report")
                        .font(.system(size: 17, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                        .foregroundStyle(.black)
                        .background(
                            LinearGradient(colors: [.cyan, Color(hex: "3b82f6")], startPoint: .leading, endPoint: .trailing)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .shadow(color: .cyan.opacity(0.4), radius: 20, y: 8)
                }
                .buttonStyle(.plain)
                
                Button(action: onRetake) {
                    Label("Retake Tests", systemImage: "arrow.counterclockwise")
                        .font(.system(size: 15, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .foregroundStyle(.white)
                        .background(.white.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 40)
        }
    }
}
