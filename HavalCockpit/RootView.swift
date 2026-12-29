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
        ScrollView {
            VStack(spacing: 20) {
                PageHeader(eyebrow: "HAVAL · 第三代", title: "GWM CarMate",
                           subtitle: "手机号短信登录长城汽车账号，同步你的车辆数据")
                GlassCard {
                    VStack(spacing: 14) {
                        TextField("手机号", text: $phone)
                            .keyboardType(.phonePad)
                            .textContentType(.telephoneNumber)
                            .textFieldStyle(.roundedBorder)
                        HStack(spacing: 10) {
                            TextField("短信验证码", text: $code)
                                .keyboardType(.numberPad)
                                .textContentType(.oneTimeCode)
                                .textFieldStyle(.roundedBorder)
                            Button(countdown > 0 ? "\(countdown)s" : "获取验证码") {
                                Task { await sendCode() }
                            }
                            .buttonStyle(.bordered)
                            .disabled(countdown > 0 || sending || store.isBusy || phone.filter(\.isNumber).count != 11)
                        }
                        if let errorText {
                            Text(errorText).font(.footnote).foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Button {
                            Task { await login() }
                        } label: {
                            if store.isBusy { ProgressView() } else { Text("登录") }
                        }
                        .buttonStyle(.borderedProminent)
                        .frame(maxWidth: .infinity)
                        .disabled(store.isBusy || code.isEmpty)
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("数据保存在本机 Keychain · 包内不带车辆信息，登录后才拉取你的车辆数据。")
                    Text("提醒：同一账号在官方 App 与本 App 同时登录会互相顶号，建议注册小号专用（小号需先在官方 App 登录一次并能看到车辆）。")
                }
                .font(.footnote).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(20)
        }
        .task(id: countdown > 0) {
            while countdown > 0, !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if !Task.isCancelled, countdown > 0 { countdown -= 1 }
            }
        }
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
