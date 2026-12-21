import SwiftUI
import SwiftData
import PhotosUI
import VisionKit

struct ScanPayload: Identifiable {
    let id = UUID()
    let image: UIImage?
    let values: InBodyValues?
}

// MARK: - InBody

struct InBodySection: View {
    let client: Client
    @State private var metric: InBodyMetric = .weight
    @State private var showScanner = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var showPicker = false
    @State private var reading = false
    @State private var payload: ScanPayload?
    @State private var editing: InBodyRecord?

    var body: some View {
        let list = client.inbodySorted
        let last = list.last
        let first = list.first
        VStack(alignment: .leading, spacing: 14) {
            Card {
                Text("Thêm lần đo").font(.headline)
                Text("Chụp tờ kết quả InBody, app tự đọc các chỉ số rồi bạn kiểm tra lại trước khi lưu.")
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button {
                        if VNDocumentCameraViewController.isSupported { showScanner = true } else { showPicker = true }
                    } label: { Label("Quét tờ InBody", systemImage: "doc.viewfinder").frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent)
                    Menu {
                        Button { showPicker = true } label: { Label("Chọn ảnh có sẵn", systemImage: "photo") }
                        Button { payload = ScanPayload(image: nil, values: nil) } label: { Label("Nhập tay", systemImage: "keyboard") }
                    } label: { Image(systemName: "ellipsis.circle").font(.title2) }
                }
                if reading {
                    HStack { ProgressView(); Text("Đang đọc tờ kết quả…").font(.subheadline) }
                }
            }

            if let last {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    kpi(.weight, last, first)
                    kpi(.smm, last, first)
                    kpi(.pbf, last, first)
                    kpi(.visceral, last, first)
                }
                if !last.analysis.isEmpty {
                    Card(title: "Nhận xét lần đo \(last.date.vnFull)") {
                        Text(last.analysis).font(.subheadline)
                        Text("Nhận xét tự động theo ngưỡng tham khảo, không thay thế tư vấn y khoa.")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }
                Card(title: "Biểu đồ theo thời gian") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(InBodyMetric.allCases) { m in
                                Button(m.label) { metric = m }
                                    .buttonStyle(.bordered).controlSize(.small)
                                    .tint(m == metric ? .accentColor : .secondary)
                            }
                        }
                    }
                    LineChartView(points: list.compactMap { r in r.value(metric).map { DayValue(date: r.date, value: $0) } },
                                  unit: metric.unit)
                }
                Card(title: "Lịch sử đo") {
                    Grid(alignment: .trailing, horizontalSpacing: 8, verticalSpacing: 8) {
                        GridRow {
                            Text("Ngày").gridColumnAlignment(.leading)
                            Text("Cân"); Text("Cơ"); Text("Mỡ %"); Text("NT"); Text("")
                        }
                        .font(.caption).foregroundStyle(.secondary)
                        ForEach(list.reversed()) { r in
                            GridRow {
                                Text(r.date.vnFull)
                                Text(fmt(r.weight)); Text(fmt(r.smm)); Text(fmt(r.pbf)); Text(fmt(r.visceral, 0))
                                Button { editing = r } label: { Image(systemName: "pencil") }
                            }
                            .font(.subheadline)
                        }
                    }
                }
            } else {
                Card { Text("Chưa có số đo. Quét tờ InBody hoặc nhập tay để theo dõi cân nặng, cơ, mỡ theo thời gian.").foregroundStyle(.secondary) }
            }
        }
        .fullScreenCover(isPresented: $showScanner) {
            DocumentScanner { img in
                showScanner = false
                if let img { process(img) }
            }
            .ignoresSafeArea()
        }
        .photosPicker(isPresented: $showPicker, selection: $pickerItem, matching: .images)
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            pickerItem = nil
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                    process(img)
                }
            }
        }
        .sheet(item: $payload) { p in InBodyForm(client: client, record: nil, scanned: p.image, values: p.values) }
        .sheet(item: $editing) { r in InBodyForm(client: client, record: r, scanned: nil, values: nil) }
    }

    func process(_ img: UIImage) {
        reading = true
        Task {
            let small = img.resized(maxSide: 2400)
            let (vals, _) = await InBodyReader.read(small)
            await MainActor.run {
                reading = false
                payload = ScanPayload(image: small, values: vals)
            }
        }
    }

    func kpi(_ m: InBodyMetric, _ last: InBodyRecord, _ first: InBodyRecord?) -> some View {
        var delta: String? = nil
        var good = true
        if let first, first !== last, let a = last.value(m), let b = first.value(m), a != b {
            delta = signed(a - b)
            good = (m == .smm || m == .bmr) ? a > b : a < b
        }
        let label = m.label + (m.unit.isEmpty ? "" : " (\(m.unit))")
        return KPI(value: fmt(last.value(m), m == .visceral ? 0 : 1), label: label, delta: delta, deltaGood: good)
    }
}

