import Foundation

struct VehicleStatus {
    var plate = "—"
    var modelName = "我的车辆"
    var vinMasked = ""
    var locked: Bool? = nil
    var engineOn: Bool? = nil
    var gear: String? = nil
    var windowsClosed: Bool? = nil
    /// 四窗是否已关，与胎压数组同序：0 左前 / 1 右前 / 2 左后 / 3 右后。
    /// 云端未返回该窗状态时为 nil，界面显示“未知”，绝不猜测。
    var windowStates: [Bool?] = [nil, nil, nil, nil]
    var sunroofClosed: Bool? = nil
    var doorsClosed: Bool? = nil
    var rangeKm: Double? = nil
    var fuelL: Double? = nil
    var fuelGauge: Int? = nil
    var avgFuel: Double? = nil
    var mileage: Double? = nil
    var batteryPercent: Double? = nil
    var cabinTemp: Double? = nil
    var tires: [Double?] = [nil, nil, nil, nil]
    var tireTemps: [Double?] = [nil, nil, nil, nil]
    var latitude: Double? = nil
    var longitude: Double? = nil
    var updated = "尚未同步"
    var hasData = false
}

struct Trip: Identifiable { let id = UUID(); var time: String; var detail: String; var km: Double; var score: Int }
struct FuelRecord: Identifiable { let id = UUID(); var day: String; var month: String; var station: String; var amount: Int; var detail: String; var consumption: Double }

/// 本地记录点：定时从云端快照位置/油量/里程存到本机。
/// 长城云端不提供历史轨迹，轨迹和油耗账只能靠这样长期自记录；
/// 数据只存手机本地（Application Support），不上传、不进代码仓库。
struct TrackPoint: Codable, Identifiable, Equatable {
    var id = UUID()
    var date: Date
    var latitude: Double?
    var longitude: Double?
    var fuelL: Double?
    var mileage: Double?
    var engineOn: Bool?
}

/// 由本地记录点推算的行程段：熄火或间隔超 30 分钟断开一段。
struct TripSegment: Identifiable {
    let id: UUID
    var start: Date
    var end: Date
    var km: Double
    var fuelUsedL: Double?
    var points: [TrackPoint]
}

/// 由油量跳升推算的加油事件：相邻两点油量涨 ≥3L 视为加油。
struct RefuelEvent: Identifiable {
    let id: UUID
    var date: Date
    var litersAdded: Double
    var mileage: Double?
}

extension Array where Element == TrackPoint {
    var tripSegments: [TripSegment] {
        var segments: [TripSegment] = []
        var current: [TrackPoint] = []
        func flush() {
            guard let first = current.first, let last = current.last,
                  let m0 = first.mileage, let m1 = last.mileage, m1 > m0 else {
                current = []; return
            }
            let fuel = (first.fuelL != nil && last.fuelL != nil
                        && first.fuelL! >= last.fuelL!)
                ? first.fuelL! - last.fuelL! : nil
            segments.append(TripSegment(id: first.id, start: first.date,
                                        end: last.date, km: m1 - m0,
                                        fuelUsedL: fuel, points: current))
            current = []
        }
        for point in self {
            if let prev = current.last,
               point.date.timeIntervalSince(prev.date) > 1800
                || (prev.engineOn == true && point.engineOn == false) {
                current.append(point); flush(); continue
            }
            current.append(point)
        }
        flush()
        return segments.reversed()
    }

    var refuelEvents: [RefuelEvent] {
        var events: [RefuelEvent] = []
        for (prev, next) in zip(self, dropFirst()) {
            guard let f0 = prev.fuelL, let f1 = next.fuelL, f1 - f0 >= 3 else { continue }
            events.append(RefuelEvent(id: next.id, date: next.date,
                                      litersAdded: f1 - f0, mileage: next.mileage))
        }
        return events.reversed()
    }

    /// 两次加油之间的真实油耗（L/100km）：区间耗油 ÷ 区间里程。
    /// 数据不足（里程差 <20km）返回 nil，不编造。
    var lastTankConsumption: Double? {
        let events = refuelEvents
        guard events.count >= 2,
              let newer = events.first, let older = events.dropFirst().first,
              let m1 = newer.mileage, let m0 = older.mileage, m1 - m0 >= 20
        else { return nil }
        // 区间耗油 ≈ 后一次加油量（加满假设不成立时只是估算，界面会标注）
        return newer.litersAdded / (m1 - m0) * 100
    }
}

enum LocalRecorder {
    private static var fileURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory,
                                 in: .userDomainMask).first?
            .appendingPathComponent("carmate-records.json")
    }
    /// 最多保留 5000 个点（5 分钟一条约 17 天全天候，实际只在 App 打开时记）。
    static let maxPoints = 5000

    static func load() -> [TrackPoint] {
        guard let url = fileURL, let data = try? Data(contentsOf: url),
              let points = try? JSONDecoder().decode([TrackPoint].self, from: data)
        else { return [] }
        return points
    }

    static func save(_ points: [TrackPoint]) {
        guard let url = fileURL else { return }
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(Array(points.suffix(maxPoints))) {
            try? data.write(to: url, options: .atomic)
        }
    }
}

