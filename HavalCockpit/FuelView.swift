import SwiftUI
struct FuelView: View {
    @EnvironmentObject var store: VehicleStore
    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
            VStack(spacing: 14) {
                PageHeader(eyebrow: "FUEL / 04", title: "油耗", subtitle: "每一滴油，都算得清楚")
                GlassCard {
                    HStack {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("平均油耗（云端）").foregroundStyle(.secondary)
                            Text(store.status.avgFuel.map { String(format: "%.2f L/100km", $0) } ?? "-- L/100km")
                                .font(.system(.title, design: .rounded).weight(.bold)).foregroundStyle(Color.ink)
                        }
                        Spacer()
                        VStack(spacing: 6) {
                            Text("剩余油量").foregroundStyle(.secondary)
                            Text(store.status.fuelL.map { String(format: "%.1f L", $0) } ?? "-- L")
                                .font(.system(.title3, design: .rounded).weight(.bold)).foregroundStyle(Color.ink)
                        }
                    }
                }
                GlassCard {
                    Text("加油记账尚未接入，当前显示云端平均油耗与剩余油量。")
                        .font(.footnote).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(store.fuels) { f in
                    GlassCard {
                        HStack {
                            VStack { Text(f.day).bold(); Text(f.month).foregroundStyle(.secondary) }
                            VStack(alignment: .leading) {
                                Text(f.station).bold()
                                Text(f.detail).foregroundStyle(.secondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing) {
                                Text("¥\(f.amount)").bold()
                                Text("\(f.consumption, specifier: "%.2f") L/100km").foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }.padding(.horizontal, 18).padding(.vertical, 14)
            }
        }
    }
}
