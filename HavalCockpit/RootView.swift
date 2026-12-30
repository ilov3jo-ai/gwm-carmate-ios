import SwiftUI

struct RootView: View {
    @EnvironmentObject var store: VehicleStore
    @State private var tab = 0

    var body: some View {
        Group {
            if store.isLoggedIn {
                TabView(selection: $tab) {
                    HomeView()
                        .tabItem { Label("主页", systemImage: "house.fill") }
                        .tag(0)
                    ControlView()
                        .tabItem { Label("控车", systemImage: "slider.horizontal.3") }
                        .tag(1)
                    VehicleStatusView()
                        .tabItem { Label("车况", systemImage: "car.fill") }
                        .tag(2)
                    LocationView()
                        .tabItem { Label("位置", systemImage: "mappin.and.ellipse") }
                        .tag(3)
                    ProfileView()
                        .tabItem { Label("我的", systemImage: "person.fill") }
                        .tag(4)
                }
                .tint(Color.sunset)
                .toolbarBackground(Color.tabBarBG, for: .tabBar)
                .toolbarBackground(.visible, for: .tabBar)
            } else {
                LoginView()
            }
        }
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
                    GlassCard {
                        CarHeroView()
                            .frame(height: 130)
                            .frame(maxWidth: .infinity)
                    }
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
                            .frame(width: 104, height: ButtonSize.field)
                            .background(Color.surface,
                                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(Color.hairline, lineWidth: 0.7)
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
                            .frame(height: ButtonSize.primary)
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
                    Text("包内不带车辆信息，登录后拉取 · 账号仅保存在本机 · 与官方 App 同时登录可能互相顶号")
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
                .font(.system(size: 24 * IconSpec.ratio + 4, weight: .semibold))
                .foregroundStyle(Color.sunset)
                .frame(width: 24, height: 24, alignment: .center)
            TextField(hint, text: text)
                .keyboardType(keyboard)
                .textContentType(content)
                .foregroundStyle(Color.ink)
        }
        .padding(.horizontal, 14)
        .frame(height: ButtonSize.field)
        .background(Color.surface,
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.hairline, lineWidth: 0.7)
        }
        .shadow(color: Color.cardShadow, radius: 8, x: 0, y: 3)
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
