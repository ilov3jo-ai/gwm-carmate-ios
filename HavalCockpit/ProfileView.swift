import SwiftUI

// MARK: - 我的页（只放真实功能，账号/车辆图标与全 App 一致）
struct ProfileView: View {
    @EnvironmentObject var store: VehicleStore
    @AppStorage("carmate.customCarName") private var customName = ""
    @State private var showLogoutConfirm = false
    @State private var showClearConfirm = false

    private var displayName: String {
        customName.isEmpty
            ? (store.status.modelName.isEmpty ? "我的车辆" : store.status.modelName)
            : customName
    }

    var body: some View {
        PageScaffold(title: "我的", subtitle: "账号与本地记录设置") {
            accountCard
            vehicleCard
            recordCard
            listCard
            Button(role: .destructive) {
                showLogoutConfirm = true
            } label: {
                Text("退出登录")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity)
                    .frame(height: ButtonSize.primary)
                    .glassCard()
            }
            .buttonStyle(.plain)
        }
        .confirmationDialog("确认退出登录？", isPresented: $showLogoutConfirm,
                            titleVisibility: .visible) {
            Button("退出登录", role: .destructive) { store.logout() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("退出后需要重新用手机号验证码登录。本地轨迹与加油记录保留在本机。")
        }
        .confirmationDialog("清空本地记录？", isPresented: $showClearConfirm,
                            titleVisibility: .visible) {
            Button("清空轨迹与记录点", role: .destructive) { store.clearRecords() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("只清本机轨迹记录点，官方云端数据不受影响。手动加油记录不在此清除。")
        }
    }

    private var accountCard: some View {
        GlassCard {
            HStack(spacing: 14) {
                IconCircle(system: "person.fill", diameter: IconSpec.buttonCircle)
                VStack(alignment: .leading, spacing: 3) {
                    Text("CarMate 账号")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                    Text(store.phoneMasked.isEmpty ? "已登录" : store.phoneMasked)
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Spacer()
                StatusTag(text: "已登录")
            }
        }
    }

    private var vehicleCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    IconCircle(system: "car.fill", diameter: IconSpec.buttonCircle)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(displayName)
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                            .lineLimit(1)
                        Text(store.status.vinMasked.isEmpty
                             ? "当前车辆" : "当前车辆 · \(store.status.vinMasked)")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                if store.vehicles.count > 1 {
                    Text("切换车辆")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.ink)
                    ForEach(store.vehicles, id: \.vin) { vehicle in
                        Button {
                            store.selectVehicle(vehicle.vin)
                        } label: {
                            HStack {
                                Text(vehicle.displayName)
                                    .foregroundStyle(Color.ink)
                                    .lineLimit(1)
                                Spacer()
                                if vehicle.vin == store.selectedVin {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(Color.sunset)
                                        .font(.subheadline.weight(.bold))
                                }
                            }
                            .padding(.horizontal, 14)
                            .frame(height: 44)
                            .background(Color.chipBG,
                                        in: RoundedRectangle(cornerRadius: 14,
                                                             style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var recordCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("记录设置（本地）")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                    Spacer()
                    Toggle("", isOn: $store.recordingEnabled)
                        .labelsHidden()
                        .tint(Color.sunset)
                }
                Text("轨迹记录：App 打开且登录时定时记录位置、油量、里程，只存本机。间隔越短轨迹越准，也更耗电、越容易与官方 App 互相顶号。")
                    .font(.footnote).foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    ForEach([1, 5, 15, 30], id: \.self) { m in
                        CapsuleAction(title: "\(m) 分钟",
                                      active: store.recordIntervalMinutes == m) {
                            store.recordIntervalMinutes = m
                        }
                    }
                }
                Text("本地记录与官方云端数据分开标注，不混淆。当前本地记录点 \(store.records.count) 个。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var listCard: some View {
        GlassCard {
            VStack(spacing: 0) {
                listRow(system: "externaldrive.fill", title: "本地数据",
                        detail: "轨迹 · 行程 · 加油记录") {
                    showClearConfirm = true
                }
                Divider().overlay(Color.hairline).padding(.leading, 48)
                listRow(system: "circle.lefthalf.filled", title: "外观",
                        detail: "跟随系统深浅") {}
                Divider().overlay(Color.hairline).padding(.leading, 48)
                listRow(system: "info.circle.fill", title: "关于 CarMate",
                        detail: "版本 0.2.0 · 自用") {}
                Divider().overlay(Color.hairline).padding(.leading, 48)
                listRow(system: "doc.text.fill", title: "数据说明",
                        detail: "本地记录与官方云端分开") {}
            }
        }
    }

    private func listRow(system: String, title: String, detail: String,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                IconCircle(system: system, diameter: IconSpec.navCircle)
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.ink)
                Spacer()
                Text(detail)
                    .font(.footnote).foregroundStyle(.secondary)
                    .lineLimit(1)
            }
             .frame(height: 44)
        }
        .buttonStyle(.plain)
    }
}
