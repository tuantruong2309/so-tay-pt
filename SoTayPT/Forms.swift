import SwiftUI
import SwiftData

/// Khung chung cho các form dạng sheet: Huỷ / Lưu.
struct FormSheet<Content: View>: View {
    let title: String
    var canSave: Bool = true
    var onSave: () -> Void
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form { content }
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .scrollDismissesKeyboard(.interactively)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Huỷ") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Lưu") { onSave(); dismiss() }.bold().disabled(!canSave)
                    }
                }
        }
    }
}

struct NumField: View {
    let label: String
    @Binding var text: String
    var unit: String = ""
    var body: some View {
        HStack {
            Text(label)
            Spacer()
            TextField("–", text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 110)
            if !unit.isEmpty { Text(unit).foregroundStyle(.secondary).frame(width: 40, alignment: .leading) }
        }
    }
}

func str(_ v: Double?) -> String { v.map { fmt($0, 2).replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".") } ?? "" }
func str(_ v: Int?) -> String { v.map { "\($0)" } ?? "" }

// MARK: - Học viên

struct ClientForm: View {
    let client: Client?
    @Environment(\.modelContext) private var ctx
    @State private var name = ""
    @State private var phone = ""
    @State private var gender = ""
    @State private var birth = ""
    @State private var height = ""
    @State private var goal = ""
    @State private var start = Date()
    @State private var pkg = ""
    @State private var pkgStart = Date()
    @State private var price = ""
    @State private var health = ""
    @State private var notes = ""
    @State private var color = Theme.clientColors[0]
    @State private var loaded = false

