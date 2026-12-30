import SwiftUI

// MARK: - 控车页（六张等比例方格卡，状态实时，二次确认）
struct ControlView: View {
    @EnvironmentObject var store: VehicleStore
    @State private var pending: PendingRemote?
    @State private var acTemp = 24
    @State private var showTemperaturePage = false

    private var s: VehicleStatus { store.status }
    private let columns = [GridItem(.flexible(), spacing: 14),
                           GridItem(.flexible(), spacing: 14)]

    var body: some View {
        PageScaffold(title: "控车",
                     subtitle: liveSubtitle + " · 执行前二次确认") {
            LazyVGrid(columns: columns, spacing: 14) {
                acCard
                defrostSeatCard
                lockCard
                windowCard
                engineCard
                findCard
            }
            Text("车窗与天窗仅支持远程关闭，单窗与开启待接入。快速降温、快速升温、AUTO、除霜、座椅加热云端命令未验证，标待接入，验证后自动点亮。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .remoteConfirm($pending)
        .sheet(isPresented: $showTemperaturePage) {
            TemperaturePage()
                .environmentObject(store)
        }
    }

    private var liveSubtitle: String {
        var parts: [String] = []
        if let locked = s.locked { parts.append(locked ? "已闭锁" : "已开锁") }
        if s.windowsClosed == false { parts.append("车窗未关") }
        if let engine = s.engineOn { parts.append(engine ? "发动机已启动" : "发动机已熄火") }
        parts.append(syncText(s.updated))
        return parts.joined(separator: " · ")
    }

    private var acCard: some View {
        GridCard(title: "空调温度",
                 bigStatus: fmt(s.cabinTemp, digits: 1, unit: " °C"),
                 subStatus: s.cabinTemp == nil ? "云端未返回车内温度 · 目标 \(acTemp)°C" : "车内温度 · 目标 \(acTemp)°C · 点卡进温度控制",
                 icon: { FanIconCircle() }) {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    CapsuleAction(title: "−") { acTemp = max(18, acTemp - 1) }
                    CapsuleAction(title: "\(acTemp)°C") { showTemperaturePage = true }
                    CapsuleAction(title: "+") { acTemp = min(30, acTemp + 1) }
                }
                HStack(spacing: 8) {
                    CapsuleAction(title: "开空调", active: true) {
                        pending = .make("空调",
                                        detail: "将开启空调，设定 \(acTemp)℃，运行约 15 分钟",
                                        temperature: acTemp)
                    }
                    CapsuleAction(title: "关空调") {
                        pending = .make("关空调", detail: "将关闭空调")
                    }
                }
            }
        }
    }

    private var defrostSeatCard: some View {
        GridCard(title: "除霜座椅",
                 bigStatus: "6 项待接入",
                 subStatus: "云端命令未验证，验证后自动点亮",
                 icon: { IconCircle(system: "thermometer.sun.fill") }) {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    CapsuleAction(title: "快速降温", pending: true)
                    CapsuleAction(title: "快速升温", pending: true)
                }
                HStack(spacing: 8) {
                    CapsuleAction(title: "前除霜", pending: true)
                    CapsuleAction(title: "后除霜", pending: true)
                }
                HStack(spacing: 8) {
                    CapsuleAction(title: "主驾加热", pending: true)
                    CapsuleAction(title: "副驾加热", pending: true)
                }
            }
        }
    }

    private var lockCard: some View {
        GridCard(title: "车锁",
                 bigStatus: s.locked.map { $0 ? "已闭锁" : "已开锁" } ?? "状态未知",
                 statusAlert: s.locked == false,
                 subStatus: "四门状态 · \(syncText(s.updated))",
                 icon: {
                     IconCircle(system: s.locked == true ? "lock.fill" : "lock.open.fill",
                                active: s.locked == true)
                 }) {
            HStack(spacing: 8) {
                CapsuleAction(title: "闭锁", active: s.locked == true) {
                    pending = .make("闭锁", detail: "将远程闭锁车门")
                }
                CapsuleAction(title: "解锁", active: s.locked == false) {
                    pending = .make("解锁", detail: "将远程解锁车门")
                }
            }
        }
    }

    private var windowCard: some View {
        let allClosed = s.windowsClosed == true && s.sunroofClosed == true
        return GridCard(title: "车窗天窗",
                        bigStatus: s.windowsClosed == nil ? "状态未知"
                            : (allClosed ? "全部已关" : "未全关"),
                        statusAlert: s.windowsClosed == false || s.sunroofClosed == false,
                        subStatus: "车窗\(s.windowsClosed.map { $0 ? "全关" : "未关" } ?? "未知") · 天窗\(s.sunroofClosed.map { $0 ? "已关" : "未关" } ?? "未知")",
                        icon: { WindowIconCircle(active: s.windowsClosed == false) }) {
            HStack(spacing: 8) {
                CapsuleAction(title: "关全车窗") {
                    pending = .make("关窗", detail: "将远程关闭全车车窗")
                }
                CapsuleAction(title: "关天窗") {
                    pending = .make("关天窗", detail: "将远程关闭天窗")
                }
            }
        }
    }

    private var engineCard: some View {
        GridCard(title: "发动机",
                 bigStatus: s.engineOn.map { $0 ? "已启动" : "已熄火" } ?? "状态未知",
                 statusAlert: s.engineOn == true,
                 subStatus: "远程运行约 15 分钟",
                 icon: { IconCircle(system: "power", active: s.engineOn == true) }) {
            HStack(spacing: 8) {
                CapsuleAction(title: "远程启动", active: s.engineOn == true) {
                    pending = .make("启动", detail: "将远程启动发动机，运行约 15 分钟")
                }
                CapsuleAction(title: "熄火") {
                    pending = .make("熄火", detail: "将远程熄火")
                }
            }
        }
    }

    private var findCard: some View {
        GridCard(title: "寻车",
                 bigStatus: (s.latitude != nil && s.longitude != nil)
                     ? "位置已同步" : "位置未知",
                 subStatus: "停车位置 · \(syncText(s.updated))",
                 icon: { IconCircle(system: "mappin.and.ellipse") }) {
            HStack(spacing: 8) {
                CapsuleAction(title: "闪灯") {
                    pending = .make("闪灯", detail: "将闪烁车灯一次")
                }
                CapsuleAction(title: "鸣笛") {
                    pending = .make("鸣笛", detail: "将鸣笛一次，请注意不要扰民")
                }
                CapsuleAction(title: "寻车", active: true) {
                    pending = .make("寻车", detail: "将闪灯鸣笛寻车")
                }
            }
        }
    }
}

