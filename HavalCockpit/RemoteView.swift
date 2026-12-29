import SwiftUI

struct RemoteView: View {
    @EnvironmentObject var store: VehicleStore
    @State private var confirm: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                PageHeader(eyebrow: "REMOTE / 02", title: "远控",
                           subtitle: "云端加密通道 · 指令二次确认 · 通常 5–15 秒生效")
                HStack(spacing: 12) {
                    action("闭锁", "lock.fill")
                    action("解锁", "lock.open.fill")
                }
                Text("舒适 & 便捷").font(.headline).frame(maxWidth: .infinity, alignment: .leading)
                grid([("空调", "snowflake"), ("关空调", "snowflake.slash"),
                      ("关窗", "rectangle.split.2x2"), ("关天窗", "square")])
                Text("车辆 & 安全").font(.headline).frame(maxWidth: .infinity, alignment: .leading)
                grid([("启动", "power"), ("熄火", "poweroff"),
                      ("鸣笛", "speaker.wave.2.fill"), ("闪灯", "bolt.fill")])
                grid([("寻车", "location.fill")])
                Text("指令会直接作用于车辆，请确认车辆周边安全。远程启动/空调运行期间，上一条指令未执行完时新指令会被车端拒绝（-114），稍候再按。")
                    .font(.footnote).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(20)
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

    private func grid(_ items: [(String, String)]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()),
                            GridItem(.flexible()), GridItem(.flexible())]) {
            ForEach(items, id: \.0) { a in
                Button { confirm = a.0 } label: {
                    VStack(spacing: 6) { Image(systemName: a.1); Text(a.0).font(.subheadline) }
                        .frame(maxWidth: .infinity).padding(.vertical, 10)
                }
                .buttonStyle(.bordered)
                .disabled(store.isBusy)
            }
        }
    }

    private func action(_ t: String, _ icon: String) -> some View {
        Button { confirm = t } label: {
            GlassCard {
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: icon)
                    Text(t).font(.title3.bold())
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
        .disabled(store.isBusy)
    }
}