    var body: some View {
        FormSheet(title: client == nil ? "Thêm học viên" : "Sửa thông tin",
                  canSave: !name.trimmingCharacters(in: .whitespaces).isEmpty, onSave: save) {
            Section("Cơ bản") {
                TextField("Họ tên", text: $name)
                TextField("Điện thoại", text: $phone).keyboardType(.phonePad)
                Picker("Giới tính", selection: $gender) {
                    Text("–").tag(""); Text("Nam").tag("Nam"); Text("Nữ").tag("Nữ"); Text("Khác").tag("Khác")
                }
                NumField(label: "Năm sinh", text: $birth)
                NumField(label: "Chiều cao", text: $height, unit: "cm")
                TextField("Mục tiêu (giảm mỡ, tăng cơ…)", text: $goal)
                DatePicker("Ngày bắt đầu", selection: $start, displayedComponents: .date)
            }
            Section("Gói tập") {
                NumField(label: "Số buổi", text: $pkg, unit: "buổi")
                DatePicker("Tính từ ngày", selection: $pkgStart, displayedComponents: .date)
                TextField("Giá gói (VD: 6.000.000đ)", text: $price)
            }
            Section("Sức khoẻ & ghi chú") {
                TextField("Chấn thương / lưu ý sức khoẻ", text: $health, axis: .vertical).lineLimit(2...5)
                TextField("Ghi chú", text: $notes, axis: .vertical).lineLimit(2...5)
            }
            Section("Màu nhận diện") {
                HStack(spacing: 10) {
                    ForEach(Theme.clientColors, id: \.self) { c in
                        Circle().fill(Color(hex: c)).frame(width: 32, height: 32)
                            .overlay(Circle().stroke(Color.primary, lineWidth: color == c ? 3 : 0).padding(-3))
                            .onTapGesture { color = c }
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .onAppear(perform: load)
    }

    func load() {
        guard !loaded else { return }
        loaded = true
        guard let c = client else {
            let n = (try? ctx.fetchCount(FetchDescriptor<Client>())) ?? 0
            color = Theme.clientColors[n % Theme.clientColors.count]
            return
        }
        name = c.name; phone = c.phone; gender = c.gender; birth = str(c.birthYear); height = str(c.height)
        goal = c.goal; start = c.startDate; pkg = str(c.pkgTotal); pkgStart = c.pkgStart; price = c.pkgPrice
        health = c.health; notes = c.notes; color = c.colorHex
    }

    func save() {
        let c = client ?? Client(name: name)
        if client == nil { ctx.insert(c) }
        c.name = name.trimmingCharacters(in: .whitespaces)
        c.phone = phone; c.gender = gender; c.birthYear = Int(birth); c.height = parseNumber(height)
        c.goal = goal; c.startDate = start; c.pkgTotal = Int(pkg); c.pkgStart = pkgStart; c.pkgPrice = price
        c.health = health; c.notes = notes; c.colorHex = color
        Notifier.syncAll(ctx)
    }
}

struct RenewForm: View {
    let client: Client
    @State private var total = "12"
    @State private var start = Date()
    @State private var price = ""
    var body: some View {
        FormSheet(title: "Gia hạn gói mới", onSave: {
            client.pkgTotal = Int(total); client.pkgStart = start; client.pkgPrice = price
        }) {
            NumField(label: "Số buổi gói mới", text: $total, unit: "buổi")
            DatePicker("Bắt đầu tính từ", selection: $start, displayedComponents: .date)
            TextField("Giá gói", text: $price)
            Text("Số buổi đã tập sẽ được tính lại từ ngày bắt đầu gói mới.").font(.caption).foregroundStyle(.secondary)
        }
        .onAppear { total = str(client.pkgTotal).isEmpty ? "12" : str(client.pkgTotal); price = client.pkgPrice }
    }
}

// MARK: - Buổi tập

struct SessionForm: View {
    let client: Client?
    let session: Session?
    var presetDay: Date? = nil
    @Environment(\.modelContext) private var ctx
    @Query(sort: \Client.name) private var clients: [Client]
    @State private var pickedID: PersistentIdentifier?
    @State private var date = Date()
    @State private var duration = "60"
    @State private var focus = ""
    @State private var note = ""
    @State private var status = SessionStatus.planned
    @State private var repeatDays: Set<Int> = []
    @State private var weeks = 4
    @State private var loaded = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        FormSheet(title: session == nil ? "Thêm buổi tập" : "Sửa buổi tập",
                  canSave: client != nil || pickedID != nil, onSave: save) {
            if client == nil {
                Picker("Học viên", selection: $pickedID) {
                    Text("Chọn…").tag(PersistentIdentifier?.none)
                    ForEach(clients) { c in Text(c.name).tag(Optional(c.persistentModelID)) }
                }
            }
            Section {
                DatePicker("Ngày giờ", selection: $date)
                NumField(label: "Thời lượng", text: $duration, unit: "phút")
                TextField("Nội dung (Chân, Đẩy, Kéo…)", text: $focus)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(Theme.focuses, id: \.self) { f in
                            Button(f) { focus = f }.buttonStyle(.bordered).controlSize(.small)
                        }
                    }
                }
            }
            if session == nil {
                Section {
                    HStack(spacing: 6) {
                        ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { d in
                            let on = repeatDays.contains(d)
                            Text(d == 1 ? "CN" : "T\(d)")
                                .font(.caption.bold())
                                .frame(maxWidth: .infinity, minHeight: 36)
                                .background(on ? Color.accentColor : Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
                                .foregroundStyle(on ? .white : .primary)
                                .onTapGesture { if on { repeatDays.remove(d) } else { repeatDays.insert(d) } }
                        }
                    }
                    if !repeatDays.isEmpty {
                        Stepper("Trong \(weeks) tuần", value: $weeks, in: 1...26)
                    }
                } header: {
                    Text("Lặp lại hằng tuần")
                } footer: {
                    Text("Bỏ trống nếu chỉ thêm một buổi.")
                }
            } else {
                Picker("Trạng thái", selection: $status) {
                    ForEach(SessionStatus.allCases, id: \.self) { Text($0.label).tag($0) }
                }
            }
            Section("Ghi chú") {
                TextField("Ghi chú", text: $note, axis: .vertical).lineLimit(2...5)
            }
            if let session {
                Section {
                    Button("Xoá buổi tập", role: .destructive) {
                        ctx.delete(session)
                        Notifier.syncAll(ctx)
                        dismiss()
                    }
                }
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            if let s = session {
                date = s.date; duration = "\(s.duration)"; focus = s.focus; note = s.note; status = s.statusEnum
            } else {
                let base = presetDay ?? Date()
                date = Calendar.current.date(bySettingHour: 7, minute: 0, second: 0, of: base) ?? base
                if let last = client?.sessions.sorted(by: { $0.date < $1.date }).last {
                    let c = Calendar.current.dateComponents([.hour, .minute], from: last.date)
                    date = Calendar.current.date(bySettingHour: c.hour ?? 7, minute: c.minute ?? 0, second: 0, of: base) ?? base
                }
            }
        }
    }

    func save() {
        let dur = Int(duration) ?? 60
        if let s = session {
            s.date = date; s.duration = dur; s.focus = focus; s.note = note; s.status = status.rawValue
        } else {
            guard let c = client ?? clients.first(where: { $0.persistentModelID == pickedID }) else { return }
            var dates: [Date] = []
            if repeatDays.isEmpty {
                dates = [date]
            } else {
                for i in 0..<(weeks * 7) {
                    let d = date.adding(days: i)
                    if repeatDays.contains(Calendar.current.component(.weekday, from: d)) { dates.append(d) }
                }
            }
            for d in dates {
                let s = Session(date: d, duration: dur, focus: focus, note: note)
                ctx.insert(s)
                s.client = c
            }
        }
        Notifier.syncAll(ctx)
    }
}

// MARK: - Buổi tập tạ

struct WorkoutForm: View {
    let client: Client
    let workout: Workout?
    @Environment(\.modelContext) private var ctx
    @State private var date = Date()
    @State private var items: [LiftItem] = [LiftItem(), LiftItem(), LiftItem()]
    @State private var note = ""
    @State private var loaded = false
    @Environment(\.dismiss) private var dismiss

    var previous: Workout? { client.workouts.sorted { $0.date < $1.date }.last }

    var body: some View {
        FormSheet(title: workout == nil ? "Ghi buổi tập" : "Sửa buổi tập", onSave: save) {
            DatePicker("Ngày", selection: $date, displayedComponents: .date)
            Section {
                ForEach($items) { $it in
                    VStack(spacing: 6) {
                        HStack {
                            TextField("Bài tập", text: $it.exercise)
                            Menu {
                                ForEach(Theme.exercises, id: \.self) { e in Button(e) { $it.wrappedValue.exercise = e } }
                            } label: { Image(systemName: "list.bullet") }
                        }
                        HStack {
                            TextField("Hiệp", text: $it.sets).keyboardType(.numberPad)
                            Text("×").foregroundStyle(.secondary)
                            TextField("Lần", text: $it.reps).keyboardType(.numberPad)
                            Text("@").foregroundStyle(.secondary)
                            TextField("Kg", text: $it.kg).keyboardType(.decimalPad)
                            Text("kg").foregroundStyle(.secondary)
                        }
                        .textFieldStyle(.roundedBorder)
                    }
                }
                .onDelete { items.remove(atOffsets: $0) }
                Button { items.append(LiftItem()) } label: { Label("Thêm bài", systemImage: "plus") }
                if workout == nil, let p = previous {
                    Button { items = p.items.map { LiftItem(exercise: $0.exercise, sets: $0.sets, reps: $0.reps, kg: $0.kg) } } label: {
                        Label("Chép buổi \(p.date.vnShort)", systemImage: "doc.on.doc")
                    }
                }
            } header: { Text("Bài tập") } footer: { Text("Vuốt trái để xoá một bài.") }
            Section("Ghi chú") {
                TextField("Cảm giác, kỹ thuật cần sửa, tăng tạ buổi sau…", text: $note, axis: .vertical).lineLimit(2...5)
            }
            if let workout {
                Section { Button("Xoá buổi này", role: .destructive) { ctx.delete(workout); dismiss() } }
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            if let w = workout { date = w.date; items = w.items; note = w.note }
        }
    }

    func save() {
        let clean = items.filter { !$0.exercise.trimmingCharacters(in: .whitespaces).isEmpty }
        if let w = workout {
            w.date = date; w.items = clean; w.note = note
        } else if !clean.isEmpty {
            let w = Workout(date: date, items: clean, note: note)
            ctx.insert(w)
            w.client = client
        }
    }
}

// MARK: - Dinh dưỡng

struct DietForm: View {
    let client: Client
    @State private var kcal = ""
    @State private var p = ""
    @State private var c = ""
    @State private var f = ""
    @State private var water = ""
    @State private var b = ""
    @State private var l = ""
    @State private var s = ""
    @State private var d = ""
    @State private var note = ""
    var body: some View {
        FormSheet(title: "Chế độ dinh dưỡng", onSave: {
            client.dietKcal = parseNumber(kcal); client.dietProtein = parseNumber(p); client.dietCarb = parseNumber(c)
            client.dietFat = parseNumber(f); client.dietWater = parseNumber(water)
            client.mealBreakfast = b; client.mealLunch = l; client.mealSnack = s; client.mealDinner = d; client.dietNote = note
        }) {
            Section {
                NumField(label: "Calo mục tiêu", text: $kcal, unit: "kcal")
                NumField(label: "Đạm", text: $p, unit: "g")
                NumField(label: "Tinh bột", text: $c, unit: "g")
                NumField(label: "Chất béo", text: $f, unit: "g")
                NumField(label: "Nước", text: $water, unit: "lít")
            } footer: { Text("Để trống calo thì app tự tính từ đạm, tinh bột, béo.") }
            Section("Thực đơn") {
                TextField("Bữa sáng", text: $b, axis: .vertical).lineLimit(1...4)
                TextField("Bữa trưa", text: $l, axis: .vertical).lineLimit(1...4)
                TextField("Bữa phụ", text: $s, axis: .vertical).lineLimit(1...4)
                TextField("Bữa tối", text: $d, axis: .vertical).lineLimit(1...4)
                TextField("Lưu ý", text: $note, axis: .vertical).lineLimit(1...4)
            }
        }
        .onAppear {
            kcal = str(client.dietKcal); p = str(client.dietProtein); c = str(client.dietCarb); f = str(client.dietFat)
            water = str(client.dietWater); b = client.mealBreakfast; l = client.mealLunch; s = client.mealSnack
            d = client.mealDinner; note = client.dietNote
        }
    }
}

struct DietLogForm: View {
    let client: Client
    @Environment(\.modelContext) private var ctx
    @State private var date = Date()
    @State private var score = 0
    @State private var text = ""
    var body: some View {
        FormSheet(title: "Nhật ký ăn uống", canSave: !text.isEmpty, onSave: {
            let l = DietLog(date: date, score: score == 0 ? nil : score, text: text)
            ctx.insert(l)
            l.client = client
        }) {
            DatePicker("Ngày", selection: $date, displayedComponents: .date)
            Picker("Mức tuân thủ", selection: $score) {
                Text("–").tag(0)
                ForEach([5, 4, 3, 2, 1], id: \.self) { Text("\($0)/5").tag($0) }
            }
            TextField("Đã ăn gì / nhận xét", text: $text, axis: .vertical).lineLimit(3...8)
        }
    }
}

// MARK: - InBody

struct InBodyForm: View {
    let client: Client
    let record: InBodyRecord?
    let scanned: UIImage?
    let values: InBodyValues?
    @Environment(\.modelContext) private var ctx
    @State private var date = Date()
    @State private var w = ""
    @State private var smm = ""
    @State private var fat = ""
    @State private var pbf = ""
    @State private var bmi = ""
    @State private var vf = ""
    @State private var bmr = ""
    @State private var waist = ""
    @State private var score = ""
    @State private var note = ""
    @State private var loaded = false
    @State private var confirmDelete = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        FormSheet(title: record == nil ? "Lần đo InBody" : "Sửa lần đo", canSave: parseNumber(w) != nil, onSave: save) {
            if let scanned {
                Section {
                    Image(uiImage: scanned).resizable().scaledToFit().frame(maxHeight: 220)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    if let v = values {
                        Label(v.found > 0 ? "Đã đọc được \(v.found) chỉ số. Kiểm tra lại trước khi lưu."
                                          : "Không đọc được chỉ số nào. Thử chụp lại rõ hơn, thẳng tờ giấy, hoặc nhập tay.",
                              systemImage: v.found > 0 ? "checkmark.seal" : "exclamationmark.triangle")
                            .font(.subheadline)
                            .foregroundStyle(v.found > 0 ? Theme.ok : Theme.warn)
                    }
                }
            }
            DatePicker("Ngày đo", selection: $date, displayedComponents: .date)
            Section("Thành phần cơ thể") {
                NumField(label: "Cân nặng *", text: $w, unit: "kg")
                NumField(label: "Khối cơ xương (SMM)", text: $smm, unit: "kg")
                NumField(label: "Khối mỡ", text: $fat, unit: "kg")
                NumField(label: "Tỉ lệ mỡ (PBF)", text: $pbf, unit: "%")
                NumField(label: "BMI", text: $bmi)
                NumField(label: "Mỡ nội tạng", text: $vf, unit: "mức")
                NumField(label: "BMR", text: $bmr, unit: "kcal")
                NumField(label: "Vòng eo", text: $waist, unit: "cm")
                NumField(label: "Điểm InBody", text: $score, unit: "điểm")
            }
            Section("Ghi chú") { TextField("Ghi chú", text: $note, axis: .vertical).lineLimit(1...4) }
            if record != nil {
                Section { Button("Xoá lần đo", role: .destructive) { confirmDelete = true } }
            }
        }
        .confirmationDialog("Xoá lần đo này?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Xoá", role: .destructive) { if let record { ctx.delete(record) }; dismiss() }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            if let r = record {
                date = r.date; w = str(r.weight); smm = str(r.smm); fat = str(r.fatMass); pbf = str(r.pbf); bmi = str(r.bmi)
                vf = str(r.visceral); bmr = str(r.bmr); waist = str(r.waist); score = str(r.score); note = r.note
            } else if let v = values {
                w = str(v.weight); smm = str(v.smm); fat = str(v.fatMass); pbf = str(v.pbf); bmi = str(v.bmi)
                vf = str(v.visceral); bmr = str(v.bmr); score = str(v.score)
            }
        }
    }

    func save() {
        guard let weight = parseNumber(w) else { return }
        let r = record ?? InBodyRecord(date: date, weight: weight)
        if record == nil {
            ctx.insert(r)
            r.client = client
        }
        r.date = date; r.weight = weight; r.smm = parseNumber(smm); r.pbf = parseNumber(pbf); r.bmi = parseNumber(bmi)
        r.visceral = parseNumber(vf); r.bmr = parseNumber(bmr); r.waist = parseNumber(waist); r.score = parseNumber(score)
        r.note = note
        r.fatMass = parseNumber(fat) ?? r.pbf.map { (weight * $0).rounded() / 100 }
        let prev = client.inbody.filter { $0 !== r && $0.date < r.date }.sorted { $0.date < $1.date }.last
        r.analysis = InBodyAnalyzer.analyze(r, previous: prev, client: client)
    }
}

// MARK: - Nhắc nhở

struct ReminderForm: View {
    let client: Client
    @Environment(\.modelContext) private var ctx
    @State private var text = ""
    @State private var date = Date().adding(days: 7)
    @State private var hasTime = false
    var body: some View {
        FormSheet(title: "Thêm nhắc nhở", canSave: !text.isEmpty, onSave: {
            let r = Reminder(text: text, date: date, hasTime: hasTime)
            ctx.insert(r)
            r.client = client
            Notifier.syncAll(ctx)
        }) {
            TextField("Nội dung (đo InBody lại, nhắc gia hạn…)", text: $text, axis: .vertical).lineLimit(1...4)
            Toggle("Chọn giờ cụ thể", isOn: $hasTime)
            DatePicker("Ngày", selection: $date, displayedComponents: hasTime ? [.date, .hourAndMinute] : [.date])
            HStack {
                Button("+1 tuần") { date = Date().adding(days: 7) }.buttonStyle(.bordered).controlSize(.small)
                Button("+2 tuần") { date = Date().adding(days: 14) }.buttonStyle(.bordered).controlSize(.small)
                Button("+1 tháng") { date = Date().adding(days: 30) }.buttonStyle(.bordered).controlSize(.small)
            }
            if !hasTime { Text("Thông báo lúc 8:00 sáng ngày đó.").font(.caption).foregroundStyle(.secondary) }
        }
    }
}