// MARK: - Ảnh

struct PhotoSection: View {
    let client: Client
    @Environment(\.modelContext) private var ctx
    @State private var items: [PhotosPickerItem] = []
    @State private var label = "Trước"
    @State private var viewing: ProgressPhoto?

    var body: some View {
        let photos = client.photos.sorted { $0.date < $1.date }
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("\(photos.count) ảnh").font(.title3.bold())
                Spacer()
                Picker("Góc chụp", selection: $label) {
                    ForEach(["Trước", "Nghiêng", "Sau", "Khác"], id: \.self) { Text($0) }
                }
                PhotosPicker(selection: $items, maxSelectionCount: 10, matching: .images) {
                    Label("Thêm ảnh", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent).controlSize(.small)
            }
            if photos.count > 1, let a = photos.first, let b = photos.last {
                Card(title: "Trước – Sau") {
                    HStack(alignment: .top, spacing: 8) {
                        compareImage(a, caption: "\(a.date.vnFull) · \(a.label)")
                        compareImage(b, caption: "\(b.date.vnFull) · sau \(daysBetween(a.date, b.date)) ngày")
                    }
                }
            }
            if photos.isEmpty {
                Card { Text("Chưa có ảnh. Chụp định kỳ cùng góc, cùng ánh sáng để so sánh.").foregroundStyle(.secondary) }
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
                    ForEach(photos.reversed()) { p in
                        Button { viewing = p } label: {
                            ZStack(alignment: .bottomLeading) {
                                thumb(p).frame(height: 140).frame(maxWidth: .infinity).clipped()
                                Text(p.date.dm).font(.caption2.bold()).padding(4)
                                    .background(.black.opacity(0.55), in: Capsule()).foregroundStyle(.white).padding(5)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
            }
        }
        .onChange(of: items) { _, picked in
            guard !picked.isEmpty else { return }
            let chosen = picked
            items = []
            Task {
                for it in chosen {
                    if let data = try? await it.loadTransferable(type: Data.self), let img = UIImage(data: data),
                       let jpg = img.resized(maxSide: 1600).jpegData(compressionQuality: 0.82) {
                        await MainActor.run {
                            let p = ProgressPhoto(date: Date(), label: label, imageData: jpg)
                            ctx.insert(p)
                            p.client = client
                        }
                    }
                }
            }
        }
        .sheet(item: $viewing) { p in PhotoViewer(photo: p) }
    }

    func thumb(_ p: ProgressPhoto) -> some View {
        Group {
            if let ui = UIImage(data: p.imageData) {
                Image(uiImage: ui).resizable().scaledToFill()
            } else {
                Color.gray.opacity(0.2)
            }
        }
    }

    func compareImage(_ p: ProgressPhoto, caption: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            thumb(p).frame(height: 220).frame(maxWidth: .infinity).clipped()
                .clipShape(RoundedRectangle(cornerRadius: 12))
            Text(caption).font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct PhotoViewer: View {
    let photo: ProgressPhoto
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()
    @State private var confirm = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if let ui = UIImage(data: photo.imageData) {
                    Image(uiImage: ui).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 12))
                }
                DatePicker("Ngày chụp", selection: $date, displayedComponents: .date)
                Spacer()
            }
            .padding()
            .navigationTitle(photo.label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Đóng") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") { photo.date = date; dismiss() }
                }
                ToolbarItem(placement: .bottomBar) {
                    Button(role: .destructive) { confirm = true } label: { Label("Xoá ảnh", systemImage: "trash") }
                }
            }
            .onAppear { date = photo.date }
            .confirmationDialog("Xoá ảnh này?", isPresented: $confirm, titleVisibility: .visible) {
                Button("Xoá", role: .destructive) { ctx.delete(photo); dismiss() }
            }
        }
    }
}
