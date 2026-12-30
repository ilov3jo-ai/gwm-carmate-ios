import SwiftUI
import UIKit

// MARK: - 统一视觉令牌（整 App 一套，深浅跟随系统）
// 落日橙只表示：开启 / 选中 / 提醒。关闭、未生效一律浅灰，颜色含义不混淆。
extension Color {
    private static func adaptive(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }
    private static func rgb(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> UIColor {
        UIColor(red: r, green: g, blue: b, alpha: a)
    }
    static let sunset = Color(red: 1.0, green: 0.549, blue: 0.235) // #FF8C3C
    static let pageBG = adaptive(light: rgb(0.965, 0.960, 0.945), dark: rgb(0.11, 0.12, 0.15))
    static let ink = adaptive(light: rgb(0.13, 0.16, 0.21), dark: rgb(0.92, 0.93, 0.95))
    static let cardFill = adaptive(light: rgb(1, 0.985, 0.955, 0.78), dark: rgb(0.19, 0.20, 0.24, 0.66))
    static let surface = adaptive(light: rgb(1, 1, 1, 0.88), dark: rgb(0.20, 0.21, 0.25, 0.86))
    static let chipBG = adaptive(light: rgb(0.93, 0.93, 0.94), dark: rgb(0.25, 0.26, 0.30))
    static let hairline = adaptive(light: rgb(0, 0, 0, 0.05), dark: rgb(1, 1, 1, 0.08))
    static let cardShadow = adaptive(light: rgb(0.45, 0.40, 0.32, 0.10), dark: rgb(0, 0, 0, 0.22))
    static let tabBarBG = adaptive(light: rgb(1, 0.99, 0.97, 0.88), dark: rgb(0.14, 0.15, 0.18, 0.88))
    static let sunsetGlow = adaptive(light: rgb(1.0, 0.549, 0.235, 0.10), dark: rgb(1.0, 0.549, 0.235, 0.12))
    static let bgTop = adaptive(light: rgb(0.98, 0.975, 0.955), dark: rgb(0.13, 0.14, 0.17))
    static let bgBottom = adaptive(light: rgb(0.945, 0.940, 0.920), dark: rgb(0.09, 0.10, 0.13))
}

struct AppBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color.bgTop, Color.pageBG, Color.bgBottom],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Color.sunsetGlow, .clear],
                           center: .top, startRadius: 0, endRadius: 380)
        }
        .ignoresSafeArea()
    }
}

// MARK: - 液态玻璃卡片
// glassEffect 是 iOS 26 SDK（Xcode 26 / Swift 6.2+）才有的符号，
// #available 只是运行时检查，旧 SDK 编译期不认识它，会直接报错。
// 所以用编译器版本做条件编译：新 SDK 编译出真液态玻璃，
// 旧 SDK（如 Xcode 16.4 / iOS 18.5 SDK）整段不参与编译，
// 改走毛玻璃材质 + 高光渐变回退，质感尽量贴近，不删视觉。
struct GlassSurface: ViewModifier {
    var radius: CGFloat = 20
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content
                .background { shape.fill(Color.cardFill) }
                .glassEffect(.regular, in: shape)
                .overlay { shape.stroke(Color.hairline, lineWidth: 0.7) }
                .shadow(color: Color.cardShadow, radius: 14, x: 0, y: 6)
        } else {
            materialGlass(content, shape: shape)
        }
        #else
        materialGlass(content, shape: shape)
        #endif
    }

    /// 毛玻璃回退：ultraThinMaterial 模糊 + 暖白/深灰填充 +
    /// 顶部镜面高光渐变 + 底部极淡落日橙反光 + 发丝描边，
    /// 模拟液态玻璃的透光与边缘高光，深浅模式都成立。
    @ViewBuilder
    private func materialGlass(_ content: Content, shape: RoundedRectangle) -> some View {
        content
            .background {
                shape.fill(.ultraThinMaterial)
                    .overlay { shape.fill(Color.cardFill) }
                    .overlay {
                        shape.fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.22),
                                         Color.white.opacity(0.06),
                                         Color.clear,
                                         Color.sunsetGlow],
                                startPoint: .top, endPoint: .bottom)
                        )
                    }
            }
            .overlay { shape.stroke(Color.hairline, lineWidth: 0.7) }
            .overlay {
                // 顶边高光线，模拟玻璃边缘折射
                shape.stroke(
                    LinearGradient(colors: [Color.white.opacity(0.32), Color.clear],
                                   startPoint: .top, endPoint: .center),
                    lineWidth: 0.8)
            }
            .shadow(color: Color.cardShadow, radius: 14, x: 0, y: 6)
    }
}

extension View {
    func glassCard(radius: CGFloat = 20) -> some View { modifier(GlassSurface(radius: radius)) }
}

struct GlassCard<Content: View>: View {
    var padding: CGFloat = 14
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard()
    }
}

