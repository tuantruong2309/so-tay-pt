import SwiftUI
import SwiftData

// MARK: - Lịch tuần

struct CalendarView: View {
    @Query private var clients: [Client]
    @AppStorage("accent") private var accent = Theme.accents[0]
    @State private var day = Date().dayStart
    @State private var adding = false
    @State private var editing: Session?

    var body: some View {
        let monday = day.mondayOfWeek
        let list = sessions(on: day, clients: clients)
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 12) {
                        HStack {
                            Button { day = day.adding(days: -7) } label: { Image(systemName: "chevron.left") }
                            Spacer()
                            Text("Tuần \(monday.dm) – \(monday.adding(days: 6).dm)").font(.headline)
                            Spacer()
                            Button { day = day.adding(days: 7) } label: { Image(systemName: "chevron.right") }
                        }
                        .buttonStyle(.borderless)
                        HStack(spacing: 6) {
                            ForEach(0..<7, id: \.self) { i in
                                let d = monday.adding(days: i)
                                let sel = d.isSameDay(day)
                                let n = sessions(on: d, clients: clients).count
                                VStack(spacing: 2) {
                                    Text(d.weekdayVN).font(.caption2)
                                    Text("\(Calendar.current.component(.day, from: d))").font(.system(.title3, design: .rounded).bold())
                                    HStack(spacing: 2) {
                                        ForEach(0..<min(n, 4), id: \.self) { _ in Circle().frame(width: 5, height: 5) }
                                    }
                                    .frame(height: 6)
                                }
                                .frame(maxWidth: .infinity, minHeight: 62)
                                .background(sel ? Color.white : Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
                                .foregroundStyle(sel ? Color(hex: accent) : .white)
                                .onTapGesture { day = d }
                            }
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(14)
                    .background(Color(hex: accent), in: RoundedRectangle(cornerRadius: 20))
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
                Section {
                    if list.isEmpty { Text("Không có buổi nào trong ngày này.").foregroundStyle(.secondary) }
                    ForEach(list) { s in SessionRow(session: s, showClient: true) { editing = s } }
                } header: {
                    HStack {
                        Text("\(day.vnShort) · \(list.count) buổi")
                        Spacer()
                        Button { adding = true } label: { Label("Thêm", systemImage: "plus") }.font(.caption.bold())
                    }
                }
            }
            .navigationTitle("Lịch")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("Hôm nay") { day = Date().dayStart }
            }
            .sheet(isPresented: $adding) { SessionForm(client: nil, session: nil, presetDay: day) }
            .sheet(item: $editing) { SessionForm(client: $0.client, session: $0) }
        }
    }
}

// MARK: - Cài đặt

