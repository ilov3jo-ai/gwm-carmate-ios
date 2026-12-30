import SwiftUI
import UIKit

/// 主页车辆图：优先爸爸自己上传的车图/图标，没有上传时用内置三代 H6 侧面图。
/// 状态叠加全部来自云端真值，nil 不显示，绝不假装状态。
struct CarHeroView: View {
    @AppStorage("carmate.customCarImagePath") private var customPath = ""
    var locked: Bool? = nil
    var windowsClosed: Bool? = nil
    var engineOn: Bool? = nil

    private var customImage: UIImage? {
        guard !customPath.isEmpty else { return nil }
        return UIImage(contentsOfFile: customPath)
    }

    var body: some View {
        ZStack {
            if let customImage {
                Image(uiImage: customImage)
                    .resizable()
                    .scaledToFit()
            } else {
                Image("CarHero")
                    .resizable()
                    .scaledToFit()
            }
            // 车窗未全关：玻璃区压暗提示（仅内置图坐标近似，自定义图只显示标签不叠加）
            if customImage == nil && windowsClosed == false {
                GeometryReader { geo in
                    Path { p in
                        let w = geo.size.width, h = geo.size.height
                        p.move(to: CGPoint(x: w * 0.16, y: h * 0.34))
                        p.addLine(to: CGPoint(x: w * 0.24, y: h * 0.12))
                        p.addLine(to: CGPoint(x: w * 0.55, y: h * 0.12))
                        p.addLine(to: CGPoint(x: w * 0.68, y: h * 0.34))
                        p.closeSubpath()
                    }
                    .fill(Color.black.opacity(0.28))
                }
            }
            if engineOn == true {
                GeometryReader { geo in
                    Circle()
                        .fill(Color(red: 1.0, green: 0.86, blue: 0.50).opacity(0.8))
                        .frame(width: 26, height: 26)
                        .blur(radius: 6)
                        .position(x: geo.size.width * 0.93, y: geo.size.height * 0.48)
                }
            }
            if let locked {
                VStack {
                    HStack {
                        Spacer()
                        Image(systemName: locked ? "lock.fill" : "lock.open.fill")
                            .font(.system(size: 26 * IconSpec.ratio, weight: .bold))
                            .foregroundStyle(locked ? Color.white : Color.sunset)
                            .frame(width: 30, height: 30)
                            .background(locked ? Color.sunset : Color.surface, in: Circle())
                            .overlay { Circle().stroke(Color.sunset.opacity(0.7), lineWidth: 1) }
                    }
                    Spacer()
                }
                .padding(4)
            }
        }
        .animation(.spring(response: 0.55, dampingFraction: 0.82), value: locked)
        .animation(.easeInOut(duration: 0.4), value: engineOn)
    }
}

/// 温度控制大页座舱俯视图（自绘示意：方向盘、前排两座、扶手、后排）。
/// 四个开关方块由调用方叠加在对应位置，点哪里开关哪里。
struct CabinTopView: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                RoundedRectangle(cornerRadius: 36, style: .continuous)
                    .fill(Color.surface)
                RoundedRectangle(cornerRadius: 36, style: .continuous)
                    .stroke(Color.hairline, lineWidth: 1)
                // 前挡风玻璃
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.skyTint)
                    .frame(width: w * 0.78, height: h * 0.10)
                    .position(x: w / 2, y: h * 0.10)
                // 方向盘（左前）
                Circle()
                    .stroke(Color.ink.opacity(0.55), lineWidth: 5)
                    .frame(width: w * 0.20, height: w * 0.20)
                    .position(x: w * 0.27, y: h * 0.22)
                Circle()
                    .fill(Color.ink.opacity(0.35))
                    .frame(width: w * 0.05, height: w * 0.05)
                    .position(x: w * 0.27, y: h * 0.22)
                // 前排座椅
                seat.frame(width: w * 0.34, height: h * 0.30)
                    .position(x: w * 0.27, y: h * 0.42)
                seat.frame(width: w * 0.34, height: h * 0.30)
                    .position(x: w * 0.73, y: h * 0.42)
                // 中央扶手
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.chipBG)
                    .frame(width: w * 0.13, height: h * 0.34)
                    .position(x: w / 2, y: h * 0.44)
                // 后排座椅
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color.chipBG)
                    .overlay {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(Color.hairline, lineWidth: 1)
                    }
                    .frame(width: w * 0.80, height: h * 0.20)
                    .position(x: w / 2, y: h * 0.74)
                // 后挡风玻璃
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.skyTint)
                    .frame(width: w * 0.74, height: h * 0.08)
                    .position(x: w / 2, y: h * 0.92)
            }
        }
    }

    private var seat: some View {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
            .fill(Color.chipBG)
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Color.hairline, lineWidth: 1)
            }
            .overlay(alignment: .top) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.surface)
                    .frame(width: 44, height: 20)
                    .padding(.top, 8)
            }
    }
}

extension Color {
    static let skyTint = Color(red: 0.62, green: 0.78, blue: 0.92).opacity(0.45)
}