// MARK: - 统一图标（全 App 同一规格：圆底 + 居中图标）
enum IconSpec {
    static let buttonCircle: CGFloat = 56
    static let cardCircle: CGFloat = 40
    static let navCircle: CGFloat = 34
    /// 小图标大圆底：图标等比例占框 38%（约三分之一强），
    /// 左右、上下各留 31% 对称留白，图标圆心与框圆心严格重合。
    static let ratio: CGFloat = 0.38
    static func glyphSize(for diameter: CGFloat) -> CGFloat { diameter * ratio }
    static func glyphBox(for diameter: CGFloat) -> CGFloat { diameter * ratio }
}

struct IconCircle: View {
    var system: String
    var active: Bool = false
    var diameter: CGFloat = IconSpec.cardCircle
    var body: some View {
        ZStack {
            Circle().fill(active ? Color.sunset.opacity(0.16) : Color.chipBG)
            Image(systemName: system)
                .font(.system(size: IconSpec.glyphSize(for: diameter),
                              weight: .medium))
                .foregroundStyle(active ? Color.sunset : Color.ink)
                .frame(width: IconSpec.glyphBox(for: diameter),
                       height: IconSpec.glyphBox(for: diameter),
                       alignment: .center)
        }
        .frame(width: diameter, height: diameter)
    }
}

/// 空调四叶风扇图标：主页与控车共用同一画法（X 形四瓣）。
struct FanIcon: View {
    var color: Color = Color.ink
    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            ZStack {
                ForEach(0..<4, id: \.self) { i in
                    Ellipse()
                        .fill(color)
                        .frame(width: s * 0.34, height: s * 0.52)
                        .offset(y: -s * 0.24)
                        .rotationEffect(.degrees(Double(i) * 90 + 45))
                }
                Circle().fill(color).frame(width: s * 0.16, height: s * 0.16)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

struct FanIconCircle: View {
    var active: Bool = false
    var diameter: CGFloat = IconSpec.cardCircle
    var body: some View {
        ZStack {
            Circle().fill(active ? Color.sunset.opacity(0.16) : Color.chipBG)
            FanIcon(color: active ? Color.sunset : Color.ink)
                .frame(width: IconSpec.glyphBox(for: diameter), height: IconSpec.glyphBox(for: diameter))
        }
        .frame(width: diameter, height: diameter)
    }
}

/// 车窗图标（自绘梯形侧窗，全 App 共用）。
struct CarWindowIcon: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let outline = Path { p in
                p.move(to: CGPoint(x: w * 0.10, y: h * 0.92))
                p.addQuadCurve(to: CGPoint(x: w * 0.30, y: h * 0.10),
                               control: CGPoint(x: w * 0.16, y: h * 0.42))
                p.addLine(to: CGPoint(x: w * 0.76, y: h * 0.10))
                p.addQuadCurve(to: CGPoint(x: w * 0.94, y: h * 0.92),
                               control: CGPoint(x: w * 0.88, y: h * 0.48))
                p.closeSubpath()
            }
            ZStack {
                outline.fill(.foreground.opacity(0.14))
                outline.stroke(.foreground,
                               style: StrokeStyle(lineWidth: max(1.4, w * 0.07),
                                                  lineCap: .round, lineJoin: .round))
                Path { p in
                    p.move(to: CGPoint(x: w * 0.57, y: h * 0.12))
                    p.addLine(to: CGPoint(x: w * 0.57, y: h * 0.90))
                }
                .stroke(.foreground.opacity(0.75),
                        style: StrokeStyle(lineWidth: max(1.0, w * 0.045), lineCap: .round))
            }
        }
    }
}

struct WindowIconCircle: View {
    var active: Bool = false
    var diameter: CGFloat = IconSpec.cardCircle
    var body: some View {
        ZStack {
            Circle().fill(active ? Color.sunset.opacity(0.16) : Color.chipBG)
            CarWindowIcon()
                .frame(width: IconSpec.glyphBox(for: diameter), height: diameter * 0.34)
                .foregroundStyle(active ? Color.sunset : Color.ink)
        }
        .frame(width: diameter, height: diameter)
    }
}

// MARK: - 全页统一刷新按钮
struct RefreshButton: View {
    @EnvironmentObject var store: VehicleStore
    var body: some View {
        Button {
            Task { await store.refresh() }
        } label: {
            ZStack {
                Circle().fill(Color.surface)
                Circle().stroke(Color.hairline, lineWidth: 0.7)
                if store.isBusy {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: IconSpec.glyphSize(for: IconSpec.cardCircle), weight: .medium))
                        .foregroundStyle(Color.ink)
                }
            }
            .frame(width: IconSpec.cardCircle, height: IconSpec.cardCircle)
            .shadow(color: Color.cardShadow, radius: 6, x: 0, y: 3)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("刷新车辆状态")
    }
}

// MARK: - 页面骨架（五页同一页头/边距/刷新位置，不割裂）
struct PageScaffold<Content: View>: View {
    @EnvironmentObject var store: VehicleStore
    var title: String
    var subtitle: String = ""
    @ViewBuilder var content: Content
    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(title)
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(Color.ink)
                            if !subtitle.isEmpty {
                                Text(subtitle)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                        }
                        Spacer()
                        RefreshButton()
                    }
                    content
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 20)
            }
            .refreshable { await store.refresh() }
        }
    }
}

