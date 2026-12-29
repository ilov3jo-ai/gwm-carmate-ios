import SwiftUI

struct RemoteView: View {
    @EnvironmentObject var store: VehicleStore
    @State private var confirm: String?

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 14) {
                    PageHeader(eyebrow: "REMOTE / 02", title: "远控",
                               subtitle: "指令二次确认 · 通常 5–15 秒生效")
                    HStack(spacing: 12) {
                        lockButton("闭锁", "lock.fill", filled: true)
                        lockButton("解锁", "lock.open.fill", filled: false)
                    }
                    sectionTitle("舒适 & 便捷")
                    grid([("空调", "snowflake"), ("关空调", "snowflake.slash"),
                          ("关窗", "rectangle.split.2x2"), ("关天窗", "square")])
                    sectionTitle("车辆 & 安全")
                    grid([("启动", "power"), ("熄火", "poweroff"),
                          ("鸣笛", "speaker.wave.2.fill"), ("闪灯", "bolt.fill"),
                          ("寻车", "location.fill")])
                    Text("指令会直接作用于车辆，请确认周边安全；上一条未执行完时新指令会被车端拒绝，稍候再按。")
                        .font(.footnote).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 4)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
            }
        }
        .confirmationDialog("确认执行？", isPresented: Binding(
            get: { confirm != nil }, set: { if !$0 { confirm = nil } })) {
            Button("确认") {
                if let c = confirm { Task { await store.remote(c) } }
                confirm = nil
            }
            Button("取消", role: .cancel) { confirm = nil }
        } message: { Text(confirm ?? "") }
    }

    private func sectionTitle(_ t: String) -> some View {
        Text(t)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 6)
    }

    /// 控制面板：四列浅色圆角按钮，尺寸统一，落日橙只点图标。
    private func grid(_ items: [(String, String)]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10),
                            GridItem(.flexible(), spacing: 10),
                            GridItem(.flexible(), spacing: 10),
                            GridItem(.flexible(), spacing: 10)],
                  spacing: 10) {
            ForEach(items, id: \.0) { a in
                Button { confirm = a.0 } label: {
                    VStack(spacing: 7) {
                        Image(systemName: a.1)
                            .font(.title3.weight(.medium))
                            .foregroundStyle(Color.sunset)
                        Text(a.0)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(Color.ink)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 76)
                    .background(Color.white.opacity(0.82),
                                in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(Color.black.opacity(0.05), lineWidth: 0.7)
                    }
                    .shadow(color: Color(red: 0.35, green: 0.45, blue: 0.60).opacity(0.08),
                            radius: 10, x: 0, y: 4)
                }
                .buttonStyle(.plain)
                .disabled(store.isBusy)
                .opacity(store.isBusy ? 0.55 : 1)
            }
        }
    }

    /// 闭锁 / 解锁一对大按钮：闭锁落日橙填充，解锁白色浅卡。
    private func lockButton(_ t: String, _ icon: String, filled: Bool) -> some View {
        Button { confirm = t } label: {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.title3.weight(.semibold))
                Text(t)
                    .font(.headline)
            }
            .foregroundStyle(filled ? Color.white : Color.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 64)
            .background {
                if filled {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(LinearGradient(colors: [Color.sunset,
                                                      Color(red: 0.98, green: 0.45, blue: 0.18)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                } else {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color.white.opacity(0.85))
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color.black.opacity(filled ? 0 : 0.05), lineWidth: 0.7)
            }
            .shadow(color: filled ? Color.sunset.opacity(0.35)
                                  : Color(red: 0.35, green: 0.45, blue: 0.60).opacity(0.10),
                    radius: 12, x: 0, y: 6)
        }
        .buttonStyle(.plain)
        .disabled(store.isBusy)
        .opacity(store.isBusy ? 0.55 : 1)
    }
}
