import Foundation
import UserNotifications
import Observation

@Observable
final class AlarmScheduler {
    static let shared = AlarmScheduler()

    var activeRingingAlarm: MusicAlarm? = nil
    private var checkTimer: Timer?

    private init() {
        startMinuteWatcher()
    }

    func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func schedule(_ alarm: MusicAlarm) {
        cancel(alarm.id)
        guard alarm.isEnabled else { return }

        let content = UNMutableNotificationContent()
        content.title = alarm.label
        content.body = alarm.track.map { "Sonando: \($0.title) • \($0.artist)" } ?? "Despierta con Fluidify"
        content.sound = .default

        var comps = DateComponents()
        comps.hour = alarm.hour
        comps.minute = alarm.minute

        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: !alarm.repeatWeekdays.isEmpty)
        let req = UNNotificationRequest(identifier: "alarm-\(alarm.id)", content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(req)
    }

    func cancel(_ alarmId: String) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["alarm-\(alarmId)"])
    }

    private func startMinuteWatcher() {
        checkTimer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            self?.checkCurrentAlarms()
        }
    }

    private func checkCurrentAlarms() {
        let now = Date()
        let cal = Calendar.current
        let hour = cal.component(.hour, from: now)
        let minute = cal.component(.minute, from: now)
        let weekday = cal.component(.weekday, from: now)

        for alarm in LocalDatabase.shared.alarms where alarm.isEnabled {
            let dayMatches = alarm.repeatWeekdays.isEmpty || alarm.repeatWeekdays.contains(weekday)
            if dayMatches && alarm.hour == hour && alarm.minute == minute && activeRingingAlarm?.id != alarm.id {
                triggerAlarm(alarm)
            }
        }
    }

    func triggerAlarm(_ alarm: MusicAlarm) {
        activeRingingAlarm = alarm
        if let track = alarm.track ?? LocalDatabase.shared.favorites.first ?? LocalDatabase.shared.history.first {
            AudioEngine.shared.playTrack(track)
        }
    }

    func dismissRinging() {
        activeRingingAlarm = nil
    }

    func snoozeRinging(minutes: Int = 5) {
        guard let current = activeRingingAlarm else { return }
        activeRingingAlarm = nil
        AudioEngine.shared.pause()
        DispatchQueue.main.asyncAfter(deadline: .now() + TimeInterval(minutes * 60)) { [weak self] in
            self?.triggerAlarm(current)
        }
    }
}
