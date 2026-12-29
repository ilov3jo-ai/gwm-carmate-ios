import SwiftUI

struct RootView: View {
    @EnvironmentObject var store: VehicleStore
    var body: some View {
        Group {
            if store.isLoggedIn {
                TabView {
                    StatusView().tabItem { Label("车况", systemImage: "car.fill") }
                    RemoteView().tabItem { Label("远控", systemImage: "key.fill") }
                    JourneyView().tabItem { Label("行程", systemImage: "point.topleft.down.to.point.bottomright.curvepath") }
                    FuelView().tabItem { Label("油耗", systemImage: "fuelpump.fill") }
                    ProfileView().tabItem { Label("我的", systemImage: "person.fill") }
                }
                // 底部浅色栏，选中落日橙
                .tint(Color.sunset)
                .toolbarBackground(Color.white.opacity(0.88), for: .tabBar)
                .toolbarBackground(.visible, for: .tabBar)
            } else {
                LoginView()
            }
        }
        // 深浅模式都保持轻盈浅色
        .preferredColorScheme(.light)
        .alert("提示", isPresented: Binding(get: { store.message != nil },
                                           set: { if !$0 { store.message = nil } })) {
            Button("好", role: .cancel) { store.message = nil }
        } message: { Text(store.message ?? "") }
    }
}

struct LoginView: View {
    @EnvironmentObject var store: VehicleStore
    @State private var phone = ""
    @State private var code = ""
    @State private var countdown = 0
    @State private var errorText: String?
    @State private var sending = false

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 22) {
                    // 顶部浅色车辆场景
                    ZStack {
                        SunsetScene()
                        CarSilhouette()
                            .frame(height: 104)
                            .padding(.horizontal, 44)
                            .padding(.bottom, 18)
                    }
                    .frame(height: 176)
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .stroke(Color.black.opacity(0.05), lineWidth: 0.7)
                    }
                    .shadow(color: Color(red: 0.35, green: 0.45, blue: 0.60).opacity(0.12),
                            radius: 16, x: 0, y: 8)

                    VStack(spacing: 6) {
                        Text("CarMate")
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.ink)
                        Text("手机号登录长城汽车账号")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    VStack(spacing: 12) {
                        field(icon: "iphone", hint: "手机号", text: $phone,
                              keyboard: .phonePad, content: .telephoneNumber)
                        HStack(spacing: 10) {
                            field(icon: "number", hint: "短信验证码", text: $code,
                                  keyboard: .numberPad, content: .oneTimeCode)
                            Button(countdown > 0 ? "\(countdown)s" : "获取验证码") {
                                Task { await sendCode() }
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.sunset)
                            .frame(width: 104, height: 52)
                            .background(Color.white.opacity(0.85),
                                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(Color.black.opacity(0.05), lineWidth: 0.7)
                            }
                            .disabled(countdown > 0 || sending || store.isBusy
                                      || phone.filter(\.isNumber).count != 11)
                            .opacity(countdown > 0 || sending || store.isBusy
                                     || phone.filter(\.isNumber).count != 11 ? 0.5 : 1)
                        }
                        if let errorText {
                            Text(errorText).font(.footnote).foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Button {
                            Task { await login() }
                        } label: {
                            Group {
                                if store.isBusy { ProgressView().tint(.white) }
                                else { Text("登录").font(.headline) }
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                            .background(
                                LinearGradient(colors: [Color.sunset,
                                                        Color(red: 0.98, green: 0.45, blue: 0.18)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .shadow(color: Color.sunset.opacity(0.35), radius: 12, x: 0, y: 6)
                        }
                        .buttonStyle(.plain)
                        .disabled(store.isBusy || code.isEmpty)
                        .opacity(store.isBusy || code.isEmpty ? 0.55 : 1)
                    }

                    Text("账号仅保存在本机 · 与官方 App 同时登录可能互相顶号")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 18)
            }
        }
        .task(id: countdown > 0) {
            while countdown > 0, !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if !Task.isCancelled, countdown > 0 { countdown -= 1 }
            }
        }
    }

    private func field(icon: String, hint: String, text: Binding<String>,
                       keyboard: UIKeyboardType,
                       content: UITextContentType) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(Color.sunset)
                .frame(width: 20)
            TextField(hint, text: text)
                .keyboardType(keyboard)
                .textContentType(content)
                .foregroundStyle(Color.ink)
        }
        .padding(.horizontal, 14)
        .frame(height: 52)
        .background(Color.white.opacity(0.88),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.black.opacity(0.05), lineWidth: 0.7)
        }
        .shadow(color: Color(red: 0.35, green: 0.45, blue: 0.60).opacity(0.07),
                radius: 8, x: 0, y: 3)
    }

    private func sendCode() async {
        sending = true
        defer { sending = false }
        errorText = nil
        do {
            try await store.requestSMSCode(phone: phone)
            countdown = 60
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func login() async {
        errorText = nil
        do {
            try await store.loginSMS(phone: phone, code: code)
        } catch {
            errorText = error.localizedDescription
        }
    }
}
