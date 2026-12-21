import SwiftUI
import SwiftData

struct AttentionItem: Identifiable {
    let id = UUID()
    let client: Client
    let text: String
    let color: Color
    var reminder: Reminder? = nil
}

func sessions(on day: Date, clients: [Client]) -> [Session] {
    clients.flatMap { $0.sessions }
        .filter { $0.date.isSameDay(day) && $0.status != SessionStatus.cancel.rawValue }
        .sorted { $0.date < $1.date }
}

func attentionItems(_ clients: [Client]) -> [AttentionItem] {
    var out: [AttentionItem] = []
    let today = Date().dayStart
    for c in clients.sorted(by: { $0.name < $1.name }) {
        if let l = c.sessionsLeft, l <= 2 {
            out.append(AttentionItem(client: c, text: l <= 0 ? "Đã hết gói tập" : "Còn \(l) buổi trong gói", color: l <= 0 ? Theme.bad : Theme.warn))
        }
        if let ib = c.latestInBody {
            let d = daysBetween(ib.date, Date())
            if d >= 30 { out.append(AttentionItem(client: c, text: "\(d) ngày chưa đo InBody", color: .secondary)) }
        } else {
            out.append(AttentionItem(client: c, text: "Chưa có số đo InBody", color: .secondary))
        }
        for r in c.reminders where !r.done && r.date.dayStart <= today {
            out.append(AttentionItem(client: c, text: r.text, color: r.date.dayStart < today ? Theme.bad : .accentColor, reminder: r))
        }
    }
    return out
}

struct TodayView: View {
    @Query private var clients: [Client]
    @AppStorage("ptName") private var ptName = ""
    @AppStorage("accent") private var accent = Theme.accents[0]
    @Environment(\.modelContext) private var ctx
    @State private var editing: Session?
    @State private var adding = false

    var body: some View {
        let today = Date()
        let list = sessions(on: today, clients: clients)
        let monday = today.mondayOfWeek
        let weekCount = (0..<7).reduce(0) { $0 + sessions(on: monday.adding(days: $1), clients: clients).count }
        let lowPkg = clients.filter { ($0.sessionsLeft ?? 99) <= 2 }.count
        let alerts = attentionItems(clients)

        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(ptName.isEmpty ? "Xin chào" : "Chào \(ptName)"), hôm nay \(today.vnShort)")
                            .font(.subheadline).opacity(0.9)
                        Text(list.isEmpty ? "Hôm nay trống lịch" : "\(list.count) buổi tập hôm nay")
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                        HStack {
                            BigNumber(value: "\(clients.count)", label: "Học viên")
                            BigNumber(value: "\(weekCount)", label: "Buổi tuần này")
                            BigNumber(value: "\(lowPkg)", label: "Gói sắp hết")
                        }
                        .padding(.top, 8)
                    }
                    .foregroundStyle(.white)
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(hex: accent), in: RoundedRectangle(cornerRadius: 20))
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }

                if clients.isEmpty {
                    Section {
                        EmptyClientsView()
                    }
                } else {
                    Section {
                        if list.isEmpty {
                            Text("Không có buổi nào. Ngày nghỉ hoặc thêm buổi mới.").foregroundStyle(.secondary)
                        }
                        ForEach(list) { s in
                            SessionRow(session: s, showClient: true) { editing = s }
                        }
                    } header: {
                        HStack {
                            Text("Lịch hôm nay")
                            Spacer()
                            Button { adding = true } label: { Label("Thêm buổi", systemImage: "plus") }
                                .font(.caption.weight(.semibold))
                        }
                    }

                    Section("Cần chú ý") {
                        if alerts.isEmpty {
                            Text("Mọi thứ ổn, không có nhắc nhở nào.").foregroundStyle(.secondary)
                        }
                        ForEach(alerts) { a in
                            HStack(spacing: 12) {
                                Avatar(client: a.client, size: 38)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(a.client.name).font(.subheadline.weight(.semibold))
                                    Chip(text: a.text, color: a.color)
                                }
                                Spacer()
                                if let r = a.reminder {
                                    Button {
                                        r.done = true
                                        Notifier.syncAll(ctx)
                                    } label: {
                                        Image(systemName: "circle").font(.title2)
                                    }
                                    .buttonStyle(.borderless)
                                } else {
                                    NavigationLink("", value: a.client).frame(width: 20)
                                }
                            }
                        }
                    }

                    Section("7 ngày tới") {
                        let up = clients.flatMap { $0.sessions }
                            .filter { $0.status == SessionStatus.planned.rawValue && $0.date > today.dayStart.adding(days: 1) && $0.date < today.dayStart.adding(days: 8) }
                            .sorted { $0.date < $1.date }
                        if up.isEmpty { Text("Chưa có buổi nào.").foregroundStyle(.secondary) }
                        ForEach(up.prefix(10)) { s in
                            SessionRow(session: s, showClient: true, showDate: true) { editing = s }
                        }
                    }
                }
            }
            .navigationTitle("Hôm nay")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Client.self) { ClientDetailView(client: $0) }
            .sheet(item: $editing) { s in SessionForm(client: s.client, session: s) }
            .sheet(isPresented: $adding) { SessionForm(client: nil, session: nil) }
        }
    }
}

struct SessionRow: View {
    let session: Session
    var showClient: Bool = true
    var showDate: Bool = false
    var onEdit: () -> Void
    @Environment(\.modelContext) private var ctx

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text(session.date.hm).font(.system(.title3, design: .rounded).weight(.bold))
                if showDate { Text(session.date.vnShort).font(.caption2).foregroundStyle(.secondary) }
            }
            .frame(width: 64, alignment: .leading)
            if showClient, let c = session.client { Avatar(client: c, size: 36) }
            VStack(alignment: .leading, spacing: 2) {
                Text(showClient ? (session.client?.name ?? "") : session.date.vnShort)
                    .font(.subheadline.weight(.semibold))
                Text((session.focus.isEmpty ? "Buổi tập" : session.focus) + " · \(session.duration) phút")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            switch session.statusEnum {
            case .done: Chip(text: "Đã tập", color: Theme.ok)
            case .cancel: Chip(text: "Huỷ")
            case .planned:
                if session.date < Date().dayStart {
                    Chip(text: "Chưa ghi nhận", color: Theme.warn)
                }
                Button {
                    session.status = SessionStatus.done.rawValue
                    Notifier.syncAll(ctx)
                } label: {
                    Label("Xong", systemImage: "checkmark").font(.caption.weight(.bold))
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { onEdit() }
        .swipeActions {
            Button(role: .destructive) {
                ctx.delete(session)
                Notifier.syncAll(ctx)
            } label: { Label("Xoá", systemImage: "trash") }
            if session.statusEnum == .planned {
                Button { session.status = SessionStatus.cancel.rawValue } label: { Label("Huỷ", systemImage: "xmark") }
                    .tint(.gray)
            }
        }
    }
}

struct EmptyClientsView: View {
    @Environment(\.modelContext) private var ctx
    @State private var adding = false
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "figure.strengthtraining.traditional").font(.system(size: 44)).foregroundStyle(.tint)
            Text("Chưa có học viên nào").font(.title3.bold())
            Text("Thêm học viên đầu tiên để theo dõi lịch tập, mức tạ, InBody và chế độ ăn.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button { adding = true } label: { Label("Thêm học viên", systemImage: "plus").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent)
            Button("Dùng thử với dữ liệu mẫu") { SampleData.insert(ctx) }
                .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .sheet(isPresented: $adding) { ClientForm(client: nil) }
    }
}
