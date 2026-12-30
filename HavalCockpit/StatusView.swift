import SwiftUI
import MapKit
import PhotosUI

// MARK: - 主页（大卡片 + 八按钮面板 + 左右双卡）
struct HomeView: View {
    @EnvironmentObject var store: VehicleStore
    @AppStorage("carmate.customCarName") private var customName = ""
    @AppStorage("carmate.customCarImagePath") private var customImagePath = ""
    @State private var pending: PendingRemote?
    @State private var showEditName = false
    @State private var editNameText = ""
    @State private var photoItem: PhotosPickerItem?
    @State private var acTemp = 24
    @State private var showTemperaturePage = false

    private var s: VehicleStatus { store.status }
    private var displayName: String {
        customName.isEmpty ? (s.modelName.isEmpty ? "我的车辆" : s.modelName) : customName
    }
    private var tankLiters: Double {
        s.modelName.contains("四驱") ? 60 : 61
    }

    var body: some View {
        PageScaffold(title: "主页", subtitle: syncText(s.updated) + " · 云端实时状态") {
            heroCard
            buttonPanel
            HStack(alignment: .top, spacing: 14) {
                acCard
                findCarCard
            }
        }
        .remoteConfirm($pending)
        .sheet(isPresented: $showTemperaturePage) {
            TemperaturePage()
                .environmentObject(store)
        }
        .alert("修改车辆名称", isPresented: $showEditName) {
            TextField("车辆名称", text: $editNameText)
            Button("保存") { customName = editNameText.trimmingCharacters(in: .whitespaces) }
            Button("恢复默认", role: .destructive) { customName = "" }
            Button("取消", role: .cancel) {}
        } message: {
            Text("只改主页显示名称，不影响官方账号里的车辆信息。")
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let img = UIImage(data: data),
                   let png = img.pngData() {
                    let url = FileManager.default.urls(for: .documentDirectory,
                                                       in: .userDomainMask)[0]
                        .appendingPathComponent("custom-car.png")
                    try? png.write(to: url, options: .atomic)
                    customImagePath = url.path
                }
            }
        }
    }

    // 大卡片：车名可改、车图可上传、状态标签实时、三列油量续航总公里
    private var heroCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Button {
                            editNameText = displayName
                            showEditName = true
                        } label: {
                            HStack(spacing: 5) {
                                Text(displayName)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Color.ink)
                                    .lineLimit(1)
                                Image(systemName: "pencil")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(Color.sunset)
                                Text("改名")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(Color.sunset)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("修改车辆名称")
                        Text("燃油 SUV · 左右拖动旋转待素材，当前为静态车图")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Menu {
                        Button("修改车辆名称", systemImage: "pencil") {
                            editNameText = displayName
                            showEditName = true
                        }
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            Label("上传我的车图/图标", systemImage: "photo")
                        }
                        if !customImagePath.isEmpty {
                            Button("恢复默认车图", systemImage: "arrow.uturn.backward",
                                   role: .destructive) { customImagePath = "" }
                        }
                    } label: {
                        IconCircle(system: "ellipsis", diameter: IconSpec.cardCircle)
                    }
                }
                CarHeroView(locked: s.locked, windowsClosed: s.windowsClosed,
                            engineOn: s.engineOn)
                    .frame(height: 128)
                    .frame(maxWidth: .infinity)
                statusTags
                Divider().overlay(Color.hairline)
                HStack(spacing: 0) {
                    metric(value: fmt(s.fuelL, digits: 1, unit: " L"),
                           label: "剩余油量 · 油箱\(Int(tankLiters))L")
                    metric(value: fmt(s.rangeKm, unit: " km"), label: "续航里程")
                    metric(value: fmt(s.mileage, unit: " km"), label: "总公里数")
                }
            }
        }
    }

    private func metric(value: String, label: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }

    /// 状态标签实时动态：开启什么、异常什么就显示什么，未知如实。
    @ViewBuilder private var statusTags: some View {
        let tags = liveTags
        if tags.isEmpty {
            StatusTag(text: "状态未知 · 等待同步")
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(tags, id: \.text) { tag in
                        StatusTag(text: tag.text, alert: tag.alert)
                    }
                }
                .padding(.vertical, 1)
            }
        }
    }

    private var liveTags: [(text: String, alert: Bool)] {
        var tags: [(String, Bool)] = []
        if let locked = s.locked {
            tags.append((locked ? "已闭锁" : "已开锁", !locked))
        }
        if let w = s.windowsClosed {
            tags.append((w ? "车窗全关" : "车窗未关", !w))
        }
        if let sun = s.sunroofClosed, !sun {
            tags.append(("天窗未关", true))
        }
        if let doors = s.doorsClosed, !doors {
            tags.append(("车门未关", true))
        }
        if let engine = s.engineOn {
            tags.append((engine ? "发动机已启动" : "发动机已熄火", engine))
        }
        return tags.map { (text: $0.0, alert: $0.1) }
    }

    // 八按钮面板：整块面板 4×2 均匀、严格居中，点按弹二次确认
    private var buttonPanel: some View {
        GlassCard {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4),
                      spacing: 12) {
                homeButton(label: "车锁", active: s.locked == true) {
                    IconCircle(system: s.locked == true ? "lock.fill" : "lock.open.fill",
                               active: s.locked == true,
                               diameter: IconSpec.buttonCircle)
                } action: {
                    pending = .make(s.locked == true ? "解锁" : "闭锁",
                                    detail: s.locked == true ? "将远程解锁车门" : "将远程闭锁车门")
                }
                homeButton(label: "车窗", active: s.windowsClosed == false) {
                    WindowIconCircle(active: s.windowsClosed == false,
                                     diameter: IconSpec.buttonCircle)
                } action: {
                    pending = .make("关窗", detail: "将远程关闭全车车窗（单窗与开启待接入）")
                }
                homeButton(label: "天窗", active: s.sunroofClosed == false) {
                    IconCircle(system: "rectangle.topthird.inset.filled",
                               active: s.sunroofClosed == false,
                               diameter: IconSpec.buttonCircle)
                } action: {
                    pending = .make("关天窗", detail: "将远程关闭天窗（开启与倾斜待接入）")
                }
                homeButton(label: "空调", active: false) {
                    FanIconCircle(diameter: IconSpec.buttonCircle)
                } action: {
                    showTemperaturePage = true
                }
                homeButton(label: "远程启动", active: s.engineOn == true) {
                    IconCircle(system: "power", active: s.engineOn == true,
                               diameter: IconSpec.buttonCircle)
                } action: {
                    pending = .make(s.engineOn == true ? "熄火" : "启动",
                                    detail: s.engineOn == true
                                        ? "将远程熄火" : "将远程启动发动机，运行约 15 分钟")
                }
                homeButton(label: "寻车", active: false) {
                    IconCircle(system: "mappin.and.ellipse",
                               diameter: IconSpec.buttonCircle)
                } action: {
                    pending = .make("寻车", detail: "将闪灯鸣笛寻车")
                }
                homeButton(label: "闪灯", active: false) {
                    IconCircle(system: "light.beacon.max.fill",
                               diameter: IconSpec.buttonCircle)
                } action: {
                    pending = .make("闪灯", detail: "将闪烁车灯一次")
                }
                homeButton(label: "鸣笛", active: false) {
                    IconCircle(system: "speaker.wave.2.fill",
                               diameter: IconSpec.buttonCircle)
                } action: {
                    pending = .make("鸣笛", detail: "将鸣笛一次，请注意不要扰民")
                }
            }
        }
    }

    private func homeButton<Icon: View>(label: String, active: Bool,
                                        @ViewBuilder icon: () -> Icon,
                                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                icon()
                Text(label)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(active ? Color.sunset : Color.ink)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    // 左空调卡
    private var acCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("空调温度").font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                    Spacer()
                    FanIconCircle()
                }
                Text(fmt(s.cabinTemp, digits: 1, unit: " °C"))
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.ink)
                Text(s.cabinTemp == nil ? "云端未返回车内温度 · 目标 \(acTemp)°C" : "车内温度 · 目标 \(acTemp)°C")
                    .font(.footnote).foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    Button { acTemp = max(18, acTemp - 1) } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 36 * IconSpec.ratio, weight: .semibold))
                            .frame(width: 36, height: 36)
                            .background(Color.chipBG, in: Circle())
                    }
                    .buttonStyle(.plain)
                    Text("\(acTemp)°C")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                        .frame(maxWidth: .infinity)
                    Button { acTemp = min(30, acTemp + 1) } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 36 * IconSpec.ratio, weight: .semibold))
                            .foregroundStyle(Color.sunset)
                            .frame(width: 36, height: 36)
                            .background(Color.chipBG, in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                CapsuleAction(title: "开空调", active: true) {
                    pending = .make("空调",
                                    detail: "将开启空调，设定 \(acTemp)℃，运行约 15 分钟",
                                    temperature: acTemp)
                }
            }
        }
    }

    // 右寻车地图卡（苹果地图真位置，无坐标不编造）
    private var findCarCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("寻车地图").font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                    Spacer()
                    IconCircle(system: "mappin.and.ellipse")
                }
                if let lat = s.latitude, let lon = s.longitude,
                   lat != 0, lon != 0, abs(lat) <= 90, abs(lon) <= 180 {
                    let coord = CLLocationCoordinate2D(latitude: lat, longitude: lon)
                    Map(initialPosition: .region(MKCoordinateRegion(
                        center: coord,
                        span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)))) {
                        Marker("车辆", systemImage: "car.fill", coordinate: coord)
                            .tint(Color.sunset)
                    }
                    .frame(height: 78)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .allowsHitTesting(false)
                } else {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.chipBG)
                        .frame(height: 78)
                        .overlay {
                            Text("位置未知")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                }
                Text("停车位置 · \(syncText(s.updated))")
                    .font(.footnote).foregroundStyle(.secondary)
                    .lineLimit(1)
                CapsuleAction(title: "闪灯鸣笛寻车") {
                    pending = .make("寻车", detail: "将闪灯鸣笛寻车")
                }
            }
        }
    }
}

