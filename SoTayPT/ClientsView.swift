import SwiftUI
import SwiftData

struct ClientsView: View {
    @Query(sort: \Client.name) private var clients: [Client]
    @State private var search = ""
    @State private var adding = false

    var filtered: [Client] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return clients }
        return clients.filter { ($0.name + " " + $0.goal + " " + $0.phone).lowercased().contains(q) }
    }

    var body: some View {
        NavigationStack {
            List {
                if clients.isEmpty {
                    EmptyClientsView()
                }
                ForEach(filtered) { c in
                    NavigationLink(value: c) { ClientRow(client: c) }
                }
            }
            .searchable(text: $search, prompt: "Tìm theo tên, mục tiêu, SĐT")
            .navigationTitle("Học viên (\(clients.count))")
            .navigationDestination(for: Client.self) { ClientDetailView(client: $0) }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { adding = true } label: { Image(systemName: "plus.circle.fill").font(.title2) }
                }
            }
            .sheet(isPresented: $adding) { ClientForm(client: nil) }
        }
    }
}

struct ClientRow: View {
    let client: Client
    var body: some View {
        HStack(spacing: 12) {
            Avatar(client: client)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(client.name).font(.headline)
                    if client.isSample { Chip(text: "mẫu") }
                }
                Text(client.goal.isEmpty ? "Chưa đặt mục tiêu" : client.goal)
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                if let n = client.nextSession {
                    Text("Buổi tới: \(n.date.vnShort) \(n.date.hm)").font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Chưa có lịch").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if let l = client.sessionsLeft {
                Chip(text: "\(l) buổi", color: l <= 0 ? Theme.bad : (l <= 2 ? Theme.warn : .secondary))
            }
        }
        .padding(.vertical, 2)
    }
}
