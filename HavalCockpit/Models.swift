import Foundation

struct VehicleStatus {
    var plate = "—"
    var modelName = "我的车辆"
    var vinMasked = ""
    var locked: Bool? = nil
    var engineOn: Bool? = nil
    var gear: String? = nil
    var windowsClosed: Bool? = nil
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
        status.cabinTemp = num(first(vs["cbntemp"], vs["incartemperature"]))
        if let e = str(vs["enginests"]) { status.engineOn = (e == "1" || e == "2") }
        status.gear = str(first(vs["hcugearsts"], vs["gearsts"]))

        let door = vs["door"] as? [String: Any] ?? [:]
        status.locked = boolVal(vs["escllocksts"]).map { !$0 }
            ?? boolVal(door["maindrvedoorlocksts"]).map { !$0 }
        let doorStates = ["maindrvedoorsts", "vicedoorsts", "lbdoorsts", "rbdoorsts"]
            .compactMap { boolVal(door[$0]) }
        if !doorStates.isEmpty { status.doorsClosed = !doorStates.contains(true) }

        let windows = vs["windows"] as? [String: Any] ?? [:]
        let winStates = ["lfwinposnsts", "rfwinposnsts", "lbwinposnsts", "rbwinposnsts"]
            .compactMap { windowClosed(windows[$0], closedVal: "1") }
        if !winStates.isEmpty { status.windowsClosed = !winStates.contains(false) }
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