// MARK: - 车况页
struct VehicleStatusView: View {
    @EnvironmentObject var store: VehicleStore
    @State private var manual: [ManualRefuel] = ManualRefuelStore.load()
    @State private var showAddRefuel = false
    @State private var statsRange = 0 // 0周 1月 2年

    private var s: VehicleStatus { store.status }
    private var ledger: FuelLedger { FuelLedger(manual: manual, records: store.records) }
    private var tankLiters: Double { s.modelName.contains("四驱") ? 60 : 61 }

    private var warnings: [(String, Bool)] {
        var list: [(String, Bool)] = []
        if s.locked == false { list.append(("已开锁", true)) }
        if s.windowsClosed == false { list.append(("车窗未关", true)) }
        if s.sunroofClosed == false { list.append(("天窗未关", true)) }
        if s.doorsClosed == false { list.append(("车门未关", true)) }
        for (i, t) in s.tires.enumerated() {
            if let t, t < 2.2 {
                list.append(("\(["左前", "右前", "左后", "右后"][i])胎压偏低", true))
            }
        }
        return list
    }

    var body: some View {
        PageScaffold(title: "车况", subtitle: syncText(s.updated) + " · 云端实时状态") {
            healthCard
            tireCard
            fuelCard
            infoCard
            statsCard
        }
        .sheet(isPresented: $showAddRefuel) {
            AddRefuelView(manual: $manual)
                .environmentObject(store)
        }
    }

