import SwiftUI
import SwiftData
import Charts

struct DayValue: Identifiable {
    let date: Date
    let value: Double
    var id: Date { date }
}

struct LiftStat {
    var exercise: String
    var points: [DayValue] = []
    var maxKg: Double? = nil
    var firstKg: Double? = nil
    var last: String = ""
}

func liftStats(_ client: Client) -> [String: LiftStat] {
    var m: [String: LiftStat] = [:]
    for w in client.workouts.sorted(by: { $0.date < $1.date }) {
        for it in w.items {
            let ex = it.exercise.trimmingCharacters(in: .whitespaces)
            guard !ex.isEmpty else { continue }
            var s = m[ex] ?? LiftStat(exercise: ex)
            if let kg = it.kgValue {
                if let i = s.points.firstIndex(where: { $0.date.isSameDay(w.date) }) {
                    s.points[i] = DayValue(date: s.points[i].date, value: max(s.points[i].value, kg))
                } else {
                    s.points.append(DayValue(date: w.date, value: kg))
                }
                if s.maxKg == nil || kg > s.maxKg! { s.maxKg = kg }
                if s.firstKg == nil { s.firstKg = kg }
            }
            s.last = "\(it.sets.isEmpty ? "?" : it.sets)×\(it.reps.isEmpty ? "?" : it.reps)" + (it.kgValue.map { " @ \(fmt($0))kg" } ?? "")
            m[ex] = s
        }
    }
    return m
}

struct LineChartView: View {
    let points: [DayValue]
    let unit: String
    var body: some View {
        if points.isEmpty {
            Text("Chưa có dữ liệu").foregroundStyle(.secondary).frame(height: 180)
        } else {
            let lo = points.map(\.value).min() ?? 0
            let hi = points.map(\.value).max() ?? 1
            let pad = max((hi - lo) * 0.25, 1)
            Chart(points) { p in
                AreaMark(x: .value("Ngày", p.date), yStart: .value("min", lo - pad), yEnd: .value(unit, p.value))
                    .foregroundStyle(Color.accentColor.opacity(0.12))
                LineMark(x: .value("Ngày", p.date), y: .value(unit, p.value))
                    .lineStyle(StrokeStyle(lineWidth: 3))
                PointMark(x: .value("Ngày", p.date), y: .value(unit, p.value))
                    .annotation(position: .top) {
                        if p.id == points.last?.id {
                            Text("\(fmt(p.value)) \(unit)").font(.caption.bold())
                        }
                    }
            }
            .chartYScale(domain: (lo - pad)...(hi + pad))
            .frame(height: 190)
        }
    }
}

// MARK: - Mức tạ

struct LiftSection: View {
    let client: Client
    @State private var selected: String?
    @State private var adding = false
    @State private var editing: Workout?

    var body: some View {
        let stats = liftStats(client)
        let names = stats.keys.sorted()
        let current = selected.flatMap { stats[$0] } ?? names.first.flatMap { stats[$0] }
        let workouts = client.workouts.sorted { $0.date > $1.date }
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "\(workouts.count) buổi đã ghi", action: "Ghi buổi tập") { adding = true }
            if let current {
                Card {
                    HStack {
                        Text("Tiến độ mức tạ").font(.headline)
                        Spacer()
                        if let mx = current.maxKg { Chip(text: "Kỷ lục \(fmt(mx)) kg", color: .accentColor) }
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(names, id: \.self) { n in
                                Button(n) { selected = n }
                                    .buttonStyle(.bordered)
                                    .tint(n == current.exercise ? .accentColor : .secondary)
                                    .controlSize(.small)
                            }
                        }
                    }
                    LineChartView(points: current.points, unit: "kg")
                }
                Card(title: "Kỷ lục cá nhân") {
                    ForEach(names, id: \.self) { n in
                        let s = stats[n]!
                        HStack {
                            VStack(alignment: .leading) {
                                Text(n).font(.subheadline.weight(.semibold))
                                Text("Gần nhất: \(s.last)").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if let mx = s.maxKg, let f = s.firstKg, mx > f {
                                Text(signed(mx - f)).font(.caption.bold()).foregroundStyle(Theme.ok)
                            }
                            Text(fmt(s.maxKg) + " kg").font(.subheadline.bold()).frame(minWidth: 64, alignment: .trailing)
                        }
                        Divider()
                    }
                }
            }
            Text("Nhật ký tập").font(.title3.bold())
            if workouts.isEmpty {
                Card { Text("Chưa ghi buổi nào. Bấm “Ghi buổi tập” để lưu bài, số hiệp, số lần và mức tạ.").foregroundStyle(.secondary) }
            }
            ForEach(workouts) { w in
                Card {
                    HStack {
                        Text("\(w.date.vnShort)").font(.headline)
                        Text(w.date.vnFull).font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button { editing = w } label: { Image(systemName: "pencil") }
                    }
                    Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
                        GridRow {
                            Text("Bài").gridColumnAlignment(.leading)
                            Text("Hiệp").gridColumnAlignment(.trailing)
                            Text("Lần").gridColumnAlignment(.trailing)
                            Text("Kg").gridColumnAlignment(.trailing)
                        }
                        .font(.caption).foregroundStyle(.secondary)
                        ForEach(w.items) { it in
                            GridRow {
                                Text(it.exercise)
                                Text(it.sets)
                                Text(it.reps)
                                Text(it.kg).bold()
                            }
                            .font(.subheadline)
                        }
                    }
                    if !w.note.isEmpty { Text(w.note).font(.caption).foregroundStyle(.secondary) }
                }
            }
        }
        .sheet(isPresented: $adding) { WorkoutForm(client: client, workout: nil) }
        .sheet(item: $editing) { WorkoutForm(client: client, workout: $0) }
    }
}

