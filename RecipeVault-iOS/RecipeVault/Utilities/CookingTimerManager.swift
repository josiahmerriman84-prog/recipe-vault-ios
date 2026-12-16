import AudioToolbox
import AVFoundation
import Foundation
import UserNotifications

struct CookingTimerItem: Identifiable, Hashable {
    let id: String = UUID().uuidString
    var label: String
    var totalSeconds: Int
    var remainingSeconds: Int
    var isRunning: Bool = true
    var isFinished: Bool = false
}

@MainActor
final class CookingTimerManager: ObservableObject {
    static let shared = CookingTimerManager()

    @Published var timers: [CookingTimerItem] = []
    @Published var isAlarmRinging: Bool = false
    @Published var ringingTimerLabel: String? = nil

    private var tickTask: Task<Void, Never>?
    private var alarmLoopTask: Task<Void, Never>?

    private init() {
        startTicker()
    }

    func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func startTimer(seconds: Int, label: String) {
        guard seconds > 0 else { return }
        let timer = CookingTimerItem(label: label, totalSeconds: seconds, remainingSeconds: seconds, isRunning: true)
        timers.append(timer)
        scheduleLocalNotification(id: timer.id, label: label, afterSeconds: seconds)
    }

    func pauseOrResumeTimer(id: String) {
        guard let idx = timers.firstIndex(where: { $0.id == id }) else { return }
        timers[idx].isRunning.toggle()
        if !timers[idx].isRunning {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
        } else if timers[idx].remainingSeconds > 0 {
            scheduleLocalNotification(id: id, label: timers[idx].label, afterSeconds: timers[idx].remainingSeconds)
        }
    }

    func pauseAllTimers() {
        for idx in timers.indices {
            timers[idx].isRunning = false
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [timers[idx].id])
        }
    }

    func resumeAllTimers() {
        for idx in timers.indices where !timers[idx].isFinished && timers[idx].remainingSeconds > 0 {
            timers[idx].isRunning = true
            scheduleLocalNotification(id: timers[idx].id, label: timers[idx].label, afterSeconds: timers[idx].remainingSeconds)
        }
    }

    func removeTimer(id: String) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
        timers.removeAll { $0.id == id }
    }

    func stopAlarm() {
        isAlarmRinging = false
        ringingTimerLabel = nil
        alarmLoopTask?.cancel()
        alarmLoopTask = nil
    }

    func snoozeAlarm(minutes: Int = 2) {
        let label = ringingTimerLabel ?? "Kitchen"
        stopAlarm()
        startTimer(seconds: minutes * 60, label: label)
    }

    private func startTicker() {
        tickTask?.cancel()
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self else { return }
                self.tickOneSecond()
            }
        }
    }

    private func tickOneSecond() {
        for idx in timers.indices {
            guard timers[idx].isRunning && !timers[idx].isFinished else { continue }
            if timers[idx].remainingSeconds > 1 {
                timers[idx].remainingSeconds -= 1
            } else {
                timers[idx].remainingSeconds = 0
                timers[idx].isRunning = false
                timers[idx].isFinished = true
                triggerAlarm(label: timers[idx].label)
            }
        }
    }

    private func triggerAlarm(label: String) {
        isAlarmRinging = true
        ringingTimerLabel = label
        alarmLoopTask?.cancel()
        alarmLoopTask = Task { [weak self] in
            while !Task.isCancelled, let self, self.isAlarmRinging {
                AudioServicesPlayAlertSound(SystemSoundID(1005))
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func scheduleLocalNotification(id: String, label: String, afterSeconds: Int) {
        let content = UNMutableNotificationContent()
        content.title = "\(label) Timer Done!"
        content.body = "Your kitchen timer in Family Recipe Vault has finished."
        content.sound = .defaultCritical

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(max(1, afterSeconds)), repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }

    static func formatCountdown(_ seconds: Int) -> String {
        let hrs = seconds / 3600
        let mins = (seconds % 3600) / 60
        let secs = seconds % 60
        if hrs > 0 {
            return String(format: "%d:%02d:%02d", hrs, mins, secs)
        }
        return String(format: "%02d:%02d", mins, secs)
    }
}