struct SettingsView: View {
    @Environment(\.modelContext) private var ctx
    @Query private var clients: [Client]
    @AppStorage("ptName") private var ptName = ""
    @AppStorage("gym") private var gym = ""
    @AppStorage("accent") private var accent = Theme.accents[0]
    @AppStorage("startTab") private var startTab = 0
    @AppStorage("notifyOn") private var notifyOn = true
    @AppStorage("notifyLead") private var notifyLead = 60
    @State private var exportURL: URL?
    @State private var confirmSample = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Hồ sơ PT") {
                    TextField("Tên của bạn", text: $ptName)
                    TextField("Phòng tập", text: $gym)
                    Picker("Mở app vào trang", selection: $startTab) {
                        Text("Hôm nay").tag(0); Text("Học viên").tag(1); Text("Lịch").tag(2)
                    }
                }
                Section("Màu chủ đạo") {
                    HStack(spacing: 12) {
                        ForEach(Theme.accents, id: \.self) { a in
                            Circle().fill(Color(hex: a)).frame(width: 36, height: 36)
                                .overlay(Circle().stroke(Color.primary, lineWidth: accent == a ? 3 : 0).padding(-4))
                                .onTapGesture { accent = a }
                        }
                    }
                    .padding(.vertical, 6)
                }
                Section {
                    Toggle("Thông báo buổi tập & nhắc nhở", isOn: $notifyOn)
                    Picker("Báo trước buổi tập", selection: $notifyLead) {
                        Text("15 phút").tag(15); Text("30 phút").tag(30); Text("1 giờ").tag(60); Text("2 giờ").tag(120)
                    }
                    .disabled(!notifyOn)
                } header: { Text("Thông báo") } footer: {
                    Text("Nhắc nhở không chọn giờ sẽ báo lúc 8:00. Khi gói tập còn 1 buổi, app báo sau buổi tập kế tiếp.")
                }
                .onChange(of: notifyOn) { _, _ in Notifier.syncAll(ctx) }
                .onChange(of: notifyLead) { _, _ in Notifier.syncAll(ctx) }

                Section {
                    if let exportURL {
                        ShareLink(item: exportURL) { Label("Gửi / lưu tệp sao lưu", systemImage: "square.and.arrow.up") }
                    } else {
                        Button { exportURL = Backup.export(clients) } label: { Label("Tạo bản sao lưu (JSON)", systemImage: "externaldrive") }
                    }
                    if clients.contains(where: { $0.isSample }) {
                        Button("Xoá dữ liệu mẫu", role: .destructive) { confirmSample = true }
                    } else {
                        Button("Thêm dữ liệu mẫu") { SampleData.insert(ctx) }
                    }
                } header: { Text("Dữ liệu") } footer: {
                    Text("Dữ liệu lưu trên iPhone này. Xoá app sẽ mất dữ liệu, nên tạo bản sao lưu định kỳ (không gồm ảnh).")
                }
                Section {
                    Text("Sổ tay PT · phiên bản 1.0").foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Cài đặt")
            .confirmationDialog("Xoá toàn bộ học viên mẫu?", isPresented: $confirmSample, titleVisibility: .visible) {
                Button("Xoá", role: .destructive) {
                    clients.filter { $0.isSample }.forEach { ctx.delete($0) }
                    Notifier.syncAll(ctx)
                }
            }
        }
    }
}

enum Backup {
    struct PSession: Encodable { let date: Date; let duration: Int; let focus: String; let status: String; let note: String }
    struct PWorkout: Encodable { let date: Date; let note: String; let items: [LiftItem] }
    struct PInBody: Encodable {
        let date: Date; let weight: Double; let smm: Double?; let fatMass: Double?; let pbf: Double?; let bmi: Double?
        let visceral: Double?; let bmr: Double?; let waist: Double?; let score: Double?; let note: String
    }
    struct PReminder: Encodable { let text: String; let date: Date; let done: Bool }
    struct PDietLog: Encodable { let date: Date; let score: Int?; let text: String }
    struct PClient: Encodable {
        let name: String; let phone: String; let gender: String; let birthYear: Int?; let height: Double?
        let goal: String; let startDate: Date; let health: String; let notes: String
        let packageTotal: Int?; let packageStart: Date; let packagePrice: String
        let dietKcal: Double?; let dietProtein: Double?; let dietCarb: Double?; let dietFat: Double?; let dietWater: Double?
        let breakfast: String; let lunch: String; let snack: String; let dinner: String; let dietNote: String
        let sessions: [PSession]; let workouts: [PWorkout]; let inbody: [PInBody]
        let reminders: [PReminder]; let dietLogs: [PDietLog]
    }
    struct Root: Encodable { let app: String; let version: Int; let exported: Date; let clients: [PClient] }

