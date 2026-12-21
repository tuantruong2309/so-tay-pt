import Foundation
import UIKit
import Vision
import VisionKit
import SwiftUI

/// Các chỉ số đọc được từ tờ kết quả InBody.
struct InBodyValues {
    var weight: Double?
    var smm: Double?
    var fatMass: Double?
    var pbf: Double?
    var bmi: Double?
    var visceral: Double?
    var bmr: Double?
    var score: Double?
    var found: Int {
        [weight, smm, fatMass, pbf, bmi, visceral, bmr, score].compactMap { $0 }.count
    }
}

struct OCRLine {
    let text: String
    let folded: String
    let box: CGRect   // toạ độ chuẩn hoá của Vision, gốc ở góc dưới trái
}

enum InBodyReader {
    /// Nhận dạng chữ trên ảnh ngay trên máy (Apple Vision) rồi tách các chỉ số.
    static func read(_ image: UIImage) async -> (InBodyValues, [String]) {
        guard let cg = image.cgImage else { return (InBodyValues(), []) }
        let orientation = CGImagePropertyOrientation(image.imageOrientation)
        let lines: [OCRLine] = await Task.detached(priority: .userInitiated) {
            let req = VNRecognizeTextRequest()
            req.recognitionLevel = .accurate
            req.usesLanguageCorrection = false
            if #available(iOS 16.0, *) { req.automaticallyDetectsLanguage = true }
            let handler = VNImageRequestHandler(cgImage: cg, orientation: orientation, options: [:])
            try? handler.perform([req])
            let obs = req.results ?? []
            return obs.compactMap { o -> OCRLine? in
                guard let t = o.topCandidates(1).first?.string else { return nil }
                return OCRLine(text: t, folded: InBodyReader.fold(t), box: o.boundingBox)
            }
        }.value
        return (parse(lines), lines.map(\.text))
    }

    static func fold(_ s: String) -> String {
        s.replacingOccurrences(of: "đ", with: "d").replacingOccurrences(of: "Đ", with: "D")
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
            .lowercased()
    }

    struct Spec {
        let key: WritableKeyPath<InBodyValues, Double?>
        let labels: [String]
        let exclude: [String]
        let range: ClosedRange<Double>
    }

    static let specs: [Spec] = [
        Spec(key: \.pbf, labels: ["percent body fat", "pbf", "ty le mo", "ti le mo", "phan tram mo"],
             exclude: ["control", "kiem soat"], range: 3...70),
        Spec(key: \.smm, labels: ["skeletal muscle mass", "smm", "khoi luong co xuong", "luong co xuong", "co xuong"],
             exclude: ["control", "kiem soat", "dieu chinh"], range: 8...80),
        Spec(key: \.fatMass, labels: ["body fat mass", "khoi luong mo", "luong mo co the", "khoi mo"],
             exclude: ["percent", "ty le", "ti le", "pbf", "visceral", "noi tang", "control", "kiem soat", "dieu chinh"],
             range: 1...150),
        Spec(key: \.visceral, labels: ["visceral fat", "mo noi tang"], exclude: ["area", "dien tich"], range: 1...30),
        Spec(key: \.bmr, labels: ["basal metabolic", "bmr", "trao doi chat co ban", "chuyen hoa co ban"],
             exclude: [], range: 700...4000),
        Spec(key: \.bmi, labels: ["body mass index", "bmi", "chi so khoi"], exclude: [], range: 10...60),
        Spec(key: \.score, labels: ["inbody score", "diem inbody", "diem so"], exclude: [], range: 30...100),
        Spec(key: \.weight, labels: ["weight", "can nang", "trong luong"],
             exclude: ["control", "target", "muc tieu", "kiem soat", "dieu chinh", "lean", "fat free", "chuan", "standard", "ideal"],
             range: 25...250),
    ]

    static func parse(_ lines: [OCRLine]) -> InBodyValues {
        var v = InBodyValues()
        // Đọc từ trên xuống
        let sorted = lines.sorted { $0.box.midY > $1.box.midY }
        for spec in specs {
            outer: for line in sorted {
                guard let label = spec.labels.first(where: { line.folded.contains($0) }),
                      !spec.exclude.contains(where: { line.folded.contains($0) }) else { continue }
                // 1) số nằm ngay sau nhãn trên cùng dòng
                if let r = line.folded.range(of: label) {
                    let tail = String(line.folded[r.upperBound...])
                    for n in numbers(in: tail) where spec.range.contains(n) {
                        v[keyPath: spec.key] = n
                        break outer
                    }
                }
                // 2) số ở các ô bên phải cùng hàng
                let h = line.box.height
                let neighbours = sorted.filter { o in
                    o.box.minX > line.box.minX + 0.01 &&
                    abs(o.box.midY - line.box.midY) < max(h, o.box.height) * 0.6
                }.sorted { $0.box.minX < $1.box.minX }
                for o in neighbours {
                    if let n = numbers(in: o.folded).first(where: { spec.range.contains($0) }) {
                        v[keyPath: spec.key] = n
                        break outer
                    }
                }
            }
        }
        if v.fatMass == nil, let w = v.weight, let p = v.pbf { v.fatMass = (w * p).rounded() / 100 }
        return v
    }

    static let numberRegex = try! NSRegularExpression(pattern: "\\d{1,4}(?:[.,]\\d{1,2})?")

