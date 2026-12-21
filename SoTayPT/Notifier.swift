import Foundation
import SwiftData
import UserNotifications

enum Notifier {
    static func requestAuth() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    /// Lên lịch lại toàn bộ thông báo: buổi tập trong 14 ngày tới và nhắc nhở chưa xong.
    static func syncAll(_ ctx: ModelContext) {
        let clients = (try? ctx.fetch(FetchDescriptor<Client>())) ?? []
        let d = UserDefaults.standard
        let enabled = d.object(forKey: "notifyOn") as? Bool ?? true
        let lead = d.object(forKey: "notifyLead") as? Int ?? 60
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard enabled else { return }

        let now = Date()
        let horizon = now.addingTimeInterval(14 * 86400)
        var items: [(Date, UNNotificationRequest)] = []

        for c in clients {
            for s in c.sessions where s.status == SessionStatus.planned.rawValue {
                let fire = s.date.addingTimeInterval(-Double(lead) * 60)
                guard fire > now, fire < horizon else { continue }
                let content = UNMutableNotificationContent()
                content.title = "Buổi tập lúc \(s.date.hm)"
                content.body = "\(c.name)" + (s.focus.isEmpty ? "" : " · \(s.focus)")
                content.sound = .default
                items.append((fire, request(id: "s-\(s.uid)", content: content, at: fire)))
            }
            for r in c.reminders where !r.done {
                var fire = r.date
                if !r.hasTime {
                    fire = Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: r.date) ?? r.date
                }
                guard fire > now else { continue }
                let content = UNMutableNotificationContent()
                content.title = "Nhắc nhở: \(c.name)"
                content.body = r.text
                content.sound = .default
                items.append((fire, request(id: "r-\(r.uid)", content: content, at: fire)))
            }
            if let left = c.sessionsLeft, left == 1, let next = c.nextSession {
                let fire = next.date.addingTimeInterval(3600 * 2)
                if fire > now {
                    let content = UNMutableNotificationContent()
                    content.title = "Gói tập sắp hết"
                    content.body = "\(c.name) chỉ còn 1 buổi. Nhớ trao đổi gia hạn."
                    items.append((fire, request(id: "p-\(c.uid)", content: content, at: fire)))
                }
            }
        }
        // iOS giới hạn 64 thông báo chờ
        for (_, req) in items.sorted(by: { $0.0 < $1.0 }).prefix(60) {
            center.add(req)
        }
    }

    private static func request(id: String, content: UNNotificationContent, at date: Date) -> UNNotificationRequest {
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    }
}