// MARK: - Dinh dưỡng

struct DietSection: View {
    let client: Client
    @Environment(\.modelContext) private var ctx
    @State private var editing = false
    @State private var logging = false

    var body: some View {
        let p = client.dietProtein ?? 0, c = client.dietCarb ?? 0, f = client.dietFat ?? 0
        let mk = p * 4 + c * 4 + f * 9
        let kcal = client.dietKcal ?? (mk > 0 ? mk : nil)
        let meals: [(String, String)] = [("Bữa sáng", client.mealBreakfast), ("Bữa trưa", client.mealLunch),
                                         ("Bữa phụ", client.mealSnack), ("Bữa tối", client.mealDinner)].filter { !$0.1.isEmpty }
        VStack(alignment: .leading, spacing: 14) {
            Card {
                HStack {
                    Text("Mục tiêu mỗi ngày").font(.headline)
                    Spacer()
                    Button("Sửa") { editing = true }.buttonStyle(.bordered).controlSize(.small)
                }
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    KPI(value: fmt(kcal, 0), label: "kcal")
                    KPI(value: fmt(client.dietProtein, 0), label: "Đạm (g)")
                    KPI(value: fmt(client.dietCarb, 0), label: "Tinh bột (g)")
                    KPI(value: fmt(client.dietFat, 0), label: "Béo (g)")
                }
                if mk > 0 {
                    GeometryReader { g in
                        HStack(spacing: 0) {
                            Rectangle().fill(Color.accentColor).frame(width: g.size.width * p * 4 / mk)
                            Rectangle().fill(Theme.warn).frame(width: g.size.width * c * 4 / mk)
                            Rectangle().fill(Color(hex: "#0891B2")).frame(width: g.size.width * f * 9 / mk)
                        }
                    }
                    .frame(height: 10).clipShape(Capsule())
                    Text("Đạm \(Int((p * 4 / mk * 100).rounded()))% · Tinh bột \(Int((c * 4 / mk * 100).rounded()))% · Béo \(Int((f * 9 / mk * 100).rounded()))%")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if let w = client.dietWater { Text("Nước: \(fmt(w)) lít/ngày").font(.subheadline) }
            }
            Card(title: "Thực đơn") {
                if meals.isEmpty { Text("Chưa có thực đơn.").foregroundStyle(.secondary) }
                ForEach(meals, id: \.0) { m in
                    HStack(alignment: .top, spacing: 10) {
                        Rectangle().fill(Color.accentColor).frame(width: 3)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(m.0).font(.subheadline.bold())
                            Text(m.1).font(.subheadline)
                        }
                    }
                }
                if !client.dietNote.isEmpty {
                    Text("Lưu ý: \(client.dietNote)").font(.subheadline)
                }
            }
            SectionHeader(title: "Nhật ký ăn uống", action: "Ghi") { logging = true }
            Card {
                let logs = client.dietLogs.sorted { $0.date > $1.date }
                if logs.isEmpty { Text("Ghi lại học viên ăn gì, có đúng thực đơn không.").foregroundStyle(.secondary) }
                ForEach(logs) { l in
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(l.date.vnShort).font(.subheadline.bold())
                                if let s = l.score {
                                    Chip(text: "Tuân thủ \(s)/5", color: s >= 4 ? Theme.ok : (s <= 2 ? Theme.bad : Theme.warn))
                                }
                            }
                            Text(l.text).font(.subheadline)
                        }
                        Spacer()
                        Button { ctx.delete(l) } label: { Image(systemName: "trash") }
                            .buttonStyle(.plain).foregroundStyle(.secondary)
                    }
                    Divider()
                }
            }
        }
        .sheet(isPresented: $editing) { DietForm(client: client) }
        .sheet(isPresented: $logging) { DietLogForm(client: client) }
    }
}