    static func numbers(in s: String) -> [Double] {
        let ns = s as NSString
        return numberRegex.matches(in: s, range: NSRange(location: 0, length: ns.length)).compactMap {
            Double(ns.substring(with: $0.range).replacingOccurrences(of: ",", with: "."))
        }
    }
}

extension CGImagePropertyOrientation {
    init(_ o: UIImage.Orientation) {
        switch o {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        case .upMirrored: self = .upMirrored
        case .downMirrored: self = .downMirrored
        case .leftMirrored: self = .leftMirrored
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}

/// Máy quét tài liệu của iOS: tự căn mép tờ giấy, làm phẳng ảnh.
struct DocumentScanner: UIViewControllerRepresentable {
    var onFinish: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let vc = VNDocumentCameraViewController()
        vc.delegate = context.coordinator
        return vc
    }
    func updateUIViewController(_ vc: VNDocumentCameraViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let onFinish: (UIImage?) -> Void
        init(onFinish: @escaping (UIImage?) -> Void) { self.onFinish = onFinish }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            onFinish(scan.pageCount > 0 ? scan.imageOfPage(at: 0) : nil)
        }
        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { onFinish(nil) }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) { onFinish(nil) }
    }
}

// MARK: - Phân tích tự động

enum InBodyAnalyzer {
    /// Nhận xét theo quy tắc, so với lần đo trước. Không thay thế tư vấn y khoa.
    static func analyze(_ cur: InBodyRecord, previous prev: InBodyRecord?, client: Client) -> String {
        var out: [String] = []
        let female = client.isFemale

        if let p = cur.pbf {
            let (lo, hi, high) = female ? (18.0, 28.0, 33.0) : (10.0, 20.0, 25.0)
            if p < lo { out.append("Tỉ lệ mỡ \(fmt(p))%: thấp hơn mức chuẩn (\(fmt(lo))–\(fmt(hi))%).") }
            else if p <= hi { out.append("Tỉ lệ mỡ \(fmt(p))%: trong mức chuẩn (\(fmt(lo))–\(fmt(hi))%).") }
            else if p <= high { out.append("Tỉ lệ mỡ \(fmt(p))%: hơi cao so với mức chuẩn \(fmt(lo))–\(fmt(hi))%.") }
            else { out.append("Tỉ lệ mỡ \(fmt(p))%: cao, nên ưu tiên giảm mỡ.") }
        }
        let bmi = cur.bmi ?? client.height.map { cur.weight / pow($0 / 100, 2) }
        if let b = bmi {
            let cat = b < 18.5 ? "thiếu cân" : b < 23 ? "bình thường" : b < 25 ? "thừa cân" : "béo phì"
            out.append("BMI \(fmt(b)): \(cat) (theo chuẩn châu Á).")
        }
        if let vf = cur.visceral {
            out.append(vf >= 10 ? "Mỡ nội tạng mức \(fmt(vf, 0)): cao (≥10), cần giảm, nên kết hợp cardio và kiểm soát đường/rượu bia."
                                : "Mỡ nội tạng mức \(fmt(vf, 0)): an toàn (<10).")
        }

        if let prev {
            let days = max(1, daysBetween(prev.date, cur.date))
            let weeks = Double(days) / 7
            let dw = cur.weight - prev.weight
            var line = "So với lần đo \(prev.date.vnFull) (\(days) ngày): cân nặng \(signed(dw)) kg"
            var dSmm: Double? = nil
            var dFat: Double? = nil
            if let a = cur.smm, let b = prev.smm { dSmm = a - b; line += ", cơ \(signed(a - b)) kg" }
            if let a = cur.fatMass, let b = prev.fatMass { dFat = a - b; line += ", mỡ \(signed(a - b)) kg" }
            if let a = cur.pbf, let b = prev.pbf { line += ", tỉ lệ mỡ \(signed(a - b))%" }
            out.append(line + ".")

            if let s = dSmm, let f = dFat {
                if f < -0.3 && s >= -0.2 { out.append("Rất tốt: giảm mỡ mà vẫn giữ hoặc tăng cơ.") }
                else if f < 0 && s < -0.5 { out.append("Giảm cả mỡ lẫn cơ: nên tăng đạm (khoảng 1,6–2 g/kg) và giữ cường độ tạ.") }
                else if f > 0.5 && s > 0.3 { out.append("Tăng cả cơ và mỡ: xem lại lượng calo nếu mục tiêu là tăng cơ nạc.") }
                else if f > 0.5 { out.append("Mỡ tăng: rà lại nhật ký ăn uống và mức vận động ngoài giờ tập.") }
                else if s > 0.3 { out.append("Cơ tăng tốt, mỡ ổn định.") }
            }
            if weeks >= 1 {
                let pct = abs(dw) / prev.weight * 100 / weeks
                if dw < 0 && pct > 1 {
                    out.append("Tốc độ giảm cân khoảng \(fmt(pct))%/tuần: hơi nhanh, dễ mất cơ. Mức an toàn thường 0,5–1%/tuần.")
                }
            }
        } else {
            out.append("Đây là lần đo đầu tiên, dùng làm mốc so sánh cho các lần sau.")
        }
        return out.map { "• " + $0 }.joined(separator: "\n")
    }
}
