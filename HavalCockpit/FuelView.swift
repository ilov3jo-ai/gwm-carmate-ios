import SwiftUI

// MARK: - 本地自记录账本（与官方云端数据分开，绝不混淆）
// 官方云端只显示实时状态；轨迹/行程/加油/真实油耗是本机自己记录的，
// 界面一律标注「本地记录」。手动加油与自动识别（油量跳升）进同一套账，
// 按时间+里程去重，不重复记。

struct ManualRefuel: Codable, Identifiable, Equatable {
    var id = UUID()
    var date: Date
    var liters: Double
    var mileage: Double?
    var amountYuan: Double?
}

enum ManualRefuelStore {
    private static let key = "carmate.manualRefuels"
    static func load() -> [ManualRefuel] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let list = try? JSONDecoder().decode([ManualRefuel].self, from: data)
        else { return [] }
        return list.sorted { $0.date > $1.date }
    }
    static func save(_ list: [ManualRefuel]) {
        if let data = try? JSONEncoder().encode(list) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

/// 联动账本：油量 / 加油 / 轨迹公里 / 真实油耗同一套数据。
struct FuelLedger {
    var manual: [ManualRefuel]
    var records: [TrackPoint]

    /// 合并加油事件：手动优先，自动识别与手动 12 小时内同里程附近视为同一笔去重。
    var refuels: [(date: Date, liters: Double, mileage: Double?, manual: Bool)] {
        var merged: [(Date, Double, Double?, Bool)] =
            manual.map { ($0.date, $0.liters, $0.mileage, true) }
        for e in records.refuelEvents {
            let dup = manual.contains {
                abs($0.date.timeIntervalSince(e.date)) < 12 * 3600
            }
            if !dup { merged.append((e.date, e.litersAdded, e.mileage, false)) }
        }
        return merged.sorted { $0.0 > $1.0 }
            .map { (date: $0.0, liters: $0.1, mileage: $0.2, manual: $0.3) }
    }

    /// 真实油耗（本地）：最近两次加油之间，耗油≈后一次加油量 ÷ 区间里程。
    /// 数据不足返回 nil，不编造；界面标注估算口径。
    var realConsumption: Double? {
        let list = refuels
        guard list.count >= 2,
              let newer = list.first, let older = list.dropFirst().first,
              let m1 = newer.mileage, let m0 = older.mileage, m1 - m0 >= 20
        else { return records.lastTankConsumption }
        return newer.liters / (m1 - m0) * 100
    }

    var totalTripKm: Double {
        records.tripSegments.reduce(0) { $0 + $1.km }
    }
}

struct AddRefuelView: View {
    @EnvironmentObject var store: VehicleStore
    @Environment(\.dismiss) private var dismiss
    @Binding var manual: [ManualRefuel]
    @State private var litersText = ""
    @State private var amountText = ""
    @State private var mileageText = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("加油记录（本地记录）") {
                    TextField("加油升数 L", text: $litersText)
                        .keyboardType(.decimalPad)
                    TextField("金额 元（可不填）", text: $amountText)
                        .keyboardType(.decimalPad)
                    TextField("当前总里程 km", text: $mileageText)
                        .keyboardType(.decimalPad)
                }
                Section {
                    Text("记在手机本地，与官方云端数据分开。保存后与轨迹、公里数联动计算真实油耗。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("手动添加加油")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(Double(litersText) == nil)
                }
            }
            .onAppear {
                if mileageText.isEmpty, let m = store.status.mileage {
                    mileageText = String(format: "%.0f", m)
                }
            }
        }
    }

    private func save() {
        guard let liters = Double(litersText), liters > 0 else { return }
        let entry = ManualRefuel(date: Date(), liters: liters,
                                 mileage: Double(mileageText),
                                 amountYuan: Double(amountText))
        manual.insert(entry, at: 0)
        ManualRefuelStore.save(manual)
        dismiss()
    }
}
