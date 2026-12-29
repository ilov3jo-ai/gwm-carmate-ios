import SwiftUI

struct ProfileView: View {
    @EnvironmentObject var store: VehicleStore
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                PageHeader(eyebrow: "PROFILE / 05", title: "我的",
                           subtitle: "账号已登录 · 数据保存在本机")
                GlassCard {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(store.status.modelName).font(.title.bold())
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
                                            Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                GlassCard {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(["行程轨迹", "桌面组件", "官方 APP", "数据诊断",
                                 "车辆与账号管理", "私有云", "外观模式",
                                 "隐私与数据", "关于 GWM CarMate v0.1"], id: \.self) { r in
                            HStack {
                                Text(r); Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Button("退出登录", role: .destructive) { store.logout() }.disabled(store.isBusy)
            }
            .padding(20)
        }
    }
}
