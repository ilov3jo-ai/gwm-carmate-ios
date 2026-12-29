import SwiftUI

struct ProfileView: View {
    @EnvironmentObject var store: VehicleStore
    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
            VStack(spacing: 14) {
                PageHeader(eyebrow: "PROFILE / 05", title: "我的",
                           subtitle: "账号已登录 · 数据保存在本机")
                GlassCard {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(store.status.modelName).font(.system(.title3, design: .rounded).weight(.bold)).foregroundStyle(Color.ink)
                        Text("长城汽车账号 \(store.phoneMasked) · 已登录").foregroundStyle(.secondary)
                        if !store.status.vinMasked.isEmpty {
                            Text("VIN \(store.status.vinMasked)").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                if store.vehicles.count > 1 {
                    GlassCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("切换车辆").font(.headline)
                            ForEach(store.vehicles) { v in
                                Button {
                                    store.selectVehicle(v.vin)
                                } label: {
                                    HStack {
                                        Text(v.displayName)
                                        Spacer()
                                        if v.vin == store.selectedVin {
                                            Image(systemName: "checkmark").foregroundStyle(Color.sunset)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                // 没有的功能不硬加：这里只放真实信息，不放点不动的假入口
                GlassCard {
                    HStack {
                        Text("关于 CarMate").foregroundStyle(Color.ink)
                        Spacer()
                        Text("v0.1").foregroundStyle(.secondary)
                    }
                }
                Button("退出登录", role: .destructive) { store.logout() }.disabled(store.isBusy)
            }
            .padding(.horizontal, 18).padding(.vertical, 14)
            }
        }
    }
}
