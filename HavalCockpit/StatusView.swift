import SwiftUI

struct StatusView: View {
    @EnvironmentObject var store: VehicleStore

    private func fmt(_ v: Double?, _ spec: String = "%.0f") -> String {
        v.map { String(format: spec, $0) } ?? "--"
    }
    private func yn(_ v: Bool?, _ yes: String, _ no: String) -> String {
        guard let v else { return "未知" }
        return v ? yes : no
    }

    /// 同步时间说人话：云端给的是毫秒时间戳或日期串，绝不把数字串直接显示出来。
    private var syncText: String {
        guard store.status.hasData else { return "尚未同步，下拉刷新" }
        let raw = store.status.updated.trimmingCharacters(in: .whitespaces)
        var date: Date?
        if let n = Double(raw), n > 0 {
            date = Date(timeIntervalSince1970: n > 1e11 ? n / 1000 : n)
        } else {
            for f in ["yyyy-MM-dd HH:mm:ss", "yyyy/MM/dd HH:mm:ss",
                      "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm"] {
                let df = DateFormatter()
                df.dateFormat = f
                df.locale = Locale(identifier: "en_US_POSIX")
                if let d = df.date(from: raw) { date = d; break }
            }
        }
        guard let date else { return "云端已同步" }
        let diff = Date().timeIntervalSince(date)
        if diff < 90 { return "刚刚同步" }
        if diff < 3600 { return "\(Int(diff / 60)) 分钟前同步" }
        if diff < 86400 { return "\(Int(diff / 3600)) 小时前同步" }
        let df = DateFormatter()
        df.dateFormat = "M月d日 HH:mm 同步"
        return df.string(from: date)
    }

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HStack(alignment: .top) {
                        PageHeader(eyebrow: "HAVAL · 第三代", title: store.status.modelName,
                                   subtitle: syncText)
                        Button {
                            Task { await store.refresh() }
                        } label: {
                            if store.isBusy { ProgressView() }
                            else {
                                Image(systemName: "arrow.clockwise")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Color.sunset)
                                    .frame(width: 36, height: 36)
                                    .background(Color.white.opacity(0.85), in: Circle())
                                    .overlay { Circle().stroke(Color.black.opacity(0.05), lineWidth: 0.7) }
                                    .shadow(color: .black.opacity(0.06), radius: 8, x: 0, y: 3)
                            }
                        }
                        .disabled(store.isBusy)
                    }

                    heroCard
                    energyRow
                    stateRow
                    tireBar
                    parkingCard
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
            }
            .refreshable { await store.refresh() }
        }
        .task { if !store.status.hasData { await store.refresh() } }
    }

    /// 顶部车辆大图区：浅色场景 + 车身 + 状态胶囊，大面积留白。
    private var heroCard: some View {
        ZStack(alignment: .bottomLeading) {
            SunsetScene()
            CarSilhouette()
                .frame(height: 132)
                .padding(.horizontal, 30)
                .padding(.bottom, 40)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    StatusCapsule(icon: store.status.locked == true ? "lock.fill" : "lock.open.fill",
                                  text: yn(store.status.locked, "已闭锁", "已解锁"))
                    StatusCapsule(icon: "power",
                                  text: yn(store.status.engineOn, "发动机运行", "已熄火"))
                }
                Text("车门\(yn(store.status.doorsClosed, "已关", "未关")) · 天窗\(yn(store.status.sunroofClosed, "已关", "未关"))"
                     + (store.status.vinMasked.isEmpty ? "" : " · VIN \(store.status.vinMasked)"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
            }
            .padding(14)
        }
        .frame(height: 224)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(Color.black.opacity(0.05), lineWidth: 0.7)
        }
        .shadow(color: Color(red: 0.35, green: 0.45, blue: 0.60).opacity(0.12),
                radius: 16, x: 0, y: 8)
    }

    /// 三列小卡一：油量环 / 续航 / 里程。
    private var energyRow: some View {
        HStack(spacing: 10) {
            smallCard {
                ZStack {
                    Circle()
                        .stroke(Color.primary.opacity(0.08), lineWidth: 6)
                    Circle()
                        .trim(from: 0, to: CGFloat(store.status.fuelGauge ?? 0) / 8)
                        .stroke(Color.sunset,
                                style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text(fmt(store.status.fuelL, "%.0f"))
                            .font(.system(.body, design: .rounded).weight(.bold))
                            .foregroundStyle(Color.ink)
                        Text("L").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 58, height: 58)
                Text("剩余油量").font(.caption).foregroundStyle(.secondary)
            }
            smallCard {
                Image(systemName: "road.lanes")
                    .font(.title3).foregroundStyle(Color.sunset)
                    .frame(height: 58)
                Text("\(fmt(store.status.rangeKm)) km")
                    .font(.system(.body, design: .rounded).weight(.bold))
                    .foregroundStyle(Color.ink)
                Text("续航里程").font(.caption).foregroundStyle(.secondary)
            }
            smallCard {
                Image(systemName: "gauge.with.dots.needle.50percent")
                    .font(.title3).foregroundStyle(Color.sunset)
                    .frame(height: 58)
                Text("\(fmt(store.status.mileage)) km")
                    .font(.system(.body, design: .rounded).weight(.bold))
                    .foregroundStyle(Color.ink)
                Text("总里程").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    /// 三列小卡二：门锁 / 空调（车内温度）/ 车窗，下方一行次要数据。
    private var stateRow: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                stateCard(icon: store.status.locked == true ? "lock.fill" : "lock.open.fill",
                          label: "门锁",
                          value: yn(store.status.locked, "已闭锁", "已解锁"))
                stateCard(icon: "snowflake",
                          label: "车内温度",
                          value: store.status.cabinTemp.map { "\(fmt($0))℃" } ?? "--")
                stateCard(icon: "rectangle.split.2x2",
                          label: "车窗",
                          value: yn(store.status.windowsClosed, "全关", "未全关"))
            }
            HStack(spacing: 0) {
                miniStat("平均油耗",
                         store.status.avgFuel.map { String(format: "%.2f", $0) } ?? "--",
                         "L/100km")
                miniStat("电池", fmt(store.status.batteryPercent), "%")
                miniStat("油表",
                         store.status.fuelGauge.map { "\($0)/8" } ?? "--", "格")
            }
            .padding(.horizontal, 6)
        }
    }

    private func smallCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 6) { content() }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Color.white.opacity(0.78),
                        in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color.black.opacity(0.05), lineWidth: 0.7)
            }
            .shadow(color: Color(red: 0.35, green: 0.45, blue: 0.60).opacity(0.08),
                    radius: 10, x: 0, y: 4)
    }

    private func stateCard(icon: String, label: String, value: String) -> some View {
        smallCard {
            Image(systemName: icon)
                .font(.body.weight(.semibold)).foregroundStyle(Color.sunset)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.ink)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func miniStat(_ label: String, _ value: String, _ unit: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.footnote.weight(.semibold)).foregroundStyle(Color.ink)
            Text(unit).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    /// 胎压横条：一张浅卡横排四轮。
    private var tireBar: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("轮胎胎压").font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.ink)
                    Spacer()
                    Text("bar · 胎温 ℃").font(.caption2).foregroundStyle(.secondary)
                }
                HStack(spacing: 0) {
                    ForEach(0..<4, id: \.self) { i in
                        VStack(spacing: 3) {
                            Text(["左前", "右前", "左后", "右后"][i])
                                .font(.caption).foregroundStyle(.secondary)
                            Text(fmt(i < store.status.tires.count ? store.status.tires[i] : nil, "%.2f"))
                                .font(.system(.body, design: .rounded).weight(.bold))
                                .foregroundStyle(Color.ink)
                            Text("\(fmt(i < store.status.tireTemps.count ? store.status.tireTemps[i] : nil))℃")
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        if i < 3 {
                            Divider().frame(height: 44)
                        }
                    }
                }
            }
        }
    }

    /// 停车位置：浅色地图小卡，只显示状态与地址占位，不显示经纬度数字。
    private var parkingCard: some View {
        GlassCard {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient(colors: [Color(red: 0.90, green: 0.94, blue: 0.97),
                                                      Color(red: 0.84, green: 0.90, blue: 0.95)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                    Path { p in
                        p.move(to: CGPoint(x: 4, y: 44))
                        p.addQuadCurve(to: CGPoint(x: 76, y: 30),
                                       control: CGPoint(x: 40, y: 52))
                        p.move(to: CGPoint(x: 26, y: 4))
                        p.addQuadCurve(to: CGPoint(x: 52, y: 76),
                                       control: CGPoint(x: 34, y: 40))
                        p.move(to: CGPoint(x: 4, y: 18))
                        p.addLine(to: CGPoint(x: 76, y: 64))
                    }
                    .stroke(Color.white.opacity(0.9), lineWidth: 4)
                    Image(systemName: "mappin.circle.fill")
                        .font(.title2)
                        .foregroundStyle(Color.sunset)
                        .shadow(color: Color.sunset.opacity(0.45), radius: 6)
                }
                .frame(width: 80, height: 80)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    Text("停车位置").font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.ink)
                    if store.status.latitude != nil && store.status.longitude != nil {
                        Text("位置已同步").font(.footnote).foregroundStyle(.secondary)
                        Text("地址解析待接入").font(.caption).foregroundStyle(.tertiary)
                    } else {
                        Text("云端未返回位置").font(.footnote).foregroundStyle(.secondary)
                        Text("需车机 GPS 授权开启").font(.caption).foregroundStyle(.tertiary)
                    }
                }
                Spacer()
            }
        }
    }
}
