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

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                HStack(alignment: .top) {
                    PageHeader(eyebrow: "HAVAL · 第三代", title: store.status.modelName,
                               subtitle: store.status.hasData ? "云端已同步 · \(store.status.updated)" : "尚未同步，下拉刷新")
                    Button {
                        Task { await store.refresh() }
                    } label: {
                        if store.isBusy { ProgressView() }
                        else { Image(systemName: "arrow.clockwise") }
                    }
                    .disabled(store.isBusy)
                }

                GlassCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(yn(store.status.locked, "已闭锁", "已解锁")).font(.title.bold())
                        Text("车门\(yn(store.status.doorsClosed, "已关", "未关")) · 车窗\(yn(store.status.windowsClosed, "全关", "未全关")) · 天窗\(yn(store.status.sunroofClosed, "已关", "未关")) · \(yn(store.status.engineOn, "发动机运行", "已熄火"))")
                            .foregroundStyle(.secondary)
                        if !store.status.vinMasked.isEmpty {
                            Text("VIN \(store.status.vinMasked)").font(.footnote).foregroundStyle(.secondary)
                        }
                        HStack {
                            Label("解锁", systemImage: "lock.open.fill"); Spacer()
                            Label("空调", systemImage: "snowflake"); Spacer()
                            Label("关窗", systemImage: "rectangle.split.2x2"); Spacer()
                            Label("寻车", systemImage: "location.fill")
                        }
                        .font(.subheadline)
                    }
                }

                GlassCard {
                    HStack {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("能源 & 续航").foregroundStyle(.secondary)
                            Text("\(fmt(store.status.rangeKm)) km").font(.largeTitle.bold())
                            Text("剩余油量 \(fmt(store.status.fuelL, "%.1f")) L · 平均油耗 \(fmt(store.status.avgFuel, "%.2f")) L/100km")
                                .font(.subheadline).foregroundStyle(.secondary)
                            Text("总里程 \(fmt(store.status.mileage)) km · 油表 \(store.status.fuelGauge.map { "\($0)/8 格" } ?? "--")")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack {
                            Text("\(fmt(store.status.batteryPercent))%").font(.title.bold())
                            Text("电池").foregroundStyle(.secondary)
                            if let t = store.status.cabinTemp {
                                Text("车内 \(fmt(t, "%.0f"))℃").font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                GlassCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("轮胎 & 车身").font(.headline)
                        HStack {
                            ForEach(0..<4, id: \.self) { i in
                                VStack(spacing: 4) {
                                    Text(["左前", "右前", "左后", "右后"][i]).foregroundStyle(.secondary)
                                    Text("\(fmt(i < store.status.tires.count ? store.status.tires[i] : nil, "%.2f")) bar").bold()
                                    Text("\(fmt(i < store.status.tireTemps.count ? store.status.tireTemps[i] : nil))℃")
                                        .font(.footnote).foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                    }
                }

                GlassCard {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("停车位置").font(.headline)
                        if let lat = store.status.latitude, let lon = store.status.longitude {
                            Text(String(format: "%.6f, %.6f", lat, lon)).foregroundStyle(.secondary)
                        } else {
                            Text("云端未返回位置（需车机 GPS 授权开启）").foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(20)
        }
        .refreshable { await store.refresh() }
        .task { if !store.status.hasData { await store.refresh() } }
    }
}
