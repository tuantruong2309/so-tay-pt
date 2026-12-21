import SwiftUI
import UIKit

enum Theme {
    static let accents = ["#FF4D2E", "#2F5BFF", "#0F9D6B", "#7C3AED", "#E8467C", "#1F2328"]
    static let clientColors = ["#FF4D2E", "#2F5BFF", "#0F9D6B", "#7C3AED", "#E8467C", "#E8890C", "#0891B2", "#475569"]
    static let warn = Color(hex: "#E8890C")
    static let bad = Color(hex: "#E5383B")
    static let ok = Color(hex: "#1F9D55")
    static let exercises = ["Squat", "Front Squat", "Goblet Squat", "Deadlift", "Romanian Deadlift", "Bench Press",
                            "Incline DB Press", "Overhead Press", "DB Shoulder Press", "Barbell Row", "Lat Pulldown",
                            "Pull-up", "Seated Cable Row", "Leg Press", "Hip Thrust", "Lunge", "Bulgarian Split Squat",
                            "Leg Curl", "Leg Extension", "Cable Fly", "Lateral Raise", "DB Curl", "Tricep Pushdown",
                            "Calf Raise", "Plank"]
    static let focuses = ["Chân", "Ngực – Vai – Tay sau", "Lưng – Tay trước", "Toàn thân", "Cardio + Core",
                          "Mông – Đùi sau", "Đo InBody"]
}

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        let r = Double((v >> 16) & 0xFF) / 255
        let g = Double((v >> 8) & 0xFF) / 255
        let b = Double(v & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
}

extension Date {
    var dayStart: Date { Calendar.current.startOfDay(for: self) }
    var weekdayVN: String {
        let w = Calendar.current.component(.weekday, from: self)
        return w == 1 ? "CN" : "T\(w)"
    }
    var dm: String {
        let c = Calendar.current.dateComponents([.day, .month], from: self)
        return String(format: "%02d/%02d", c.day ?? 0, c.month ?? 0)
    }
    var vnShort: String { "\(weekdayVN), \(dm)" }
    var vnFull: String {
        let c = Calendar.current.dateComponents([.day, .month, .year], from: self)
        return String(format: "%02d/%02d/%04d", c.day ?? 0, c.month ?? 0, c.year ?? 0)
    }
    var hm: String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: self)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }
    func adding(days: Int) -> Date { Calendar.current.date(byAdding: .day, value: days, to: self) ?? self }
    var mondayOfWeek: Date {
        let d = dayStart
        let w = Calendar.current.component(.weekday, from: d)
        let back = (w + 5) % 7
        return d.adding(days: -back)
    }
    func isSameDay(_ o: Date) -> Bool { Calendar.current.isDate(self, inSameDayAs: o) }
}

func fmt(_ v: Double?, _ dp: Int = 1) -> String {
    guard let v else { return "–" }
    let f = NumberFormatter()
    f.locale = Locale(identifier: "vi_VN")
    f.maximumFractionDigits = dp
    f.minimumFractionDigits = 0
    return f.string(from: NSNumber(value: v)) ?? "\(v)"
}

func signed(_ v: Double, _ dp: Int = 1) -> String {
    (v > 0 ? "+" : "") + fmt(v, dp)
}

func daysBetween(_ a: Date, _ b: Date) -> Int {
    Calendar.current.dateComponents([.day], from: a.dayStart, to: b.dayStart).day ?? 0
}

func initials(_ name: String) -> String {
    let parts = name.split(separator: " ").suffix(2)
    return parts.compactMap { $0.first.map(String.init) }.joined().uppercased()
}

struct Avatar: View {
    let client: Client
    var size: CGFloat = 44
    var body: some View {
        Circle()
            .fill(Color(hex: client.colorHex))
            .frame(width: size, height: size)
            .overlay(Text(initials(client.name)).font(.system(size: size * 0.36, weight: .bold)).foregroundStyle(.white))
    }
}

struct Chip: View {
    let text: String
    var color: Color = .secondary
    var body: some View {
        Text(text)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(color.opacity(0.15), in: Capsule())
            .foregroundStyle(color)
            .lineLimit(1)
    }
}

struct BigNumber: View {
    let value: String
    let label: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 30, weight: .bold, design: .rounded)).minimumScaleFactor(0.6).lineLimit(1)
            Text(label).font(.caption).opacity(0.85).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct KPI: View {
    let value: String
    let label: String
    var delta: String? = nil
    var deltaGood: Bool = true
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 26, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
            HStack(spacing: 4) {
                Text(label).font(.caption).foregroundStyle(.secondary)
                if let delta { Text(delta).font(.caption.weight(.semibold)).foregroundStyle(deltaGood ? Theme.ok : Theme.bad) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}

extension UIImage {
    func resized(maxSide: CGFloat) -> UIImage {
        let m = max(size.width, size.height)
        guard m > maxSide else { return self }
        let k = maxSide / m
        let ns = CGSize(width: size.width * k, height: size.height * k)
        let r = UIGraphicsImageRenderer(size: ns)
        return r.image { _ in self.draw(in: CGRect(origin: .zero, size: ns)) }
    }
}