    static func export(_ clients: [Client]) -> URL? {
        let list: [PClient] = clients.map { c in
            let ss: [PSession] = c.sessions.sorted { $0.date < $1.date }.map {
                PSession(date: $0.date, duration: $0.duration, focus: $0.focus, status: $0.status, note: $0.note)
            }
            let ws: [PWorkout] = c.workouts.sorted { $0.date < $1.date }.map { PWorkout(date: $0.date, note: $0.note, items: $0.items) }
            let ib: [PInBody] = c.inbodySorted.map {
                PInBody(date: $0.date, weight: $0.weight, smm: $0.smm, fatMass: $0.fatMass, pbf: $0.pbf, bmi: $0.bmi,
                        visceral: $0.visceral, bmr: $0.bmr, waist: $0.waist, score: $0.score, note: $0.note)
            }
            let rs: [PReminder] = c.reminders.map { PReminder(text: $0.text, date: $0.date, done: $0.done) }
            let dl: [PDietLog] = c.dietLogs.map { PDietLog(date: $0.date, score: $0.score, text: $0.text) }
            return PClient(name: c.name, phone: c.phone, gender: c.gender, birthYear: c.birthYear, height: c.height,
                           goal: c.goal, startDate: c.startDate, health: c.health, notes: c.notes,
                           packageTotal: c.pkgTotal, packageStart: c.pkgStart, packagePrice: c.pkgPrice,
                           dietKcal: c.dietKcal, dietProtein: c.dietProtein, dietCarb: c.dietCarb, dietFat: c.dietFat,
                           dietWater: c.dietWater, breakfast: c.mealBreakfast, lunch: c.mealLunch, snack: c.mealSnack,
                           dinner: c.mealDinner, dietNote: c.dietNote,
                           sessions: ss, workouts: ws, inbody: ib, reminders: rs, dietLogs: dl)
        }
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        guard let data = try? enc.encode(Root(app: "so-tay-pt", version: 1, exported: Date(), clients: list)) else { return nil }
        let comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        let name = String(format: "so-tay-pt-%04d-%02d-%02d.json", comps.year ?? 0, comps.month ?? 0, comps.day ?? 0)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do { try data.write(to: url); return url } catch { return nil }
    }
}

// MARK: - Dữ liệu mẫu

enum SampleData {
    static func insert(_ ctx: ModelContext) {
        let today = Date().dayStart
        func make(_ name: String, gender: String, birth: Int, height: Double, goal: String, color: String,
                  w0: Double, p0: Double, m0: Double, dw: Double, dp: Double, dm: Double,
                  lifts: [[(String, Double, Double, Int)]], days: [Int], hour: Int, minute: Int, ibCount: Int = 4) -> Client {
            let c = Client(name: name)
            ctx.insert(c)
            c.isSample = true; c.gender = gender; c.birthYear = birth; c.height = height; c.goal = goal; c.colorHex = color
            c.phone = "0900 000 \(Int.random(in: 100...999))"
            c.startDate = today.adding(days: -84); c.pkgTotal = 24; c.pkgStart = today.adding(days: -56); c.pkgPrice = "7.200.000đ"
            var doneIdx = 0
            for i in -56..<14 {
                let d = today.adding(days: i)
                guard days.contains(Calendar.current.component(.weekday, from: d)) else { continue }
                let dt = Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: d) ?? d
                let focus = ["Chân", "Đẩy", "Kéo"][doneIdx % 3]
                let s = Session(date: dt, duration: 60, focus: focus)
                ctx.insert(s); s.client = c
                if i < 0 {
                    if Int.random(in: 0..<12) == 0 { s.status = SessionStatus.cancel.rawValue }
                    else {
                        s.status = SessionStatus.done.rawValue
                        let set = lifts[doneIdx % lifts.count]
                        let items = set.map { e in
                            LiftItem(exercise: e.0, sets: "4", reps: "\(e.3)",
                                     kg: fmt(((e.1 + e.2 * Double(doneIdx / 3)) * 2).rounded() / 2).replacingOccurrences(of: ",", with: "."))
                        }
                        let w = Workout(date: d, items: items)
                        ctx.insert(w); w.client = c
                        doneIdx += 1
                    }
                }
            }
            var prev: InBodyRecord? = nil
            for k in 0..<ibCount {
                let kk = Double(k)
                let r = InBodyRecord(date: today.adding(days: -84 + k * 27), weight: ((w0 + dw * kk) * 10).rounded() / 10)
                r.pbf = ((p0 + dp * kk) * 10).rounded() / 10
                r.smm = ((m0 + dm * kk) * 10).rounded() / 10
                r.fatMass = (r.weight * (r.pbf ?? 0)).rounded() / 100
                r.visceral = max(1, (p0 / 3 - kk * 0.5).rounded())
                r.bmr = (370 + 21.6 * (m0 + dm * kk) * 1.2).rounded()
                r.waist = ((w0 * 1.05 + dw * kk * 1.2) * 10).rounded() / 10
                ctx.insert(r); r.client = c
                r.analysis = InBodyAnalyzer.analyze(r, previous: prev, client: c)
                prev = r
            }
            return c
        }

