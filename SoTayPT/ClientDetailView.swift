import SwiftUI
import SwiftData

enum ClientTab: String, CaseIterable, Identifiable {
    case overview = "Tổng quan"
    case schedule = "Lịch tập"
    case lift = "Mức tạ"
    case diet = "Dinh dưỡng"
    case inbody = "InBody"
    case photo = "Ảnh"
    case reminder = "Nhắc nhở"
    var id: String { rawValue }
}

struct ClientDetailView: View {
    let client: Client
    @AppStorage("accent") private var accent = Theme.accents[0]
    @State private var tab: ClientTab = .overview
    @State private var editing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(ClientTab.allCases) { t in
                            Button { tab = t } label: {
                                Text(t.rawValue)
                                    .font(.subheadline.weight(tab == t ? .semibold : .regular))
                                    .padding(.horizontal, 14).padding(.vertical, 8)
                                    .background(tab == t ? Color.primary : Color(.secondarySystemBackground), in: Capsule())
                                    .foregroundStyle(tab == t ? Color(.systemBackground) : Color.primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                Group {
                    switch tab {
                    case .overview: OverviewSection(client: client)
                    case .schedule: ScheduleSection(client: client)
                    case .lift: LiftSection(client: client)
                    case .diet: DietSection(client: client)
                    case .inbody: InBodySection(client: client)
                    case .photo: PhotoSection(client: client)
                    case .reminder: ReminderSection(client: client)
                    }
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(client.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Sửa") { editing = true }
        }
        .sheet(isPresented: $editing) { ClientForm(client: client) }
    }

    var header: some View {
        let ib = client.latestInBody
        let f = client.firstInBody
        var wDelta = ""
        var pDelta = ""
        if let ib, let f, ib !== f {
            wDelta = " · " + signed(ib.weight - f.weight)
            if let a = ib.pbf, let b = f.pbf { pDelta = " · " + signed(a - b) }
        }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Avatar(client: client, size: 52)
                VStack(alignment: .leading) {
                    Text(client.name).font(.title2.bold())
                    Text(client.goal.isEmpty ? "Học viên" : client.goal).font(.subheadline).opacity(0.9)
                }
            }
            HStack {
                BigNumber(value: fmt(ib?.weight), label: "Cân nặng (kg)" + wDelta)
                BigNumber(value: fmt(ib?.pbf), label: "Mỡ (%)" + pDelta)
                BigNumber(value: client.sessionsLeft.map { "\($0)" } ?? "–", label: "Buổi còn lại")
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: accent), in: RoundedRectangle(cornerRadius: 20))
    }
}

struct Card<Content: View>: View {
    var title: String? = nil
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title { Text(title).font(.headline) }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}

struct SectionHeader: View {
    let title: String
    var action: String? = nil
    var onAction: () -> Void = {}
    var body: some View {
        HStack {
            Text(title).font(.title3.bold())
            Spacer()
            if let action {
                Button(action: onAction) { Label(action, systemImage: "plus") }
                    .buttonStyle(.borderedProminent).controlSize(.small)
            }
        }
        .padding(.top, 4)
    }
}

// MARK: - Tổng quan

struct OverviewSection: View {
    let client: Client
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @State private var renew = false
    @State private var confirmDelete = false
    @State private var editingSession: Session?
    @State private var addSession = false

    var body: some View {
        VStack(spacing: 14) {
            Card(title: "Gói tập") {
                if let total = client.pkgTotal, total > 0 {
                    let used = client.usedSessions
                    HStack {
                        Text("\(used)").font(.system(size: 30, weight: .bold, design: .rounded))
                        Text("/ \(total) buổi đã tập").foregroundStyle(.secondary)
                        Spacer()
                        let l = total - used
                        Chip(text: "Còn \(l)", color: l <= 0 ? Theme.bad : (l <= 2 ? Theme.warn : Theme.ok))
                    }
                    ProgressView(value: min(1, Double(used) / Double(total)))
                    Text("Tính từ \(client.pkgStart.vnFull)" + (client.pkgPrice.isEmpty ? "" : " · Giá: \(client.pkgPrice)"))
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Gia hạn gói mới") { renew = true }.buttonStyle(.bordered)
                } else {
                    Text("Chưa thiết lập gói. Bấm Sửa ở góc trên để thêm số buổi.").foregroundStyle(.secondary)
                }
            }
            Card(title: "Buổi tiếp theo") {
                if let n = client.nextSession {
                    SessionRow(session: n, showClient: false) { editingSession = n }
                } else {
                    Button { addSession = true } label: { Label("Thêm buổi tập", systemImage: "plus") }
                }
            }
            Card(title: "Thông tin") {
                info("Điện thoại", client.phone)
                info("Giới tính", client.gender)
                info("Tuổi", client.age.map { "\($0)" } ?? "")
                info("Chiều cao", client.height.map { fmt($0) + " cm" } ?? "")
                info("Bắt đầu tập", client.startDate.vnFull)
                if !client.health.isEmpty {
                    Text("Chấn thương / lưu ý sức khoẻ").font(.subheadline.bold()).padding(.top, 4)
                    Text(client.health).font(.subheadline)
                }
                if !client.notes.isEmpty {
                    Text("Ghi chú").font(.subheadline.bold()).padding(.top, 4)
                    Text(client.notes).font(.subheadline)
                }
            }
            Button(role: .destructive) { confirmDelete = true } label: {
                Label("Xoá học viên", systemImage: "trash").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .sheet(isPresented: $renew) { RenewForm(client: client) }
        .sheet(item: $editingSession) { SessionForm(client: client, session: $0) }
        .sheet(isPresented: $addSession) { SessionForm(client: client, session: nil) }
        .confirmationDialog("Xoá \(client.name) và toàn bộ dữ liệu (lịch, InBody, ảnh…)? Không thể hoàn tác.",
                            isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Xoá vĩnh viễn", role: .destructive) {
                dismiss()
                ctx.delete(client)
                Notifier.syncAll(ctx)
            }
        }
    }

    @ViewBuilder func info(_ k: String, _ v: String) -> some View {
        if !v.isEmpty {
            HStack(alignment: .top) {
                Text(k).foregroundStyle(.secondary).frame(width: 110, alignment: .leading)
                Text(v)
                Spacer()
            }
            .font(.subheadline)
        }
    }
}

// MARK: - Lịch tập

struct ScheduleSection: View {
    let client: Client
    @State private var adding = false
    @State private var editing: Session?

