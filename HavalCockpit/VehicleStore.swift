import Foundation
import Security

/// 登录会话存 Keychain（token 不落 UserDefaults 明文）。
enum KeychainStore {
    private static let service = "com.fu.havalcockpit.session"
    private static let lock = NSLock()
    static func save(_ data: Data) {
        lock.lock(); defer { lock.unlock() }
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: "gwm"]
        let attrs: [String: Any] = [kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        if SecItemUpdate(query as CFDictionary, attrs as CFDictionary) == errSecItemNotFound {
            var add = query
            for (k, v) in attrs { add[k] = v }
            if SecItemAdd(add as CFDictionary, nil) == errSecDuplicateItem {
                _ = SecItemUpdate(query as CFDictionary, attrs as CFDictionary)
            }
        }
    }
    static func load() -> Data? {
        lock.lock(); defer { lock.unlock() }
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: "gwm",
                                    kSecReturnData as String: true,
                                    kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess else { return nil }
        return out as? Data
    }
    static func clear() {
        lock.lock(); defer { lock.unlock() }
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: "gwm"]
        SecItemDelete(query as CFDictionary)
    }
}

@MainActor final class VehicleStore: ObservableObject {
    @Published var isLoggedIn = false
    @Published var status = VehicleStatus()
    @Published var vehicles: [GWMVehicle] = []
    @Published var selectedVin: String?
    @Published var phoneMasked = ""
    @Published var isBusy = false
    @Published var message: String?
    @Published var trips: [Trip] = []
    @Published var fuels: [FuelRecord] = []

    private let client: GWMClient

    init() {
        var restored = GWMSession()
        if let data = KeychainStore.load(),
           let decoded = try? JSONDecoder().decode(GWMSession.self, from: data) {
            restored = decoded
        }
        client = GWMClient(session: restored)
        client.onSessionChanged = { [weak self] session in
            if let data = try? JSONEncoder().encode(session) { KeychainStore.save(data) }
            DispatchQueue.main.async { self?.syncFromSession(session) }
        }
        syncFromSession(restored)
        if isLoggedIn { Task { await refresh() } }
    }

    private func syncFromSession(_ s: GWMSession) {
        isLoggedIn = s.loggedIn
        vehicles = s.vehicles
        selectedVin = s.selectedVin
        phoneMasked = Self.maskPhone(s.phone)
        if let v = s.vehicles.first(where: { $0.vin == s.selectedVin }) {
            status.modelName = v.displayName
            status.vinMasked = Self.maskVin(v.vin)
        } else {
            status.vinMasked = ""
        }
    }

    var currentVehicle: GWMVehicle? { vehicles.first(where: { $0.vin == selectedVin }) }

    func selectVehicle(_ vin: String) {
        guard !isBusy else { message = "操作进行中，请稍候再切换车辆"; return }
        status = VehicleStatus()
        selectedVin = vin
        client.setSelectedVin(vin)
        Task { await refresh() }
    }

    // MARK: 短信登录

    func requestSMSCode(phone: String) async throws {
        let p = phone.filter(\.isNumber)
        guard p.count == 11 else { throw GWMError.auth("请输入 11 位手机号") }
        guard !isBusy else { throw GWMError.auth("操作进行中，请稍候") }
        isBusy = true
        defer { isBusy = false }
        try await client.requestSMSCode(phone: p)
    }

    func loginSMS(phone: String, code: String) async throws {
        let p = phone.filter(\.isNumber)
        guard p.count == 11 else { throw GWMError.auth("请输入 11 位手机号") }
        guard !isBusy else { throw GWMError.auth("操作进行中，请稍候") }
        isBusy = true
        defer { isBusy = false }
        let vehicles = try await client.loginSMS(phone: p, code: code)
        syncFromSession(client.session)
        guard !vehicles.isEmpty else {
            throw GWMError.schema("账号下没有车辆：请先在官方 App 登录并绑定车辆，再回来登录")
        }
        await refreshInternal()
    }

    func logout() {
        guard !isBusy else { message = "操作进行中，请稍候再退出登录"; return }
        client.reset(phone: "")
        KeychainStore.clear()
        status = VehicleStatus()
        trips = []; fuels = []
        vehicles = []; selectedVin = nil; phoneMasked = ""
        isLoggedIn = false
    }

    // MARK: 车况

    func refresh() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        await refreshInternal()
    }

    private func refreshInternal() async {
        guard isLoggedIn, let vin = selectedVin else { return }
        do {
            let data = try await client.getStatus(vin: vin)
            var next = status
            VehicleStatusParser.parse(data, into: &next)
            status = next
        } catch {
            // 会话过期尝试恢复一次
            do {
                try await client.recoverSession()
                let data = try await client.getStatus(vin: vin)
                var next = status
                VehicleStatusParser.parse(data, into: &next)
                status = next
            } catch {
                message = error.localizedDescription
            }
        }
    }

    // MARK: 远控

    /// 界面动作名 → controlType + cmdBody
    static func command(for action: String) -> (String, [(String, JVal)]?)? {
        switch action {
        case "闭锁": return ("VEHICLE_LOCK", nil)
        case "解锁": return ("VEHICLE_UNLOCK", nil)
        case "空调": return ("AIR_CONDITIONER_START",
                             [("allowStartEng", .int(1)), ("operationTime", .int(15 * 60)),
                              ("temperature", .int(24))])
        case "关空调": return ("AIR_CONDITIONER_STOP", nil)
        case "关窗": return ("WINDOW_CLOSE",
                             [("leftFront", .int(0)), ("leftBack", .int(0)),
                              ("rightFront", .int(0)), ("rightBack", .int(0))])
        case "关天窗", "天窗": return ("SKYLIGNT_CLOSE", [("skyLight", .int(0))])
        case "寻车": return ("WHISTLE_FLASH", nil)
        case "启动": return ("ENGINE_START", [("operationTime", .int(15 * 60))])
        case "熄火": return ("ENGINE_STOP", nil)
        case "鸣笛": return ("WHISTLE", nil)
        case "闪灯": return ("FLASH", nil)
        default: return nil
        }
    }

    func remote(_ action: String) async {
        guard let vin = selectedVin, let (type, body) = Self.command(for: action) else {
            message = "未选择车辆或不支持的指令"
            return
        }
        guard !isBusy else { message = "操作进行中，请稍候"; return }
        isBusy = true
        defer { isBusy = false }
        do {
            _ = try await client.sendCommand(vin: vin, controlType: type, cmdBody: body)
            message = "\(action)指令已下发，车辆执行通常需 5–15 秒"
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            await refreshInternal()
        } catch {
            message = error.localizedDescription
        }
    }

    static func maskPhone(_ p: String) -> String {
        guard p.count == 11 else { return p }
        return "\(p.prefix(3))****\(p.suffix(4))"
    }
    static func maskVin(_ vin: String) -> String {
        guard vin.count > 8 else { return vin }
        return "\(vin.prefix(4))••••••\(vin.suffix(4))"
    }
}