        let a = make("Nguyễn Thu Hà", gender: "Nữ", birth: 1995, height: 160, goal: "Giảm mỡ, săn chắc", color: "#E8467C",
                     w0: 62, p0: 32, m0: 21.5, dw: -1.3, dp: -1.8, dm: 0.3,
                     lifts: [[("Squat", 30, 2.5, 10), ("Romanian Deadlift", 30, 2.5, 10), ("Hip Thrust", 40, 5, 12)],
                             [("DB Shoulder Press", 6, 0.5, 12), ("Lat Pulldown", 25, 2.5, 12)],
                             [("Leg Press", 60, 5, 12), ("Lunge", 8, 1, 10)]],
                     days: [2, 4, 6], hour: 6, minute: 30)
        a.dietKcal = 1500; a.dietProtein = 110; a.dietCarb = 150; a.dietFat = 50; a.dietWater = 2
        a.mealBreakfast = "Yến mạch 50g + 1 quả chuối + 2 trứng"
        a.mealLunch = "Cơm gạo lứt 1 chén, ức gà 150g, rau luộc"
        a.mealSnack = "Sữa chua Hy Lạp + hạt"
        a.mealDinner = "Cá hồi 120g, khoai lang, salad"
        a.dietNote = "Hạn chế trà sữa, tối đa 1 lần/tuần."
        a.health = "Đau cổ tay phải nhẹ khi chống đẩy."
        let r = Reminder(text: "Đo InBody lần 5", date: today.adding(days: 3), hasTime: false)
        ctx.insert(r); r.client = a
        let l = DietLog(date: today.adding(days: -1), score: 4, text: "Đúng thực đơn, ăn thêm 1 bánh mì buổi chiều.")
        ctx.insert(l); l.client = a

        let b = make("Trần Minh Khoa", gender: "Nam", birth: 1990, height: 175, goal: "Tăng cơ", color: "#2F5BFF",
                     w0: 68, p0: 18, m0: 30, dw: 1, dp: -0.4, dm: 0.8,
                     lifts: [[("Bench Press", 50, 2.5, 8), ("Incline DB Press", 18, 1, 10), ("Tricep Pushdown", 20, 2.5, 12)],
                             [("Deadlift", 80, 5, 6), ("Barbell Row", 50, 2.5, 8), ("DB Curl", 10, 1, 12)],
                             [("Squat", 70, 5, 6), ("Leg Curl", 30, 2.5, 12)]],
                     days: [3, 5, 7], hour: 18, minute: 0)
        b.dietKcal = 2800; b.dietProtein = 150; b.dietCarb = 350; b.dietFat = 80; b.dietWater = 3
        b.mealBreakfast = "Bánh mì trứng + sữa tươi"; b.mealLunch = "Cơm 2 chén, bò xào, rau"
        b.mealSnack = "Whey + chuối sau tập"; b.mealDinner = "Cơm, cá, canh"
        b.pkgTotal = b.usedSessions + 2

        let d = make("Lê Quốc Bảo", gender: "Nam", birth: 1985, height: 170, goal: "Giảm cân, khoẻ lưng", color: "#0F9D6B",
                     w0: 88, p0: 30, m0: 31, dw: -2, dp: -1.5, dm: 0.2,
                     lifts: [[("Leg Press", 80, 5, 12), ("Seated Cable Row", 35, 2.5, 12)],
                             [("Goblet Squat", 16, 2, 12), ("Lat Pulldown", 35, 2.5, 12)],
                             [("Hip Thrust", 40, 5, 12)]],
                     days: [2, 5], hour: 12, minute: 0, ibCount: 3)
        d.health = "Thoát vị đĩa đệm nhẹ L4–L5, tránh deadlift nặng."
        try? ctx.save()
        Notifier.syncAll(ctx)
    }
}
