import Foundation
import SwiftData

enum SessionStatus: String, CaseIterable {
    case planned, done, cancel
    var label: String {
        switch self {
        case .planned: return "Đã lên lịch"
        case .done: return "Đã tập"
        case .cancel: return "Huỷ"
        }
    }
}

@Model
final class Client {
    var uid: String = UUID().uuidString
    var name: String = ""
    var phone: String = ""
    var gender: String = ""
    var birthYear: Int? = nil
    var height: Double? = nil
    var goal: String = ""
    var startDate: Date = Date()
    var health: String = ""
    var notes: String = ""
    var colorHex: String = "#FF4D2E"
    var pkgTotal: Int? = nil
    var pkgStart: Date = Date()
    var pkgPrice: String = ""
    var isSample: Bool = false
    var created: Date = Date()

    // Dinh dưỡng
    var dietKcal: Double? = nil
    var dietProtein: Double? = nil
    var dietCarb: Double? = nil
    var dietFat: Double? = nil
    var dietWater: Double? = nil
    var mealBreakfast: String = ""
    var mealLunch: String = ""
    var mealSnack: String = ""
    var mealDinner: String = ""
    var dietNote: String = ""

    @Relationship(deleteRule: .cascade, inverse: \Session.client) var sessions: [Session] = []
    @Relationship(deleteRule: .cascade, inverse: \Workout.client) var workouts: [Workout] = []
    @Relationship(deleteRule: .cascade, inverse: \InBodyRecord.client) var inbody: [InBodyRecord] = []
    @Relationship(deleteRule: .cascade, inverse: \ProgressPhoto.client) var photos: [ProgressPhoto] = []
    @Relationship(deleteRule: .cascade, inverse: \Reminder.client) var reminders: [Reminder] = []
    @Relationship(deleteRule: .cascade, inverse: \DietLog.client) var dietLogs: [DietLog] = []

    init(name: String) {
        self.name = name
    }

    var usedSessions: Int {
        let start = Calendar.current.startOfDay(for: pkgStart)
        return sessions.filter { $0.status == SessionStatus.done.rawValue && $0.date >= start }.count
    }
    var sessionsLeft: Int? {
        guard let t = pkgTotal, t > 0 else { return nil }
        return t - usedSessions
    }
    var inbodySorted: [InBodyRecord] { inbody.sorted { $0.date < $1.date } }
    var latestInBody: InBodyRecord? { inbodySorted.last }
    var firstInBody: InBodyRecord? { inbodySorted.first }
    var nextSession: Session? {
        let now = Calendar.current.startOfDay(for: Date())
        return sessions
            .filter { $0.status == SessionStatus.planned.rawValue && $0.date >= now }
            .sorted { $0.date < $1.date }
            .first
    }
    var age: Int? {
        guard let y = birthYear else { return nil }
        return Calendar.current.component(.year, from: Date()) - y
    }
    var isFemale: Bool { gender == "Nữ" }
}

@Model
final class Session {
    var uid: String = UUID().uuidString
    var date: Date = Date()
    var duration: Int = 60
    var focus: String = ""
    var status: String = SessionStatus.planned.rawValue
    var note: String = ""
    var client: Client?

    init(date: Date, duration: Int = 60, focus: String = "", note: String = "") {
        self.date = date
        self.duration = duration
        self.focus = focus
        self.note = note
    }
    var statusEnum: SessionStatus { SessionStatus(rawValue: status) ?? .planned }
}

struct LiftItem: Codable, Hashable, Identifiable {
    var id: UUID = UUID()
    var exercise: String = ""
    var sets: String = ""
    var reps: String = ""
    var kg: String = ""
    var kgValue: Double? { parseNumber(kg) }
}

@Model
final class Workout {
    var uid: String = UUID().uuidString
    var date: Date = Date()
    var itemsData: Data = Data()
    var note: String = ""
    var client: Client?

    init(date: Date, items: [LiftItem], note: String = "") {
        self.date = date
        self.note = note
        self.itemsData = (try? JSONEncoder().encode(items)) ?? Data()
    }

    var items: [LiftItem] {
        get { (try? JSONDecoder().decode([LiftItem].self, from: itemsData)) ?? [] }
        set { itemsData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }
}

@Model
final class InBodyRecord {
    var uid: String = UUID().uuidString
    var date: Date = Date()
    var weight: Double = 0
    var smm: Double? = nil
    var fatMass: Double? = nil
    var pbf: Double? = nil
    var bmi: Double? = nil
    var visceral: Double? = nil
    var bmr: Double? = nil
    var waist: Double? = nil
    var score: Double? = nil
    var note: String = ""
    var analysis: String = ""
    var client: Client?

    init(date: Date, weight: Double) {
        self.date = date
        self.weight = weight
    }

    func value(_ m: InBodyMetric) -> Double? {
        switch m {
        case .weight: return weight
        case .smm: return smm
        case .pbf: return pbf
        case .fat: return fatMass
        case .visceral: return visceral
        case .bmr: return bmr
        case .waist: return waist
        }
    }
}

enum InBodyMetric: String, CaseIterable, Identifiable {
    case weight, smm, pbf, fat, visceral, bmr, waist
    var id: String { rawValue }
    var label: String {
        switch self {
        case .weight: return "Cân nặng"
        case .smm: return "Cơ xương"
        case .pbf: return "Tỉ lệ mỡ"
        case .fat: return "Khối mỡ"
        case .visceral: return "Mỡ nội tạng"
        case .bmr: return "BMR"
        case .waist: return "Vòng eo"
        }
    }
    var unit: String {
        switch self {
        case .weight, .smm, .fat: return "kg"
        case .pbf: return "%"
        case .visceral: return ""
        case .bmr: return "kcal"
        case .waist: return "cm"
        }
    }
}

@Model
final class ProgressPhoto {
    var uid: String = UUID().uuidString
    var date: Date = Date()
    var label: String = "Trước"
    @Attribute(.externalStorage) var imageData: Data = Data()
    var client: Client?

    init(date: Date, label: String, imageData: Data) {
        self.date = date
        self.label = label
        self.imageData = imageData
    }
}

@Model
final class Reminder {
    var uid: String = UUID().uuidString
    var text: String = ""
    var date: Date = Date()
    var hasTime: Bool = false
    var done: Bool = false
    var client: Client?

    init(text: String, date: Date, hasTime: Bool) {
        self.text = text
        self.date = date
        self.hasTime = hasTime
    }
}

@Model
final class DietLog {
    var uid: String = UUID().uuidString
    var date: Date = Date()
    var score: Int? = nil
    var text: String = ""
    var client: Client?

    init(date: Date, score: Int?, text: String) {
        self.date = date
        self.score = score
        self.text = text
    }
}

func parseNumber(_ s: String) -> Double? {
    let t = s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
    if t.isEmpty { return nil }
    return Double(t)
}