// MARK: - 温度控制大页（大座舱俯视点选开关）
struct TemperaturePage: View {
    @EnvironmentObject var store: VehicleStore
    @Environment(\.dismiss) private var dismiss
    @State private var pending: PendingRemote?
    @State private var temp = 24
    @State private var duration = 15

    private var s: VehicleStatus { store.status }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 8) {
                            StatusTag(text: s.cabinTemp == nil ? "车内温度云端未返回" : "车内 \(fmt(s.cabinTemp, digits: 1, unit: "°C"))")
                            StatusTag(text: s.engineOn.map { $0 ? "发动机已启动" : "发动机已熄火" }
                                      ?? "发动机状态未知",
                                      alert: s.engineOn == true)
                            StatusTag(text: syncText(s.updated))
                        }
                        cabinCard
                        tempCard
                        Text("前除霜、后除霜、主副驾座椅加热、快速降温、AUTO、快速升温云端命令未验证，标待接入，验证后自动点亮。温度设定与空调开关可真正下发。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                }
            }
            .navigationTitle("温度控制")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    RefreshButton()
                }
            }
            .remoteConfirm($pending)
        }
    }

    private var cabinCard: some View {
        GlassCard {
            GeometryReader { geo in
                let w = geo.size.width, h = geo.size.height
                ZStack {
                    CabinTopView()
                    switchChip(title: "前除霜", system: "windshield.front.and.heat.waves")
                        .position(x: w / 2, y: h * 0.10)
                    switchChip(title: "主驾加热", system: "heat.waves")
                        .position(x: w * 0.27, y: h * 0.44)
                    switchChip(title: "副驾加热", system: "heat.waves")
                        .position(x: w * 0.73, y: h * 0.44)
                    switchChip(title: "后除霜", system: "windshield.rear.and.heat.waves")
                        .position(x: w / 2, y: h * 0.90)
                }
            }
            .frame(height: 360)
        }
    }

    /// 座舱点选开关：待接入灰显，不假装能控制。
    private func switchChip(title: String, system: String) -> some View {
        VStack(spacing: 3) {
            Image(systemName: system)
                .font(.system(size: 20, weight: .medium))
                .frame(width: 30, height: 30, alignment: .center)
                .foregroundStyle(.secondary)
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            PendingBadge()
        }
        .frame(width: 84, height: 68)
        .background(Color.surface.opacity(0.92),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.hairline, lineWidth: 0.7)
        }
        .shadow(color: Color.cardShadow, radius: 8, x: 0, y: 3)
        .opacity(0.85)
    }

    private var tempCard: some View {
        GlassCard {
            VStack(spacing: 12) {
                HStack {
                    Button { temp = max(18, temp - 1) } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 48 * IconSpec.ratio, weight: .semibold))
                            .frame(width: 48, height: 48)
                            .background(Color.chipBG, in: Circle())
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    VStack(spacing: 2) {
                        Text("\(temp)°")
                            .font(.system(size: 36, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color.ink)
                        Text("设置温度")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button { temp = min(30, temp + 1) } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 48 * IconSpec.ratio, weight: .semibold))
                            .foregroundStyle(Color.sunset)
                            .frame(width: 48, height: 48)
                            .background(Color.chipBG, in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                HStack(spacing: 10) {
                    CapsuleAction(title: "快速降温", pending: true)
                    CapsuleAction(title: "AUTO", pending: true)
                    CapsuleAction(title: "快速升温", pending: true)
                }
                HStack(spacing: 10) {
                    CapsuleAction(title: "开空调", active: true) {
                        pending = .make("空调",
                                        detail: "将开启空调，设定 \(temp)℃，运行约 15 分钟",
                                        temperature: temp)
                    }
                    CapsuleAction(title: "关空调") {
                        pending = .make("关空调", detail: "将关闭空调")
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("运行时长（当前云端固定约 15 分钟，其他档位待接入）")
                        .font(.footnote).foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        ForEach([5, 10, 15, 20, 30], id: \.self) { m in
                            CapsuleAction(title: "\(m)分",
                                          active: m == duration,
                                          pending: m != 15) {
                                duration = m
                            }
                        }
                    }
                }
            }
        }
    }
}
