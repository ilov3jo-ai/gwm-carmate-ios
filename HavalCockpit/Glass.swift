import SwiftUI

/// CarMate 统一视觉令牌：轻盈浅色为主，落日橙只做选中与点缀。
extension Color {
    /// 落日橙 #FF8C3C，仅用于选中态、主按钮和小面积点缀
    static let sunset = Color(red: 1.0, green: 0.549, blue: 0.235)
    /// 近白浅灰蓝页面底
    static let pageBG = Color(red: 0.965, green: 0.975, blue: 0.985)
    /// 深灰蓝正文色，浅底上不用纯黑
    static let ink = Color(red: 0.13, green: 0.16, blue: 0.21)
}

/// 全页背景：近白浅灰蓝 + 顶部一抹极淡的暖光，深浅模式都保持轻盈。
struct AppBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.975, green: 0.985, blue: 1.0),
                         Color.pageBG,
                         Color(red: 0.945, green: 0.960, blue: 0.980)],
                startPoint: .top, endPoint: .bottom)
            RadialGradient(
                colors: [Color.sunset.opacity(0.10), .clear],
                center: .top, startRadius: 0, endRadius: 380)
        }
        .ignoresSafeArea()
    }
}

/// 浅色玻璃卡片：白底半透明、统一圆角 22、极细边框、柔和投影。
struct GlassCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(Color.white.opacity(0.72))
                    }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Color.black.opacity(0.05), lineWidth: 0.7)
            }
            .shadow(color: Color(red: 0.35, green: 0.45, blue: 0.60).opacity(0.10),
                    radius: 14, x: 0, y: 6)
    }
}

/// 页头：标题收小，层级靠字重和灰度拉开，大面积留白。
struct PageHeader: View {
    var eyebrow: String
    var title: String
    var subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(eyebrow)
                .font(.caption2.weight(.semibold))
                .tracking(1.2)
                .foregroundStyle(Color.sunset)
            Text(title)
                .font(.title2.weight(.bold))
                .foregroundStyle(Color.ink)
            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 状态胶囊：白色半透明底 + 深色字，浮在浅色场景上。
struct StatusCapsule: View {
    var icon: String
    var text: String
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.sunset)
            Text(text)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.ink)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Color.white.opacity(0.88), in: Capsule())
        .overlay { Capsule().stroke(Color.black.opacity(0.05), lineWidth: 0.7) }
        .shadow(color: .black.opacity(0.06), radius: 8, x: 0, y: 3)
    }
}

/// 浅色场景：淡蓝天 + 柔和暖阳 + 浅灰蓝远山 + 近白地面，纯 SwiftUI 绘制。
struct SunsetScene: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                LinearGradient(
                    colors: [Color(red: 0.88, green: 0.93, blue: 0.99),
                             Color(red: 0.96, green: 0.96, blue: 0.98),
                             Color(red: 1.0, green: 0.95, blue: 0.89)],
                    startPoint: .top, endPoint: .bottom)
                // 柔和暖阳，只做一抹点缀
                Circle()
                    .fill(RadialGradient(
                        colors: [Color(red: 1.0, green: 0.82, blue: 0.58).opacity(0.95),
                                 Color.sunset.opacity(0.0)],
                        center: .center, startRadius: 0, endRadius: h * 0.42))
                    .frame(width: h * 0.84, height: h * 0.84)
                    .position(x: w * 0.78, y: h * 0.34)
                Circle()
                    .fill(Color.white.opacity(0.9))
                    .frame(width: h * 0.20, height: h * 0.20)
                    .position(x: w * 0.78, y: h * 0.34)
                // 远山，浅灰蓝
                Path { p in
                    p.move(to: CGPoint(x: 0, y: h * 0.76))
                    p.addLine(to: CGPoint(x: w * 0.22, y: h * 0.54))
                    p.addLine(to: CGPoint(x: w * 0.42, y: h * 0.70))
                    p.addLine(to: CGPoint(x: w * 0.62, y: h * 0.50))
                    p.addLine(to: CGPoint(x: w * 0.82, y: h * 0.68))
                    p.addLine(to: CGPoint(x: w, y: h * 0.58))
                    p.addLine(to: CGPoint(x: w, y: h))
                    p.addLine(to: CGPoint(x: 0, y: h))
                    p.closeSubpath()
                }
                .fill(Color(red: 0.78, green: 0.85, blue: 0.93).opacity(0.55))
                // 地面，近白
                Rectangle()
                    .fill(LinearGradient(colors: [Color(red: 0.97, green: 0.97, blue: 0.98),
                                                  Color(red: 0.92, green: 0.94, blue: 0.97)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(height: h * 0.20)
                    .position(x: w / 2, y: h * 0.90)
                // 车影
                Ellipse()
                    .fill(Color(red: 0.45, green: 0.55, blue: 0.70).opacity(0.22))
                    .frame(width: w * 0.70, height: h * 0.06)
                    .position(x: w * 0.5, y: h * 0.89)
                    .blur(radius: 5)
            }
        }
    }
}

