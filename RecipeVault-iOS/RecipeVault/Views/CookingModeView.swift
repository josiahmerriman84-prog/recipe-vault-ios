import SwiftUI
import UIKit

struct CookingModeView: View {
    let recipe: Recipe
    let multiplier: Double
    let measurementSystem: MeasurementSystem
    let cookIngredientsWithSteps: Bool

    @Environment(\.vaultTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var timerManager: CookingTimerManager

    @StateObject private var voiceController = CookingVoiceController()
    @State private var currentStepIndex = 0
    @State private var customTimerMinutes = 10

    private var steps: [String] {
        RecipeSectionCodec.decodeSections(recipe.instructions).flatMap(\.items).filter { !$0.isEmpty }
    }

    private var ingredientSections: [RecipeSection] {
        RecipeSectionCodec.decodeSections(recipe.ingredients)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if !timerManager.timers.isEmpty {
                    activeTimersStrip
                }

                if steps.isEmpty {
                    Spacer()
                    Text("No steps available for this recipe.")
                        .font(theme.typography.body(16))
                        .foregroundStyle(theme.textSecondary)
                    Spacer()
                } else {
                    stepCard
                }

                voiceControlBar
            }
            .padding(16)
            .background(theme.background.ignoresSafeArea())
            .navigationTitle(recipe.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Exit") {
                        voiceController.stopListening()
                        voiceController.stopSpeaking()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("5 min timer") { timerManager.startTimer(seconds: 300, label: "5 min") }
                        Button("10 min timer") { timerManager.startTimer(seconds: 600, label: "10 min") }
                        Button("15 min timer") { timerManager.startTimer(seconds: 900, label: "15 min") }
                        Button("30 min timer") { timerManager.startTimer(seconds: 1800, label: "30 min") }
                    } label: {
                        Label("Timer", systemImage: "timer")
                    }
                }
            }
            .onAppear {
                UIApplication.shared.isIdleTimerDisabled = true
                voiceController.onCommandRecognized = handleVoiceCommand
            }
            .onDisappear {
                UIApplication.shared.isIdleTimerDisabled = false
                voiceController.stopListening()
                voiceController.stopSpeaking()
            }
        }
    }

    private var activeTimersStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(timerManager.timers) { timer in
                    HStack(spacing: 8) {
                        Text(timer.label)
                            .font(theme.typography.metadata(11))
                        Text(CookingTimerManager.formatCountdown(timer.remainingSeconds))
                            .font(theme.typography.metadata(14))
                            .bold()
                        Button {
                            timerManager.pauseOrResumeTimer(id: timer.id)
                        } label: {
                            Image(systemName: timer.isRunning ? "pause.fill" : "play.fill")
                        }
                        Button {
                            timerManager.removeTimer(id: timer.id)
                        } label: {
                            Image(systemName: "xmark")
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(timer.isFinished ? Color.red.opacity(0.2) : theme.primaryContainer)
                    .foregroundStyle(theme.textPrimary)
                    .clipShape(Capsule())
                }
            }
        }
    }

    private var stepCard: some View {
        let clampedIdx = min(max(0, currentStepIndex), max(0, steps.count - 1))
        let stepText = steps[clampedIdx]

        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("STEP \(clampedIdx + 1) OF \(steps.count)")
                        .font(theme.typography.metadata(12))
                        .foregroundStyle(theme.primary)
                    Spacer()
                    Button {
                        voiceController.speak("Step \(clampedIdx + 1). \(stepText)")
                    } label: {
                        Label("Read Aloud", systemImage: "speaker.wave.2.fill")
                            .font(theme.typography.metadata(12))
                    }
                }

                Text(stepText)
                    .font(theme.typography.display(24))
                    .foregroundStyle(theme.textPrimary)

                if cookIngredientsWithSteps {
                    let stepIngs = CookingIngredientHelper.ingredientsForStep(
                        stepText: stepText,
                        stepIndex: clampedIdx,
                        encodedStepIngredients: recipe.stepIngredients,
                        sections: ingredientSections
                    )
                    if !stepIngs.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Ingredients for this step")
                                .font(theme.typography.metadata(11))
                                .foregroundStyle(theme.accent)
                            ForEach(stepIngs, id: \.self) { ing in
                                Text("• \(RecipeIngredientScaler.transformIngredientLine(ing, multiplier: multiplier, targetSystem: measurementSystem))")
                                    .font(theme.typography.body(14))
                                    .foregroundStyle(theme.textPrimary)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(theme.accentContainer)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.cardSurface)
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(theme.hairline, lineWidth: 1))
        }
    }

    private var voiceControlBar: some View {
        VStack(spacing: 10) {
            if !voiceController.lastTranscript.isEmpty {
                Text("\"\(voiceController.lastTranscript)\"")
                    .font(theme.typography.metadata(11))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
            }
            if let err = voiceController.permissionError {
                Text(err).font(.caption).foregroundStyle(.red)
            }

            HStack(spacing: 12) {
                Button {
                    if currentStepIndex > 0 { currentStepIndex -= 1 }
                } label: {
                    Image(systemName: "chevron.left")
                        .frame(width: 52, height: 52)
                        .background(theme.surface)
                        .clipShape(Circle())
                }
                .disabled(currentStepIndex <= 0)

                Button {
                    voiceController.toggleListening()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: voiceController.isListening ? "mic.fill" : "mic")
                        Text(voiceController.isListening ? "Listening..." : "Hands-Free Mic")
                            .font(theme.typography.body(15, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(voiceController.isListening ? theme.accent : theme.primary)
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
                }

                Button {
                    if currentStepIndex < steps.count - 1 { currentStepIndex += 1 }
                } label: {
                    Image(systemName: "chevron.right")
                        .frame(width: 52, height: 52)
                        .background(theme.surface)
                        .clipShape(Circle())
                }
                .disabled(currentStepIndex >= steps.count - 1)
            }
        }
    }

    private func handleVoiceCommand(_ command: CookingVoiceCommand) {
        switch command {
        case .nextStep:
            if currentStepIndex < steps.count - 1 {
                currentStepIndex += 1
                voiceController.speak("Step \(currentStepIndex + 1). \(steps[currentStepIndex])")
            } else {
                voiceController.speak("You are on the final step.")
            }
        case .previousStep:
            if currentStepIndex > 0 {
                currentStepIndex -= 1
                voiceController.speak("Step \(currentStepIndex + 1). \(steps[currentStepIndex])")
            }
        case .repeatCurrentStep:
            if steps.indices.contains(currentStepIndex) {
                voiceController.speak(steps[currentStepIndex])
            }
        case .goToStep(let num):
            let idx = num - 1
            if steps.indices.contains(idx) {
                currentStepIndex = idx
                voiceController.speak("Step \(num). \(steps[idx])")
            } else {
                voiceController.speak("There is no step \(num).")
            }
        case .readIngredients:
            let all = ingredientSections.flatMap(\.items).joined(separator: ", ")
            voiceController.speak(all.isEmpty ? "No ingredients listed." : "Ingredients: \(all)")
        case .queryIngredientAmount(let query):
            let match = CookingIngredientHelper.answerIngredientQuery(query, sections: ingredientSections)
            voiceController.speak(match.spokenAnswer)
        case .setTimer(let seconds, let label):
            timerManager.startTimer(seconds: seconds, label: label)
            voiceController.speak("Started a \(label) timer.")
        case .checkTimers:
            if let first = timerManager.timers.first {
                voiceController.speak("\(first.label) timer has \(VoiceCommandParser.formatFriendlyDuration(first.remainingSeconds)) left.")
            } else {
                voiceController.speak("You have no active timers.")
            }
        case .pauseOrStopTimers:
            timerManager.pauseAllTimers()
            voiceController.speak("Paused active timers.")
        case .resumeTimers:
            timerManager.resumeAllTimers()
            voiceController.speak("Resumed timers.")
        case .stopSpeaking:
            voiceController.stopSpeaking()
        case .help:
            voiceController.speak("Say next step, previous step, repeat, set a 10 minute timer, or how much flour do I need.")
        case .readInstructionSection:
            break
        }
    }
}
