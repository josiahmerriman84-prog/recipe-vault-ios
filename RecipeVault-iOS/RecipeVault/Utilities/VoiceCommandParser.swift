import Foundation

enum CookingVoiceCommand: Equatable {
    case nextStep
    case previousStep
    case repeatCurrentStep
    case goToStep(oneBasedStepNumber: Int)
    case readIngredients(sectionQuery: String?)
    case queryIngredientAmount(ingredientQuery: String)
    case readInstructionSection(sectionQuery: String)
    case setTimer(durationSeconds: Int, label: String)
    case checkTimers
    case pauseOrStopTimers
    case resumeTimers
    case stopSpeaking
    case help
}

enum VoiceCommandParser {
    private static let numberWords: [String: Int] = [
        "a": 1, "an": 1, "one": 1, "two": 2, "to": 2, "too": 2,
        "three": 3, "four": 4, "for": 4, "five": 5, "six": 6,
        "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11,
        "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15,
        "sixteen": 16, "seventeen": 17, "eighteen": 18, "nineteen": 19,
        "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60
    ]

    private static let stepNumberWords: [String: Int] = [
        "first": 1, "one": 1, "second": 2, "two": 2, "third": 3, "three": 3,
        "fourth": 4, "four": 4, "fifth": 5, "five": 5, "sixth": 6, "six": 6,
        "seventh": 7, "seven": 7, "eighth": 8, "eight": 8, "ninth": 9, "nine": 9,
        "tenth": 10, "ten": 10, "eleventh": 11, "eleven": 11, "twelfth": 12, "twelve": 12
    ]

    static func parse(_ rawTranscript: String) -> CookingVoiceCommand? {
        let cleaned = rawTranscript
            .lowercased()
            .replacingOccurrences(of: #"[^\w\s'-]"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }

        if ["stop", "stop talking", "quiet", "mute", "silence", "be quiet"].contains(cleaned) {
            return .stopSpeaking
        }

        if cleaned.contains("timer") || cleaned.contains("alarm") {
            if cleaned.contains("cancel") || cleaned.contains("clear") ||
                cleaned.contains("delete") || cleaned.contains("stop timer") ||
                cleaned.contains("pause timer") {
                return .pauseOrStopTimers
            }
            if cleaned.contains("resume") || cleaned.contains("restart timer") {
                return .resumeTimers
            }
            if cleaned.contains("how much") || cleaned.contains("time left") ||
                cleaned.contains("check") || cleaned.contains("status") {
                return .checkTimers
            }
            if let seconds = parseTimerDurationSeconds(cleaned), seconds > 0 {
                let label = formatFriendlyDuration(seconds)
                return .setTimer(durationSeconds: seconds, label: label)
            }
        }

        if cleaned.contains("time left") || cleaned.contains("minutes left") || cleaned.contains("seconds left") {
            return .checkTimers
        }

        if (cleaned.hasPrefix("set ") || cleaned.hasPrefix("start ") || cleaned.hasPrefix("countdown ")) &&
            (cleaned.contains("minute") || cleaned.contains("min") || cleaned.contains("second") || cleaned.contains("sec") || cleaned.contains("hour")) {
            if let seconds = parseTimerDurationSeconds(cleaned), seconds > 0 {
                return .setTimer(durationSeconds: seconds, label: formatFriendlyDuration(seconds))
            }
        }

        if cleaned.contains("help") || cleaned.contains("what can i say") || cleaned.contains("commands") {
            return .help
        }

        if let query = extractIngredientQuery(cleaned) {
            return .queryIngredientAmount(ingredientQuery: query)
        }

        if cleaned.contains("ingredient") {
            return .readIngredients(sectionQuery: nil)
        }

        if cleaned.contains("next") || cleaned.contains("forward") || cleaned == "continue" {
            return .nextStep
        }
        if cleaned.contains("previous") || cleaned.contains("back") || cleaned.contains("last step") {
            return .previousStep
        }
        if cleaned.contains("repeat") || cleaned.contains("again") || cleaned.contains("say that") {
            return .repeatCurrentStep
        }

        if let stepNum = parseStepNumber(cleaned) {
            return .goToStep(oneBasedStepNumber: stepNum)
        }

        return nil
    }

    private static func extractIngredientQuery(_ cleaned: String) -> String? {
        let prefixes = ["how much ", "how many ", "do i need ", "how much of "]
        for prefix in prefixes where cleaned.hasPrefix(prefix) {
            var rest = String(cleaned.dropFirst(prefix.count))
            for suffix in [" do i need", " does it take", " are there", " is there"] {
                rest = rest.replacingOccurrences(of: suffix, with: "")
            }
            let trimmed = rest.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return nil
    }

    private static func parseStepNumber(_ cleaned: String) -> Int? {
        let tokens = cleaned.split(separator: " ").map(String.init)
        guard tokens.contains("step") || cleaned.hasPrefix("go to ") else { return nil }
        for token in tokens {
            if let num = Int(token), num > 0 { return num }
            if let num = stepNumberWords[token] { return num }
        }
        return nil
    }

    static func parseTimerDurationSeconds(_ text: String) -> Int? {
        let tokens = text.split(separator: " ").map(String.init)
        var totalSeconds = 0
        for (idx, token) in tokens.enumerated() {
            if let val = Int(token) ?? numberWords[token] {
                let next = idx + 1 < tokens.count ? tokens[idx + 1] : ""
                if next.hasPrefix("hour") || next == "hr" || next == "hrs" {
                    totalSeconds += val * 3600
                } else if next.hasPrefix("min") {
                    totalSeconds += val * 60
                } else if next.hasPrefix("sec") {
                    totalSeconds += val
                }
            }
        }
        return totalSeconds > 0 ? totalSeconds : nil
    }

    static func formatFriendlyDuration(_ seconds: Int) -> String {
        if seconds >= 3600 {
            let hrs = seconds / 3600
            let mins = (seconds % 3600) / 60
            return mins > 0 ? "\(hrs) hr \(mins) min" : "\(hrs) hr"
        } else if seconds >= 60 {
            let mins = seconds / 60
            let secs = seconds % 60
            return secs > 0 ? "\(mins) min \(secs) sec" : "\(mins) min"
        } else {
            return "\(seconds) sec"
        }
    }
}