/// SUV 车身：银白车身 + 浅蓝车窗 + 一道落日橙轮廓线，纯 Path 绘制。
struct CarSilhouette: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                Path { p in
                    p.move(to: CGPoint(x: w * 0.03, y: h * 0.78))
                    p.addQuadCurve(to: CGPoint(x: w * 0.06, y: h * 0.58),
                                   control: CGPoint(x: w * 0.02, y: h * 0.66))
                    p.addLine(to: CGPoint(x: w * 0.16, y: h * 0.52))
                    p.addQuadCurve(to: CGPoint(x: w * 0.30, y: h * 0.30),
                                   control: CGPoint(x: w * 0.22, y: h * 0.34))
                    p.addQuadCurve(to: CGPoint(x: w * 0.62, y: h * 0.26),
                                   control: CGPoint(x: w * 0.46, y: h * 0.24))
                    p.addQuadCurve(to: CGPoint(x: w * 0.82, y: h * 0.48),
                                   control: CGPoint(x: w * 0.74, y: h * 0.30))
                    p.addQuadCurve(to: CGPoint(x: w * 0.96, y: h * 0.60),
                                   control: CGPoint(x: w * 0.92, y: h * 0.52))
                    p.addQuadCurve(to: CGPoint(x: w * 0.97, y: h * 0.78),
                                   control: CGPoint(x: w * 0.98, y: h * 0.70))
                    p.addLine(to: CGPoint(x: w * 0.90, y: h * 0.80))
                    p.addArc(center: CGPoint(x: w * 0.78, y: h * 0.80),
                             radius: w * 0.085,
                             startAngle: .degrees(0), endAngle: .degrees(180),
                             clockwise: true)
                    p.addLine(to: CGPoint(x: w * 0.34, y: h * 0.80))
                    p.addArc(center: CGPoint(x: w * 0.22, y: h * 0.80),
                             radius: w * 0.085,
                             startAngle: .degrees(0), endAngle: .degrees(180),
                             clockwise: true)
                    p.addLine(to: CGPoint(x: w * 0.03, y: h * 0.78))
                    p.closeSubpath()
                }
                .fill(LinearGradient(colors: [Color.white,
                                              Color(red: 0.82, green: 0.87, blue: 0.93),
                                              Color(red: 0.68, green: 0.75, blue: 0.85)],
                                     startPoint: .top, endPoint: .bottom))
                .shadow(color: Color(red: 0.40, green: 0.50, blue: 0.65).opacity(0.25),
                        radius: 10, x: 0, y: 6)
                // 车顶轮廓线，落日橙只出现这一道
                Path { p in
                    p.move(to: CGPoint(x: w * 0.16, y: h * 0.52))
                    p.addQuadCurve(to: CGPoint(x: w * 0.30, y: h * 0.30),
                                   control: CGPoint(x: w * 0.22, y: h * 0.34))
                    p.addQuadCurve(to: CGPoint(x: w * 0.62, y: h * 0.26),
                                   control: CGPoint(x: w * 0.46, y: h * 0.24))
                    p.addQuadCurve(to: CGPoint(x: w * 0.82, y: h * 0.48),
                                   control: CGPoint(x: w * 0.74, y: h * 0.30))
                }
                .stroke(Color.sunset.opacity(0.85),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round))
                // 车窗，浅蓝
                Path { p in
                    p.move(to: CGPoint(x: w * 0.24, y: h * 0.50))
                    p.addQuadCurve(to: CGPoint(x: w * 0.34, y: h * 0.34),
                                   control: CGPoint(x: w * 0.28, y: h * 0.38))
                    p.addLine(to: CGPoint(x: w * 0.47, y: h * 0.32))
                    p.addLine(to: CGPoint(x: w * 0.47, y: h * 0.50))
                    p.closeSubpath()
                    p.move(to: CGPoint(x: w * 0.51, y: h * 0.32))
                    p.addQuadCurve(to: CGPoint(x: w * 0.72, y: h * 0.46),
                                   control: CGPoint(x: w * 0.64, y: h * 0.32))
                    p.addLine(to: CGPoint(x: w * 0.51, y: h * 0.50))
                    p.closeSubpath()
                }
                .fill(LinearGradient(colors: [Color(red: 0.72, green: 0.84, blue: 0.95),
                                              Color(red: 0.55, green: 0.70, blue: 0.86)],
                                     startPoint: .top, endPoint: .bottom))
                // 腰线
                Path { p in
                    p.move(to: CGPoint(x: w * 0.08, y: h * 0.64))
                    p.addQuadCurve(to: CGPoint(x: w * 0.92, y: h * 0.62),
                                   control: CGPoint(x: w * 0.50, y: h * 0.58))
                }
                .stroke(Color.white.opacity(0.75), lineWidth: 1.5)
                // 车灯
                Capsule()
                    .fill(Color(red: 1.0, green: 0.88, blue: 0.60))
                    .frame(width: w * 0.055, height: h * 0.045)
                    .position(x: w * 0.935, y: h * 0.62)
                Capsule()
                    .fill(Color.red.opacity(0.75))
                    .frame(width: w * 0.04, height: h * 0.04)
                    .position(x: w * 0.055, y: h * 0.62)
                // 车轮
                ForEach([0.22, 0.78], id: \.self) { cx in
                    ZStack {
                        Circle().fill(Color(red: 0.16, green: 0.18, blue: 0.22))
                        Circle().stroke(Color.white.opacity(0.65), lineWidth: 2)
                            .padding(w * 0.022)
                        Circle().fill(Color.white.opacity(0.85))
                            .frame(width: w * 0.018, height: w * 0.018)
                    }
                    .frame(width: w * 0.15, height: w * 0.15)
                    .position(x: w * cx, y: h * 0.80)
                }
            }
        }
    }
}
