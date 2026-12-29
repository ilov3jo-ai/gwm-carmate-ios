import SwiftUI
struct JourneyView: View {
    @EnvironmentObject var store: VehicleStore
    @State private var period = "周"
    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
            VStack(spacing: 14) {
                PageHeader(eyebrow: "JOURNEY / 03", title: "行程", subtitle: "车机轨迹同步 · 每一段都算数")
                Picker("", selection: $period) {
                    ForEach(["周", "月", "年"], id: \.self) { Text($0) }
                }.pickerStyle(.segmented).tint(Color.sunset)
                GlassCard {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("总里程").foregroundStyle(.secondary)
                        Text(store.status.mileage.map { String(format: "%.0f km", $0) } ?? "-- km")
                            .font(.system(.title, design: .rounded).weight(.bold)).foregroundStyle(Color.ink)
                        Text("行程轨迹接口尚未接入，当前仅同步总里程。")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                ForEach(store.trips) { t in
                    GlassCard {
                        HStack {
                            VStack(alignment: .leading) {
                                Text("车机轨迹 · \(t.time)").bold()
                                Text(t.detail).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("\(t.km, specifier: "%.1f") km").bold()
                        }
                    }
                }
            }.padding(.horizontal, 18).padding(.vertical, 14)
            }
        }
    }
}