/// 状态标签：异常/开启落日橙，正常安静灰。文字不遮挡。
struct StatusTag: View {
    var text: String
    var alert: Bool = false
    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(alert ? Color.sunset : Color.secondary.opacity(0.55))
                .frame(width: 6, height: 6)
            Text(text)
                .font(.caption.weight(.medium))
                .foregroundStyle(alert ? Color.sunset : Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(alert ? Color.sunset.opacity(0.13) : Color.chipBG, in: Capsule())
    }
}

struct PendingBadge: View {
    var body: some View {
        Text("待接入")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 5)
            .padding(.vertical, 3)
            .background(Color.chipBG, in: Capsule())
    }
}

enum ButtonSize {
    static let primary: CGFloat = 56
    static let field: CGFloat = 52
}

func syncText(_ raw: String) -> String {
    let trimmed = raw.trimmingCharacters(in: .whitespaces)
    if trimmed.isEmpty || trimmed == "尚未同步" { return "尚未同步" }
    var date: Date?
    if let ts = Double(trimmed), ts > 1_000_000_000 {
        date = Date(timeIntervalSince1970: ts > 1e12 ? ts / 1000 : ts)
    } else {
        for f in ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm", "yyyy/MM/dd HH:mm:ss"] {
            let df = DateFormatter()
            df.dateFormat = f
            df.locale = Locale(identifier: "zh_CN")
            if let d = df.date(from: trimmed) { date = d; break }
        }
    }
    guard let date else { return "同步于 \(trimmed)" }
    let mins = Int(Date().timeIntervalSince(date) / 60)
    if mins < 1 { return "刚刚同步" }
    if mins < 60 { return "\(mins) 分钟前同步" }
    if mins < 60 * 24 { return "\(mins / 60) 小时前同步" }
    let df = DateFormatter()
    df.dateFormat = "M月d日 HH:mm"
    df.locale = Locale(identifier: "zh_CN")
    return "同步于 \(df.string(from: date))"
}

func fmt(_ v: Double?, digits: Int = 0, unit: String = "") -> String {
    guard let v, v.isFinite else { return "--" }
    return String(format: "%.\(digits)f", v) + unit
}

// MARK: - 远程二次确认（所有远控统一）
struct PendingRemote: Identifiable {
    let id = UUID()
    var action: String
    var title: String
    var message: String
    var confirmTitle: String
    var temperature: Int = 24
    var destructive: Bool = false

    static func make(_ action: String, detail: String, temperature: Int = 24) -> PendingRemote {
        PendingRemote(action: action,
                      title: "确认\(action)？",
                      message: detail + "。指令下发后车辆执行通常需 5–15 秒。",
                      confirmTitle: "确认\(action)",
                      temperature: temperature,
                      destructive: action == "解锁")
    }
}

struct RemoteConfirm: ViewModifier {
    @EnvironmentObject var store: VehicleStore
    @Binding var pending: PendingRemote?
    func body(content: Content) -> some View {
        content.confirmationDialog(
            pending?.title ?? "",
            isPresented: Binding(get: { pending != nil },
                                 set: { if !$0 { pending = nil } }),
            titleVisibility: .visible
        ) {
            if let p = pending {
                Button(p.confirmTitle, role: p.destructive ? .destructive : nil) {
                    let action = p.action, temp = p.temperature
                    pending = nil
                    Task { await store.remote(action, temperature: temp) }
                }
                Button("取消", role: .cancel) { pending = nil }
            }
        } message: {
            Text(pending?.message ?? "")
        }
    }
}

extension View {
    func remoteConfirm(_ pending: Binding<PendingRemote?>) -> some View {
        modifier(RemoteConfirm(pending: pending))
    }
}

/// 操作胶囊：开启/主操作落日橙，关闭浅灰，待接入禁用灰。
struct CapsuleAction: View {
    var title: String
    var active: Bool = false
    var pending: Bool = false
    var action: () -> Void = {}
    var body: some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Text(title)
                    .font(pending ? .caption.weight(.semibold)
                          : .footnote.weight(.semibold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                if pending { PendingBadge().fixedSize() }
            }
            .padding(.horizontal, 4)
            .foregroundStyle(pending ? Color.secondary
                             : (active ? Color.white : Color.ink))
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .background(pending ? Color.chipBG.opacity(0.6)
                        : (active ? Color.sunset : Color.chipBG),
                        in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(pending)
        .opacity(pending ? 0.75 : 1)
    }
}

/// 方格卡骨架（控车六卡同一格局）
struct GridCard<Icon: View, Actions: View>: View {
    var title: String
    var bigStatus: String
    var statusAlert: Bool = false
    var subStatus: String
    @ViewBuilder var icon: Icon
    @ViewBuilder var actions: Actions
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ink)
                    .lineLimit(1)
                Spacer()
                icon
            }
            Text(bigStatus)
                .font(.headline)
                .foregroundStyle(statusAlert ? Color.sunset : Color.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(subStatus)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            actions
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 196, maxHeight: .infinity, alignment: .topLeading)
        .glassCard()
    }
}