    var body: some View {
        let today = Date().dayStart
        let up = client.sessions.filter { $0.date >= today && $0.status == SessionStatus.planned.rawValue }.sorted { $0.date < $1.date }
        let past = client.sessions.filter { !($0.date >= today && $0.status == SessionStatus.planned.rawValue) }.sorted { $0.date > $1.date }
        let done = client.sessions.filter { $0.status == SessionStatus.done.rawValue }.count
        let cancel = client.sessions.filter { $0.status == SessionStatus.cancel.rawValue }.count
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Chip(text: "\(done) buổi đã tập", color: Theme.ok)
                Chip(text: "\(cancel) huỷ")
                Spacer()
                Button { adding = true } label: { Label("Thêm lịch", systemImage: "plus") }
                    .buttonStyle(.borderedProminent).controlSize(.small)
            }
            Card(title: "Sắp tới") {
                if up.isEmpty { Text("Chưa có lịch sắp tới.").foregroundStyle(.secondary) }
                ForEach(up) { s in
                    SessionRow(session: s, showClient: false) { editing = s }
                    Divider()
                }
            }
            Card(title: "Đã qua") {
                if past.isEmpty { Text("Chưa có buổi nào.").foregroundStyle(.secondary) }
                ForEach(past.prefix(40)) { s in
                    SessionRow(session: s, showClient: false) { editing = s }
                    Divider()
                }
            }
        }
        .sheet(isPresented: $adding) { SessionForm(client: client, session: nil) }
        .sheet(item: $editing) { SessionForm(client: client, session: $0) }
    }
}

// MARK: - Nhắc nhở

struct ReminderSection: View {
    let client: Client
    @Environment(\.modelContext) private var ctx
    @State private var adding = false

    var body: some View {
        let today = Date().dayStart
        let rs = client.reminders.sorted { ($0.done ? 1 : 0, $0.date) < ($1.done ? 1 : 0, $1.date) }
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "\(rs.filter { !$0.done }.count) việc cần làm", action: "Thêm") { adding = true }
            Card {
                if rs.isEmpty {
                    Text("Ví dụ: đo InBody lại, nhắc đóng phí, đổi giáo án, chúc mừng sinh nhật.").foregroundStyle(.secondary)
                }
                ForEach(rs) { r in
                    HStack(spacing: 12) {
                        Button {
                            r.done.toggle()
                            Notifier.syncAll(ctx)
                        } label: {
                            Image(systemName: r.done ? "checkmark.circle.fill" : "circle")
                                .font(.title2).foregroundStyle(r.done ? Theme.ok : .secondary)
                        }
                        .buttonStyle(.plain)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.text).strikethrough(r.done).opacity(r.done ? 0.5 : 1)
                            let overdue = !r.done && r.date.dayStart < today
                            Text(r.date.vnShort + (r.hasTime ? " · \(r.date.hm)" : "") + (overdue ? " · quá hạn" : ""))
                                .font(.caption).foregroundStyle(overdue ? Theme.bad : .secondary)
                        }
                        Spacer()
                        Button(role: .destructive) {
                            ctx.delete(r)
                            Notifier.syncAll(ctx)
                        } label: { Image(systemName: "trash") }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                    }
                    Divider()
                }
            }
        }
        .sheet(isPresented: $adding) { ReminderForm(client: client) }
    }
}