/// 解析 v3.0 getLastStatus（key 已全小写归一），字段语义同开源 gwm_cn_ha。
enum VehicleStatusParser {
    static func parse(_ data: [String: Any], into status: inout VehicleStatus) {
        let vs = data["vehiclestatusinfo"] as? [String: Any] ?? [:]
        func num(_ v: Any?) -> Double? {
            // 服务端异常值（inf/NaN/超大数）一律丢弃，避免 Int(Double) 等转换陷阱崩溃
            let raw: Double?
            if let n = v as? NSNumber { raw = n.doubleValue }
            else if let s = v as? String {
                raw = Double(s.filter { $0.isNumber || $0 == "." || $0 == "-" })
            } else { raw = nil }
            guard let raw, raw.isFinite, abs(raw) < 1e9 else { return nil }
            return raw
        }
        func first(_ values: Any?...) -> Any? { values.first(where: { $0 != nil }) ?? nil }
        func str(_ v: Any?) -> String? {
            (v as? String) ?? (v as? NSNumber)?.stringValue
        }
        func boolVal(_ v: Any?) -> Bool? {
            guard let s = str(v) else { return nil }
            if s == "1" { return true }
            if s == "0" { return false }
            return nil
        }
        func windowClosed(_ v: Any?, closedVal: String) -> Bool? {
            guard let s = str(v), s != "--", !s.isEmpty else { return nil }
            return s == closedVal
        }

        status.hasData = !vs.isEmpty || !data.isEmpty
        if let t = str(first(data["acquisitiontime"], vs["acquisitiontime"])), !t.isEmpty {
            status.updated = t
        }
        status.fuelGauge = num(first(vs["oilqty"], data["oilqty"])).map { Int(min(max($0, 0), 8)) }
        status.fuelL = num(vs["remainoil"])
        status.rangeKm = num(vs["premileage"])
        status.batteryPercent = num(vs["remainelectricpercent"])
        status.mileage = num(vs["mileage"])
        status.avgFuel = num(vs["avgfuelconse"])
        // 车内温度：先查已知字段，再递归找嵌套对象（如空调子对象）里的
        // 温度字段；哨兵值（255/-999 等）和超范围值一律丢弃，拿不到就 nil，
        // 界面如实显示“云端未返回”，绝不编造。
        func validTemp(_ v: Any?) -> Double? {
            guard let x = num(v), x >= -40, x <= 60 else { return nil }
            return x
        }
        func findTemp(_ dict: [String: Any], depth: Int) -> Double? {
            let keys = ["cbntemp", "incartemperature", "cabintemp",
                        "cabintemperature", "intemperature", "inner temp"]
            for k in keys { if let x = validTemp(dict[k]) { return x } }
            guard depth < 4 else { return nil }
            for (k, v) in dict {
                if let sub = v as? [String: Any] {
                    if k.contains("temp"), let x = validTemp(sub["value"]) { return x }
                    if let x = findTemp(sub, depth: depth + 1) { return x }
                }
            }
            return nil
        }
        status.cabinTemp = findTemp(vs, depth: 0) ?? findTemp(data, depth: 0)
        if let e = str(vs["enginests"]) { status.engineOn = (e == "1" || e == "2") }
        status.gear = str(first(vs["hcugearsts"], vs["gearsts"]))

        let door = vs["door"] as? [String: Any] ?? [:]
        status.locked = boolVal(vs["escllocksts"]).map { !$0 }
            ?? boolVal(door["maindrvedoorlocksts"]).map { !$0 }
        let doorStates = ["maindrvedoorsts", "vicedoorsts", "lbdoorsts", "rbdoorsts"]
            .compactMap { boolVal(door[$0]) }
        if !doorStates.isEmpty { status.doorsClosed = !doorStates.contains(true) }

        let windows = vs["windows"] as? [String: Any] ?? [:]
        let perWindow = ["lfwinposnsts", "rfwinposnsts", "lbwinposnsts", "rbwinposnsts"]
            .map { windowClosed(windows[$0], closedVal: "1") }
        let winStates = perWindow.compactMap { $0 }
        if !winStates.isEmpty {
            status.windowsClosed = !winStates.contains(false)
            status.windowStates = perWindow
        }
        status.sunroofClosed = windowClosed(windows["skylightsts"], closedVal: "3")

        let tirePress = vs["tirepress"] as? [String: Any] ?? [:]
        let tireTemp = vs["tiretemp"] as? [String: Any] ?? [:]
        if status.tires.count != 4 { status.tires = [nil, nil, nil, nil] }
        if status.tireTemps.count != 4 { status.tireTemps = [nil, nil, nil, nil] }
        for (i, prefix) in ["lf", "rf", "lb", "rb"].enumerated() {
            if let kpa = num(tirePress["\(prefix)tirepressval"]) {
                status.tires[i] = kpa > 10 ? kpa / 100 : kpa
            }
            status.tireTemps[i] = num(tireTemp["\(prefix)tiretempval"])
        }

        status.latitude = num(first(data["latitude"], data["lat"], vs["latitude"], vs["lat"]))
        status.longitude = num(first(data["longitude"], data["lon"], data["lng"], vs["longitude"], vs["lng"]))
    }
}