    private var healthCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("车辆健康").font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                    Spacer()
                    IconCircle(system: warnings.isEmpty
                               ? "checkmark.shield.fill" : "exclamationmark.triangle.fill",
                               active: !warnings.isEmpty)
                }
                Text(warnings.isEmpty ? "全部正常" : "\(warnings.count) 项提醒")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(warnings.isEmpty ? Color.ink : Color.sunset)
                if warnings.isEmpty {
                    Text(s.hasData ? "车门、车窗、天窗、胎压均无异常提醒"
                                   : "尚未同步，等待云端数据")
                        .font(.footnote).foregroundStyle(.secondary)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(warnings, id: \.0) { w in
                                StatusTag(text: w.0, alert: true)
                            }
                        }
                    }
                }
            }
        }
    }

    private var tireCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("四轮胎压").font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                    Spacer()
                    Text("云端实时").font(.caption).foregroundStyle(.secondary)
                }
                HStack(spacing: 14) {
                    VStack(spacing: 14) {
                        tireCell(0); tireCell(2)
                    }
                    Image("CarHero")
                        .resizable().scaledToFit()
                        .frame(maxWidth: .infinity)
                        .frame(height: 92)
                    VStack(spacing: 14) {
                        tireCell(1); tireCell(3)
                    }
                }
            }
        }
    }

    private func tireCell(_ i: Int) -> some View {
        let names = ["左前", "右前", "左后", "右后"]
        let value = s.tires.indices.contains(i) ? s.tires[i] : nil
        let temp = s.tireTemps.indices.contains(i) ? s.tireTemps[i] : nil
        let low = (value ?? 9) < 2.2
        return VStack(spacing: 2) {
            Text(names[i]).font(.caption).foregroundStyle(.secondary)
            Text(fmt(value, digits: 1, unit: " bar"))
                .font(.subheadline.weight(.bold))
                .foregroundStyle(low ? Color.sunset : Color.ink)
            Text(temp.map { fmt($0, unit: "°C") } ?? "--")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .frame(width: 64)
        .padding(.vertical, 8)
        .background(low ? Color.sunset.opacity(0.13) : Color.chipBG,
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var fuelCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("油量与油耗").font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                    Spacer()
                    IconCircle(system: "fuelpump.fill")
                }
                HStack(spacing: 16) {
                    fuelRing
                    VStack(alignment: .leading, spacing: 8) {
                        row("续航里程（云端）", fmt(s.rangeKm, unit: " km"))
                        row("平均油耗（云端）", fmt(s.avgFuel, digits: 1, unit: " L/100km"))
                        row("真实油耗（本地记录）",
                            ledger.realConsumption.map {
                                fmt($0, digits: 1, unit: " L/100km")
                            } ?? "数据不足")
                        row("总公里数（云端）", fmt(s.mileage, unit: " km"))
                    }
                }
                Divider().overlay(Color.hairline)
                HStack {
                    Text("加油记录（本地）")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.ink)
                    Spacer()
                    Button("手动添加") { showAddRefuel = true }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.sunset)
                }
                if ledger.refuels.isEmpty {
                    Text("暂无本地加油记录。手动添加，或等油量跳升自动识别。")
                        .font(.footnote).foregroundStyle(.secondary)
                } else {
                    ForEach(Array(ledger.refuels.prefix(5).enumerated()), id: \.offset) { _, e in
                        HStack {
                            Text(e.date, format: .dateTime.month().day().hour().minute())
                                .font(.footnote).foregroundStyle(.secondary)
                            Spacer()
                            Text("\(fmt(e.liters, digits: 1, unit: " L")) · \(e.manual ? "手动" : "自动识别")")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Color.ink)
                        }
                    }
                }
                Text("本地记录与官方云端分开：真实油耗由本地加油与轨迹公里联动计算，不拿云端平均油耗冒充。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var fuelRing: some View {
        let fraction: Double = {
            if let fuel = s.fuelL { return min(max(fuel / tankLiters, 0), 1) }
            if let gauge = s.fuelGauge { return Double(gauge) / 8 }
            return 0
        }()
        let low = fraction > 0 && fraction <= 0.15
        return ZStack {
            Circle().stroke(Color.chipBG, lineWidth: 9)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(low ? Color.red : Color.sunset,
                        style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.6, dampingFraction: 0.85), value: fraction)
            VStack(spacing: 1) {
                Text(fmt(s.fuelL, digits: 1))
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                Text("升 / \(Int(tankLiters))L")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
        .frame(width: 80, height: 80)
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(.footnote).foregroundStyle(.secondary)
            Spacer()
            Text(value).font(.footnote.weight(.semibold)).foregroundStyle(Color.ink)
        }
    }

    private var infoCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("车辆信息与警告").font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                infoRow("车门", s.doorsClosed.map { $0 ? "四门已关" : "车门未关" },
                        alert: s.doorsClosed == false)
                infoRow("车窗", s.windowsClosed.map { $0 ? "全关" : "未全关" },
                        alert: s.windowsClosed == false)
                infoRow("天窗", s.sunroofClosed.map { $0 ? "已关" : "未关" },
                        alert: s.sunroofClosed == false)
                infoRow("发动机", s.engineOn.map { $0 ? "已启动" : "已熄火" },
                        alert: s.engineOn == true)
                infoRow("电瓶", s.batteryPercent.map { fmt($0, unit: " %") }, alert: false)
                infoRow("车内温度", s.cabinTemp.map { fmt($0, digits: 1, unit: " °C") },
                        alert: false)
            }
        }
    }

    private func infoRow(_ label: String, _ value: String?, alert: Bool) -> some View {
        HStack {
            Text(label).font(.subheadline).foregroundStyle(Color.ink)
            Spacer()
            Text(value ?? "未知")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(alert ? Color.sunset : Color.secondary)
        }
    }

    private var statsCard: some View {
        let days = [7, 30, 365][statsRange]
        let since = Date().addingTimeInterval(-Double(days) * 86400)
        let segments = store.records.tripSegments.filter { $0.start >= since }
        let km = segments.reduce(0) { $0 + $1.km }
        let fuel = segments.compactMap { $0.fuelUsedL }.reduce(0, +)
        return GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("行程与油耗统计（本地记录）")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                    Spacer()
                }
                Picker("范围", selection: $statsRange) {
                    Text("周").tag(0)
                    Text("月").tag(1)
                    Text("年").tag(2)
                }
                .pickerStyle(.segmented)
                HStack(spacing: 0) {
                    statCell(fmt(km, digits: 1, unit: " km"), "行驶里程")
                    statCell(fuel > 0 ? fmt(fuel, digits: 1, unit: " L") : "--", "耗油")
                    statCell(km >= 20 && fuel > 0
                             ? fmt(fuel / km * 100, digits: 1, unit: " L/100km") : "--",
                             "百公里油耗")
                }
                Text(store.records.isEmpty
                     ? "暂无本地记录。App 打开且登录时按间隔记录，关闭 App 后不记录。"
                     : "本地记录 \(store.records.count) 个点，与轨迹、加油账联动；关闭 App 后不记录。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func statCell(_ value: String, _ label: String) -> some View {
        VStack(spacing: 3) {
            Text(value).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}
