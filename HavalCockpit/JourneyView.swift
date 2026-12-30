import SwiftUI
import MapKit

// MARK: - 位置页（大地图 + 操作方格 + 行程轨迹 + 电子围栏）
struct LocationView: View {
    @EnvironmentObject var store: VehicleStore
    @State private var pending: PendingRemote?
    @AppStorage("carmate.fenceEnabled") private var fenceEnabled = false
    @AppStorage("carmate.fenceRadius") private var fenceRadius = 500.0
    @AppStorage("carmate.fenceLat") private var fenceLat = 0.0
    @AppStorage("carmate.fenceLon") private var fenceLon = 0.0

    private var s: VehicleStatus { store.status }
    private var coord: CLLocationCoordinate2D? {
        guard let lat = s.latitude, let lon = s.longitude,
              lat != 0, lon != 0, abs(lat) <= 90, abs(lon) <= 180 else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }
    private var trackCoords: [CLLocationCoordinate2D] {
        store.records.compactMap { p in
            guard let lat = p.latitude, let lon = p.longitude,
                  lat != 0, lon != 0 else { return nil }
            return CLLocationCoordinate2D(latitude: lat, longitude: lon)
        }
    }

    var body: some View {
        PageScaffold(title: "位置", subtitle: "停车位置 · \(syncText(s.updated))") {
            mapCard
            actionRow
            tripCard
            fenceCard
        }
        .remoteConfirm($pending)
    }

    private var mapCard: some View {
        GlassCard(padding: 12) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("车辆位置").font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                    Spacer()
                    IconCircle(system: "mappin.and.ellipse")
                }
                if let coord {
                    Map(initialPosition: .region(MKCoordinateRegion(
                        center: coord,
                        span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)))) {
                        Marker("车辆", systemImage: "car.fill", coordinate: coord)
                            .tint(Color.sunset)
                        if fenceEnabled, fenceLat != 0, fenceLon != 0 {
                            MapCircle(center: CLLocationCoordinate2D(
                                        latitude: fenceLat, longitude: fenceLon),
                                      radius: fenceRadius)
                                .foregroundStyle(Color.sunset.opacity(0.12))
                                .stroke(Color.sunset, lineWidth: 1.5)
                        }
                    }
                    .frame(height: 240)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                } else {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color.chipBG)
                        .frame(height: 240)
                        .overlay {
                            VStack(spacing: 6) {
                                Image(systemName: "mappin.slash")
                                    .font(.title2).foregroundStyle(.secondary)
                                Text("位置未知，等待云端同步")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                }
                Text("苹果地图 · 坐标只用于地图标记，不显示数字")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var actionRow: some View {
        HStack(spacing: 14) {
            actionCell(title: "寻车", sub: "闪灯鸣笛", system: "speaker.wave.2.fill") {
                pending = .make("寻车", detail: "将闪灯鸣笛寻车")
            }
            actionCell(title: "去导航", sub: "苹果 / 高德", system: "arrow.triangle.turn.up.right.diamond.fill") {
                openNavigation()
            }
            actionCell(title: "查周边", sub: "停车 / 加油", system: "magnifyingglass") {
                openNearby()
            }
        }
    }

    private func actionCell(title: String, sub: String, system: String,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                IconCircle(system: system, diameter: IconSpec.buttonCircle)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ink)
                Text(sub)
                    .font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .glassCard()
        }
        .buttonStyle(.plain)
    }

    private func openNavigation() {
        guard let coord else { store.message = "位置未知，无法导航"; return }
        let item = MKMapItem(placemark: MKPlacemark(coordinate: coord))
        item.name = "我的车辆"
        item.openInMaps(launchOptions: [
            MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving
        ])
    }

    private func openNearby() {
        guard let coord else { store.message = "位置未知，无法查周边"; return }
        let span = MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
        let region = MKCoordinateRegion(center: coord, span: span)
        let url = URL(string: "https://maps.apple.com/?q=停车场&ll=\(coord.latitude),\(coord.longitude)&spn=\(span.latitudeDelta),\(span.longitudeDelta)")
        _ = region
        if let url { UIApplication.shared.open(url) }
    }

    private var tripCard: some View {
        let segments = store.records.tripSegments
        return GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("行程轨迹（本地记录）")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                    Spacer()
                    IconCircle(system: "point.topleft.down.to.point.bottomright.curvepath")
                }
                if trackCoords.count >= 2 {
                    Map(initialPosition: .automatic) {
                        MapPolyline(coordinates: trackCoords)
                            .stroke(Color.sunset, lineWidth: 3)
                        if let first = trackCoords.first {
                            Marker("起点", systemImage: "flag.fill", coordinate: first)
                        }
                        if let last = trackCoords.last {
                            Marker("车辆", systemImage: "car.fill", coordinate: last)
                                .tint(Color.sunset)
                        }
                    }
                    .frame(height: 160)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .allowsHitTesting(false)
                } else {
                    Text("暂无本地轨迹。App 打开且登录时按间隔记录位置，关闭 App 后不记录；云端没有历史轨迹，不编造。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if let latest = segments.first {
                    HStack {
                        Text("最近行程")
                            .font(.footnote).foregroundStyle(.secondary)
                        Spacer()
                        Text("\(fmt(latest.km, digits: 1, unit: " km"))"
                             + (latest.fuelUsedL.map {
                                 " · 耗油 \(fmt($0, digits: 1, unit: " L"))"
                               } ?? ""))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.ink)
                    }
                }
                Text("轨迹公里与油量、加油账联动，均为本地记录，与官方数据分开。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var fenceCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("电子围栏（本地判断）")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                    Spacer()
                    Toggle("", isOn: $fenceEnabled)
                        .labelsHidden()
                        .tint(Color.sunset)
                        .onChange(of: fenceEnabled) { _, on in
                            if on, let coord {
                                fenceLat = coord.latitude
                                fenceLon = coord.longitude
                            }
                        }
                }
                Text(fenceStatus)
                    .font(.footnote).foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    ForEach([200.0, 500.0, 1000.0, 2000.0], id: \.self) { r in
                        CapsuleAction(title: r >= 1000 ? "\(Int(r / 1000))km" : "\(Int(r))m",
                                      active: fenceRadius == r) {
                            fenceRadius = r
                        }
                    }
                }
                Button("以车辆当前位置为中心") {
                    if let coord {
                        fenceLat = coord.latitude
                        fenceLon = coord.longitude
                        fenceEnabled = true
                    } else {
                        store.message = "位置未知，无法设置围栏中心"
                    }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.sunset)
                Text("本地判断：App 记录时检查车辆是否出圈，关闭 App 后不监控，不假装云端实时围栏。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var fenceStatus: String {
        guard fenceEnabled else { return "未开启" }
        guard fenceLat != 0, fenceLon != 0 else { return "已开启，尚未设置中心点" }
        guard let coord else { return "已开启，车辆位置未知" }
        let center = CLLocation(latitude: fenceLat, longitude: fenceLon)
        let car = CLLocation(latitude: coord.latitude, longitude: coord.longitude)
        let dist = car.distance(from: center)
        return dist <= fenceRadius
            ? "车辆在围栏内（约 \(Int(dist)) 米）"
            : "车辆已出围栏（约 \(Int(dist)) 米）"
    }
}
