import Foundation
import CryptoKit
import CommonCrypto
import Security

// 长城中国区云接口客户端。
// 协议思路移植自开源项目 chaosl1996/gwm_cn_ha（其协议源自 ha-gwm-ev 对官方 App 的逆向）：
//   1. G-App    gapp-api.gwmapp-h.com        手机号+短信验证码 → gToken/ssoToken/beanId
//   2. BeanTech gw-app-gateway.gwmapp-h.com  SSO 登录 → accessToken（车况+车控）
//   3. AutoAI   gapp-api 代理 / ti.gwm.com.cn 登录 → tokenId（车况头 + gtsp/navinfo 远控）
// 包内不带任何车辆信息；用户在自己手机上登录自己账号后才拉取数据。
// 注意：同一账号在官方 App 与本 App 同时登录会互相顶号，建议用小号（需先在官方 App 登录并绑定车辆）。

enum GWMError: LocalizedError {
    case auth(String), connection(String), riskControl, schema(String)
    var errorDescription: String? {
        switch self {
        case .auth(let m), .connection(let m), .schema(let m): return m
        case .riskControl: return "触发风控（1013），请先在官方 App 完成验证后再试"
        }
    }
}

struct GWMVehicle: Codable, Identifiable, Equatable {
    var vin: String
    var modelName: String?
    var seriesName: String?
    var nickname: String?
    var brandName: String?
    var platform: String
    var id: String { vin }
    var displayName: String { nickname ?? seriesName ?? modelName ?? "我的车辆" }
    enum CodingKeys: String, CodingKey { case vin, modelName, seriesName, nickname, brandName, platform }
    init(vin: String, modelName: String?, seriesName: String?, nickname: String?,
         brandName: String?, platform: String) {
        self.vin = vin; self.modelName = modelName; self.seriesName = seriesName
        self.nickname = nickname; self.brandName = brandName; self.platform = platform
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        vin = try c.decodeIfPresent(String.self, forKey: .vin) ?? ""
        modelName = try c.decodeIfPresent(String.self, forKey: .modelName)
        seriesName = try c.decodeIfPresent(String.self, forKey: .seriesName)
        nickname = try c.decodeIfPresent(String.self, forKey: .nickname)
        brandName = try c.decodeIfPresent(String.self, forKey: .brandName)
        platform = try c.decodeIfPresent(String.self, forKey: .platform) ?? ""
    }
}

struct GWMSession: Codable {
    var phone: String = ""
    var deviceId: String = GWMClient.randomHex(16).uppercased()
    var gToken: String?, gRefreshToken: String?, ssoToken: String?, ptToken: String?
    var userId: String?, beanId: String?
    var btAccessToken: String?, btRefreshToken: String?, btBeanId: String?
    var autoTokenId: String?, autoUserId: String?
    var vehicles: [GWMVehicle] = []
    var selectedVin: String?
    enum CodingKeys: String, CodingKey {
        case phone, deviceId, gToken, gRefreshToken, ssoToken, ptToken, userId, beanId
        case btAccessToken, btRefreshToken, btBeanId, autoTokenId, autoUserId, vehicles, selectedVin
    }
    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        phone = try c.decodeIfPresent(String.self, forKey: .phone) ?? ""
        deviceId = try c.decodeIfPresent(String.self, forKey: .deviceId) ?? GWMClient.randomHex(16).uppercased()
        gToken = try c.decodeIfPresent(String.self, forKey: .gToken)
        gRefreshToken = try c.decodeIfPresent(String.self, forKey: .gRefreshToken)
        ssoToken = try c.decodeIfPresent(String.self, forKey: .ssoToken)
        ptToken = try c.decodeIfPresent(String.self, forKey: .ptToken)
        userId = try c.decodeIfPresent(String.self, forKey: .userId)
        beanId = try c.decodeIfPresent(String.self, forKey: .beanId)
        btAccessToken = try c.decodeIfPresent(String.self, forKey: .btAccessToken)
        btRefreshToken = try c.decodeIfPresent(String.self, forKey: .btRefreshToken)
        btBeanId = try c.decodeIfPresent(String.self, forKey: .btBeanId)
        autoTokenId = try c.decodeIfPresent(String.self, forKey: .autoTokenId)
        autoUserId = try c.decodeIfPresent(String.self, forKey: .autoUserId)
        vehicles = (try c.decodeIfPresent([GWMVehicle].self, forKey: .vehicles) ?? [])
            .filter { !$0.vin.isEmpty }
        selectedVin = try c.decodeIfPresent(String.self, forKey: .selectedVin)
    }
    var hasGApp: Bool { gToken != nil && gRefreshToken != nil && userId != nil }
    var loggedIn: Bool { hasGApp && beanId != nil && btAccessToken != nil && autoTokenId != nil && autoUserId != nil }
}

// MARK: - 有序 JSON（.NET 风格紧凑序列化，服务端对格式敏感）

enum JVal {
    case str(String), int(Int), bool(Bool), null
    case obj([(String, JVal)]), arr([JVal])
    var encoded: String {
        switch self {
        case .str(let s): return JVal.encodeString(s)
        case .int(let i): return String(i)
        case .bool(let b): return b ? "true" : "false"
        case .null: return "null"
        case .obj(let pairs):
            return "{" + pairs.map { JVal.encodeString($0.0) + ":" + $0.1.encoded }.joined(separator: ",") + "}"
        case .arr(let items):
            return "[" + items.map(\.encoded).joined(separator: ",") + "]"
        }
    }
    static func encodeString(_ s: String) -> String {
        var out = "\""
        for scalar in s.unicodeScalars {
            switch scalar {
            case "\"": out += "\\u0022"
            case "\\": out += "\\\\"
            case "\u{08}": out += "\\b"
            case "\t": out += "\\t"
            case "\n": out += "\\n"
            case "\u{0C}": out += "\\f"
            case "\r": out += "\\r"
            default:
                let v = scalar.value
                if v >= 0x20 && v <= 0x7E && !"&'+<>`".unicodeScalars.contains(scalar) {
                    out.unicodeScalars.append(scalar)
                } else if v <= 0xFFFF {
                    out += String(format: "\\u%04X", v)
                } else {
                    let c = v - 0x10000
                    out += String(format: "\\u%04X\\u%04X", 0xD800 + (c >> 10), 0xDC00 + (c & 0x3FF))
                }
            }
        }
        return out + "\""
    }
}

// MARK: - 客户端

final class GWMClient {
    private(set) var session: GWMSession
    private let http: URLSession
    var onSessionChanged: ((GWMSession) -> Void)?

    init(session: GWMSession = GWMSession()) {
        self.session = session
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 20
        cfg.httpAdditionalHeaders = ["User-Agent": "okhttp/4.2.2", "Accept-Encoding": "gzip"]
        http = URLSession(configuration: cfg)
    }

    func setSelectedVin(_ vin: String) {
        session.selectedVin = vin
        onSessionChanged?(session)
    }

    func reset(phone: String) {
        var s = GWMSession()
        s.phone = phone
        s.deviceId = session.deviceId
        session = s
        onSessionChanged?(session)
    }

    // 常量（逆向自官方 App，经开源项目验证）
    private enum C {
        static let noteId = "145765423214576567716671"
        static let beanTechAppKey = "7863128529"
        static let autoAICKey = "ea49a50f914b8d38af1c84809d302683"
        static let appVersion = "2.1.5", appCode = "2150"
        static let gAppId = "GWM-APP-ANDROID-1100018"
        static let gAppBase = "https://gapp-api.gwmapp-h.com/"
        static let beanBase = "https://gw-app-gateway.gwmapp-h.com"
        static let smsSend = gAppBase + "api-guser/v5/user/login-sms/send"
        static let smsLogin = gAppBase + "api-guser/v5/user/sms-login"
        static let refresh = gAppBase + "api-guser/v5/token/refresh"
        static let discovery = gAppBase + "gcar/v1/app/android/vehicle/query-vehicle-list"
        static let autoAILogin = gAppBase + "tsp/v1/proxy/navinfo/GW.M.APP_LOGIN"
        static let autoAIDirect = "https://ti.gwm.com.cn:8443/tsp/ead"
        static let btLoginPath = "/app-api/api/v1.0/userAuth/loginSSOAccount"
        static let btStatusPath = "/app-api/api/v3.0/vehicle/getLastStatus"
        static let btSendPath = "/app-api/api/v1.0/vehicle/T5/sendCmd"
        static let btTimelyPath = "/app-api/api/v3.0/vehicle/remote-ctrl/timely"
        static let secret32 = "E3*138%pb=GcflmhmsaA4WU^J-f&0Ofe"
        static let secret36 = "t8X_MybKFjp-Kg^mt99ALe-ArGzJE5mpCOra"
        static let beanSecret = "21382b32fea1d5fa03813d806d2dd64f"
        static let autoAIPrivateKey = "dad377585f566b548c961a418dcec41a"
        static let gAppPasswords = [
            1: "Qin.1^0123456789abcdef0123456789abcdef0123456789abcdef012345cdef",
            2: "Gwn*9$0123456789abcdef0123456789abcdef0189abcdef0123456789abcdef",
        ]
    }

    private static let timelyCommands: Set<String> = ["WHISTLE", "FLASH", "WHISTLE_FLASH"]
    private static let autoAICmdCodes: [String: Int] = [
        "VEHICLE_UNLOCK": 1, "VEHICLE_LOCK": 2, "WINDOW_CLOSE": 3,
        "WHISTLE_FLASH": 5, "ENGINE_START": 15, "ENGINE_STOP": 16,
        "WHISTLE": 19, "FLASH": 20, "SKYLIGNT_CLOSE": 28, // 官方拼写即如此
    ]

    // MARK: 登录链路

    func requestSMSCode(phone: String) async throws {
        session.phone = phone
        _ = try await gAppPost(op: "request_verification", url: C.smsSend,
                               body: .obj([("phone", .str(phone)), ("flag", .str("LOGIN"))]),
                               encrypt: true)
        onSessionChanged?(session)
    }

    @discardableResult
    func loginSMS(phone: String, code: String) async throws -> [GWMVehicle] {
        let trimmed = code.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { throw GWMError.auth("验证码不能为空") }
        session.phone = phone
        let data = try await gAppPost(op: "login", url: C.smsLogin,
                                      body: .obj([("code", .str(trimmed)), ("phone", .str(phone)),
                                                  ("deviceToken", .str(""))]),
                                      encrypt: true)
        try applyGAppData(data)
        try await initializeServices()
        let vehicles = try await getVehicles()
        session.vehicles = vehicles
        if session.selectedVin == nil || !vehicles.contains(where: { $0.vin == session.selectedVin }) {
            session.selectedVin = vehicles.first?.vin
        }
        onSessionChanged?(session)
        return vehicles
    }

    func refreshSession() async throws {
        guard session.hasGApp, let g = session.gToken, let r = session.gRefreshToken else {
            throw GWMError.auth("没有可刷新的登录状态，请重新短信登录")
        }
        let data = try await gAppPost(op: "refresh_token", url: C.refresh,
                                      body: .obj([("token", .str(g)), ("refreshToken", .str(r))]),
                                      encrypt: true)
        try applyGAppData(data)
        try await initializeServices()
        onSessionChanged?(session)
    }

    /// 会话失效恢复：先重初始化短命会话，失败再 refreshToken。
    func recoverSession() async throws {
        do { try await initializeServices(); onSessionChanged?(session); return }
        catch { try await refreshSession() }
    }

    @discardableResult
    func getVehicles() async throws -> [GWMVehicle] {
        let data = try await gAppPost(op: "acquire_vehicles", url: C.discovery,
                                      body: .obj([("vehicleVersion", .int(13))]), encrypt: false)
        let list: [Any]
        if let dict = data as? [String: Any], let v = Self.ci(dict, "acquireVehiclesList") as? [Any] {
            list = v
        } else if let v = data as? [Any] { list = v }
        else { throw GWMError.schema("车辆列表格式异常") }
        var vehicles: [GWMVehicle] = []
        var seenVins = Set<String>()
        for item in list.prefix(50) {
            guard let dict = item as? [String: Any],
                  let vin = Self.ci(dict, "vin") as? String, !vin.isEmpty,
                  seenVins.insert(vin.uppercased()).inserted else { continue }
            vehicles.append(GWMVehicle(
                vin: vin.uppercased(),
                modelName: Self.ci(dict, "modelName") as? String,
                seriesName: Self.ci(dict, "appShowSeriesName") as? String,
                nickname: Self.ci(dict, "vehicleNick") as? String,
                brandName: Self.ci(dict, "brandName") as? String,
                platform: (Self.ci(dict, "belongPlatform") as? String ?? "").lowercased()))
        }
        return vehicles
    }

    private func applyGAppData(_ data: Any) throws {
        guard let dict = data as? [String: Any] else { throw GWMError.schema("G-App 响应格式异常") }
        func s(_ k: String) -> String? {
            if let v = Self.ci(dict, k) as? String, !v.isEmpty { return v }
            if let v = Self.ci(dict, k) as? NSNumber { return v.stringValue }
            return nil
        }
        if let g = s("gToken") ?? s("token"), let r = s("gRefreshToken") ?? s("refreshToken"),
           let u = s("userId") {
            session.gToken = g; session.gRefreshToken = r; session.userId = u
        }
        if let v = s("ssoToken") { session.ssoToken = v }
        if let v = s("ptToken") { session.ptToken = v }
        if let v = s("beanId") { session.beanId = v }
        guard session.hasGApp else {
            throw GWMError.schema("G-App 登录响应缺少必需字段（gToken/gRefreshToken/userId）")
        }
    }

    private func initializeServices() async throws {
        // BeanTech SSO
        guard let sso = session.ssoToken ?? session.ptToken, let userId = session.userId else {
            throw GWMError.schema("缺少 ssoToken，无法登录 BeanTech")
        }
        let body = JVal.obj([("appType", .int(0)), ("deviceId", .str(session.deviceId)),
                             ("phone", .str(session.phone)), ("ssoId", .str(userId)),
                             ("ssoToken", .str(sso))]).encoded
        let ts = Self.nowMs(), nonce = Self.randomNonce()
        var headers = beanBaseHeaders(nonce: nonce, timestamp: ts)
        headers["bt-auth-sign"] = Self.beanTechSign(method: "POST", path: C.btLoginPath,
                                                    nonce: nonce, timestamp: ts, parameter: "json=" + body)
        if let beanId = session.beanId { headers["beanId"] = beanId }
        headers["Content-Type"] = "application/json; charset=UTF-8"
        let btData = try await send(op: "initialize_bean_tech", method: "POST",
                                    url: C.beanBase + C.btLoginPath, headers: headers,
                                    body: Data(body.utf8), decode: .gApp)
        guard let bt = btData as? [String: Any],
              let access = Self.ci(bt, "accessToken") as? String else {
            throw GWMError.schema("BeanTech 登录响应缺少 accessToken")
        }
        session.btAccessToken = access
        if let r = Self.ci(bt, "refreshToken") as? String { session.btRefreshToken = r }
        session.btBeanId = (Self.ci(bt, "beanId") as? String) ?? session.beanId

        // AutoAI
        guard let ssoToken = session.ssoToken else {
            throw GWMError.schema("缺少 ssoToken，无法登录 AutoAI")
        }
        let wrapper = JVal.obj([
            ("body", .obj([("appType", .int(0)), ("phone", .str(session.phone)),
                           ("pushId", .str("0")), ("pushKey", .str("0")),
                           ("ssoid", .str(userId)), ("ssoTk", .str(ssoToken))])),
            ("header", autoAIHeader(fn: "GW.M.APP_LOGIN", token: "")),
        ]).encoded
        let tsMs = Self.nowMs()
        let url = C.autoAILogin + "?p=" + Self.quoteAll(wrapper)
        let autoData = try await send(op: "initialize_auto_ai", method: "GET", url: url,
                                      headers: autoAIHeaders(timestamp: tsMs, token: nil),
                                      body: nil, decode: .autoAI)
        guard let auto = autoData as? [String: Any],
              let tokenId = Self.ci(auto, "tokenId") as? String,
              let autoUser = Self.ci(auto, "userId") else {
            throw GWMError.schema("AutoAI 登录响应缺少 tokenId/userId")
        }
        session.autoTokenId = tokenId
        session.autoUserId = (autoUser as? String) ?? (autoUser as? NSNumber)?.stringValue
    }

    // MARK: 车况

    /// 返回 key 全小写归一后的 data 对象（v2/v3 网关大小写不一致）。
    func getStatus(vin: String) async throws -> [String: Any] {
        let vin = vin.uppercased()
        guard session.loggedIn else { throw GWMError.auth("未完成登录") }
        let ts = Self.nowMs(), nonce = Self.randomNonce()
        let headers = try beanHeaders(method: "GET", path: C.btStatusPath, nonce: nonce,
                                      timestamp: ts, parameter: "vin=" + vin, vin: vin)
        let data = try await send(op: "get_last_status", method: "GET",
                                  url: C.beanBase + C.btStatusPath + "?vin=" + vin,
                                  headers: headers, body: nil, decode: .gApp)
        guard let dict = data as? [String: Any], !dict.isEmpty else {
            throw GWMError.schema("车况数据为空，请稍后下拉刷新")
        }
        return Self.normKeys(dict) as? [String: Any] ?? [:]
    }

    // MARK: 远控

    /// 发送远控命令，返回命令标识。会话过期自动恢复后重试一次。
    @discardableResult
    func sendCommand(vin: String, controlType: String, cmdBody: [(String, JVal)]? = nil) async throws -> String {
        do {
            return try await sendCommandInner(vin: vin, controlType: controlType, cmdBody: cmdBody)
        } catch let e as GWMError {
            let msg = e.errorDescription ?? ""
            guard msg.contains("会话") || msg.contains("-101") || msg.contains("认证失败") else { throw e }
            try await recoverSession()
            return try await sendCommandInner(vin: vin, controlType: controlType, cmdBody: cmdBody)
        }
    }

    private func sendCommandInner(vin: String, controlType: String,
                                  cmdBody: [(String, JVal)]?) async throws -> String {
        let vin = vin.uppercased()
        guard session.loggedIn else { throw GWMError.auth("未完成登录") }
        var platform = session.vehicles.first(where: { $0.vin == vin })?.platform ?? ""
        if platform.isEmpty, let vehicles = try? await getVehicles() {
            session.vehicles = vehicles
            platform = vehicles.first(where: { $0.vin == vin })?.platform ?? ""
            onSessionChanged?(session)
        }
        if platform == "beantech" {
            return try await sendBeanTechCommand(vin: vin, controlType: controlType, cmdBody: cmdBody)
        }
        // 空调在 gtsp/navinfo 无专用指令：开=远程启动，关=远程熄火（车辆按上次设定出风）
        var type = controlType
        var body = cmdBody
        if type == "AIR_CONDITIONER_START" {
            type = "ENGINE_START"; body = [("operationTime", .int(15 * 60))]
        } else if type == "AIR_CONDITIONER_STOP" {
            type = "ENGINE_STOP"; body = nil
        }
        guard let cmdCode = Self.autoAICmdCodes[type] else {
            throw GWMError.auth("平台 \(platform.isEmpty ? "未知" : platform) 暂不支持 \(controlType)：仅支持锁车/解锁/关全车窗/鸣笛/闪灯/远程启动/熄火/关天窗/空调（映射启动）")
        }
        let function = type == "ENGINE_START" ? "GW.M.SET_AND_OPEN_COMMAND" : "GW.M.SEND_COMMON_COMMAND"
        var extra: [(String, JVal)] = []
        if type == "ENGINE_START" {
            var minutes = 15
            if let pairs = body, let v = pairs.first(where: { $0.0 == "operationTime" })?.1,
               case .int(let sec) = v { minutes = max(1, sec / 60) }
            extra = [("engineParams", .obj([("runTime", .int(minutes))]))]
        }
        return try await sendAutoAICommand(vin: vin, cmdCode: cmdCode, function: function, extra: extra)
    }

    private func sendBeanTechCommand(vin: String, controlType: String,
                                     cmdBody: [(String, JVal)]?) async throws -> String {
        let seqNo = Self.randomSequence()
        let timely = Self.timelyCommands.contains(controlType)
        var entry: [(String, JVal)] = [("controlType", .str(controlType))]
        if !timely { entry.append(("cmdBody", cmdBody.map { JVal.obj($0) } ?? .null)) }
        var payload: [(String, JVal)] = [("vin", .str(vin)), ("seqNo", .str(seqNo)),
                                         ("sendType", .int(0)), ("commands", .arr([.obj(entry)]))]
        if !timely { payload.append(("isSaveConfig", .null)) }
        let body = JVal.obj(payload).encoded
        let path = timely ? C.btTimelyPath : C.btSendPath
        var headers = try beanHeaders(method: "POST", path: path, nonce: Self.randomNonce(),
                                      timestamp: Self.nowMs(), parameter: "json=" + body, vin: vin)
        headers["Content-Type"] = "application/json; charset=UTF-8"
        _ = try await send(op: "send_cmd", method: "POST", url: C.beanBase + path,
                           headers: headers, body: Data(body.utf8), decode: .gApp)
        return seqNo
    }

    private func sendAutoAICommand(vin: String, cmdCode: Int, function: String,
                                   extra: [(String, JVal)]) async throws -> String {
        guard let token = session.autoTokenId, let userId = session.autoUserId else {
            throw GWMError.auth("AutoAI 会话不完整，请重新登录")
        }
        var bodyPairs: [(String, JVal)] = [
            ("flag", .int(1)),
            ("signStr", .str(Self.md5Hex(vin + token))),
            ("userId", .str(userId)), ("userType", .str("0")),
            ("vin", .str(vin)), ("cmdCode", .int(cmdCode)),
        ]
        bodyPairs.append(contentsOf: extra)
        let wrapper = JVal.obj([("body", .obj(bodyPairs)),
                                ("header", autoAIHeader(fn: function, token: token))]).encoded
        let tsMs = Self.nowMs()
        let url = C.autoAIDirect + "?p=" + Self.quoteAll(wrapper)
        let result = try await send(op: "send_cmd", method: "GET", url: url,
                                    headers: autoAIHeaders(timestamp: tsMs, token: token),
                                    body: nil, decode: .autoAI)
        guard let dict = result as? [String: Any],
              let tid = Self.ci(dict, "transactionId") else {
            throw GWMError.schema("AutoAI 远控响应缺少 transactionId")
        }
        return (tid as? String) ?? (tid as? NSNumber)?.stringValue ?? "\(tid)"
    }

    // MARK: 请求构造

    private enum DecodeKind { case gApp, autoAI }

    private func gAppPost(op: String, url: String, body: JVal, encrypt: Bool) async throws -> Any {
        let logical = body.encoded
        let raw = encrypt ? try Self.encryptGApp(logical) : logical
        let timestamp = String(Int64(Date().timeIntervalSince1970) * 1000)
        let signing: [String: String] = [
            "Authorization": session.btAccessToken ?? "", "SourceApp": "GWM",
            "SourceType": "ANDROID", "SourceAppVer": C.appVersion, "Timestamp": timestamp,
            "DeviceId": session.deviceId, "AppId": C.gAppId, "NoteId": C.noteId,
        ]
        var headers: [String: String] = [
            "Authorization": session.btAccessToken ?? "", "SourceApp": "GWM",
            "SourceType": "ANDROID", "SourceAppVer": C.appVersion,
            "SourceAppCode": C.appCode, "Timestamp": timestamp,
            "DeviceId": session.deviceId, "AppId": C.gAppId, "NoteId": C.noteId,
            "Sign": Self.defaultSign(method: "POST", url: url, rawBody: raw, headers: signing),
            "Content-Type": "application/json; charset=UTF-8",
        ]
        if let g = session.gToken { headers["G-TOKEN"] = g }
        if let u = session.userId { headers["ssoId"] = u }
        if let b = session.beanId { headers["beanId"] = b }
        return try await send(op: op, method: "POST", url: url, headers: headers,
                              body: Data(raw.utf8), decode: .gApp)
    }

    private func beanBaseHeaders(nonce: String, timestamp: String) -> [String: String] {
        ["bt-auth-appkey": C.beanTechAppKey, "bt-auth-nonce": nonce,
         "bt-auth-timestamp": timestamp, "rs": "2", "appId": "097a7099af30d960",
         "brand": "10", "terminal": "GW_APP_GWM", "enterPriseId": "CC01",
         "cVer": C.appVersion, "tenantId": "1", "operatorRole": "0"]
    }

    private func beanHeaders(method: String, path: String, nonce: String, timestamp: String,
                             parameter: String, vin: String) throws -> [String: String] {
        guard let access = session.btAccessToken,
              let beanId = session.btBeanId ?? session.beanId,
              let tokenId = session.autoTokenId else {
            throw GWMError.auth("BeanTech 会话不完整，请重新登录")
        }
        var headers = beanBaseHeaders(nonce: nonce, timestamp: timestamp)
        headers["bt-auth-sign"] = Self.beanTechSign(method: method, path: path, nonce: nonce,
                                                    timestamp: timestamp, parameter: parameter)
        headers["accessToken"] = access
        headers["beanId"] = beanId
        headers["vin"] = vin
        headers["tokenId"] = tokenId
        return headers
    }

    private func autoAIHeader(fn: String, token: String) -> JVal {
        .obj([("brandType", .str("gwm")), ("cVer", .str(C.appVersion)), ("fn", .str(fn)),
              ("fv", .str("0202")), ("mobileId", .str(session.deviceId)),
              ("osType", .str("Android")), ("osVer", .str("")), ("rs", .str("2")),
              ("ts", .str(Self.chinaTimestamp())), ("tk", .str(token)), ("v", .str("1.0"))])
    }

    private func autoAIHeaders(timestamp: String, token: String?) -> [String: String] {
        var h = ["v": "1.0", "cid": session.deviceId, "client": "phone",
                 "sign": Self.autoAISign(timestamp: timestamp), "time": timestamp,
                 "ckey": C.autoAICKey, "protocolVer": "2.1.2", "brandType": "GWM"]
        if let token { h["token"] = token }
        return h
    }

    private func send(op: String, method: String, url: String, headers: [String: String],
                      body: Data?, decode: DecodeKind) async throws -> Any {
        guard let u = URL(string: url) else { throw GWMError.connection("\(op): URL 无效") }
        var req = URLRequest(url: u)
        req.httpMethod = method
        req.httpBody = body
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        let data: Data, resp: URLResponse
        do { (data, resp) = try await http.data(for: req) }
        catch { throw GWMError.connection("\(op): 网络失败 \(error.localizedDescription)") }
        if let httpResp = resp as? HTTPURLResponse {
            if httpResp.statusCode == 401 || httpResp.statusCode == 403 {
                throw GWMError.auth("\(op): 认证失败（HTTP \(httpResp.statusCode)）")
            }
            guard (200...299).contains(httpResp.statusCode) else {
                throw GWMError.connection("\(op): HTTP \(httpResp.statusCode)")
            }
        }
        guard data.count <= 4_000_000 else { throw GWMError.schema("\(op): 响应过大") }
        guard let root = try? JSONSerialization.jsonObject(with: data) else {
            throw GWMError.schema("\(op): 响应不是 JSON")
        }
        switch decode {
        case .gApp: return try Self.decodeGApp(root, op: op)
        case .autoAI: return try Self.decodeAutoAI(root, op: op)
        }
    }

    private static func decodeGApp(_ root: Any, op: String) throws -> Any {
        guard let dict = root as? [String: Any] else { return root }
        let code = codeString(ci(dict, "code"))
        if !code.isEmpty && !["0", "000000", "200"].contains(code) {
            if code == "1013" { throw GWMError.riskControl }
            let desc = (ci(dict, "description") as? String) ?? (ci(dict, "msg") as? String) ?? ""
            throw GWMError.auth("\(op): API 返回错误码 \(code) \(desc)".trimmingCharacters(in: .whitespaces))
        }
        var data = ci(dict, "data") ?? root
        if let s = data as? String, s.hasPrefix("G_A(") {
            let plain = try decryptGApp(s)
            guard let parsed = try? JSONSerialization.jsonObject(with: Data(plain.utf8)) else {
                throw GWMError.schema("\(op): G_A 信封解密后不是 JSON")
            }
            data = parsed
        }
        return data
    }

    private static func decodeAutoAI(_ root: Any, op: String) throws -> Any {
        guard let dict = root as? [String: Any], let header = ci(dict, "header") as? [String: Any] else {
            return try decodeGApp(root, op: op)
        }
        let code = codeString(ci(header, "c"))
        if !code.isEmpty && code != "0" {
            if code == "1013" { throw GWMError.riskControl }
            let msg = (ci(header, "m") as? String) ?? ""
            if code == "-114" {
                throw GWMError.auth("\(op): 上一条远控还在执行中（-114 \(msg)），车端执行通常需 10~30 秒，请稍候再按")
            }
            throw GWMError.auth("\(op): AutoAI 返回错误码 \(code) \(msg)".trimmingCharacters(in: .whitespaces))
        }
        return ci(dict, "body") ?? root
    }

    private static func codeString(_ v: Any?) -> String {
        if let s = v as? String { return s }
        if let n = v as? NSNumber { return n.stringValue }
        return ""
    }

    // MARK: 签名与加密

    static func sha256Hex(_ s: String) -> String {
        SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    static func md5Hex(_ s: String) -> String {
        Insecure.MD5.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func derivedSecret(timestamp: String, deviceId: String, authorization: String) -> String {
        let ts = max(0, Int64(timestamp.trimmingCharacters(in: .whitespaces)) ?? 0)
        let index = Int(ts % 100_000 % 32)
        var source = Array(C.secret36)
        if ts & 1 == 1 {
            source = (0..<6).flatMap { column in (0..<6).map { row in Array(C.secret36)[row * 6 + column] } }
        }
        let repeated = source + source
        let secretSelection = String(repeated[index..<(index + 6)])
        let deviceOffset = Int(ts % 8)
        let deviceChars = Array(deviceId)
        let deviceSelection = deviceChars.count >= deviceOffset + 6
            ? String(deviceChars[deviceOffset..<(deviceOffset + 6)]) : ""
        let trimmed = authorization.trimmingCharacters(in: .whitespaces)
        let authSelection = trimmed.count > 9 ? String(Array(trimmed)[3..<9]) : ""
        return C.secret32 + secretSelection + deviceSelection + authSelection
    }

    static func defaultSign(method: String, url: String, rawBody: String?,
                            headers: [String: String]) -> String {
        var canonical = method.uppercased() + url
        for name in ["AppId", "Authorization", "DeviceId", "NoteId",
                     "SourceApp", "SourceAppVer", "SourceType", "Timestamp"] {
            canonical += "\(name.lowercased()):\(headers[name] ?? "")"
        }
        if method.uppercased() != "GET" { canonical += "json=" + (rawBody ?? "") }
        canonical += derivedSecret(timestamp: headers["Timestamp"] ?? "",
                                   deviceId: headers["DeviceId"] ?? "",
                                   authorization: headers["Authorization"] ?? "")
        return sha256Hex(canonical)
    }

    static func javaURLEncode(_ value: String) -> String {
        var out = ""
        for byte in value.utf8 {
            let ch = Character(UnicodeScalar(byte))
            if ch.isASCII && (ch.isLetter || ch.isNumber || "-_.*".contains(ch)) {
                out.append(ch)
            } else if byte == 0x20 { out += "+" }
            else { out += String(format: "%%%02X", byte) }
        }
        return out
    }

    static func beanTechSign(method: String, path: String, nonce: String,
                             timestamp: String, parameter: String) -> String {
        let decodedPath = "/" + path.split(separator: "/").map {
            String($0).removingPercentEncoding ?? String($0)
        }.joined(separator: "/")
        let authorization = "bt-auth-appkey:\(C.beanTechAppKey)bt-auth-nonce:\(nonce)bt-auth-timestamp:\(timestamp)"
        var encoded = javaURLEncode(method.uppercased() + decodedPath + authorization + parameter + C.beanSecret)
        for w in ["+", "%20", "%0A", "%09", "%0D"] { encoded = encoded.replacingOccurrences(of: w, with: "") }
        return sha256Hex(encoded)
    }

    static func autoAISign(timestamp: String) -> String {
        let key = SymmetricKey(data: Data("C_KEY=\(C.autoAICKey)&API_KEY=\(C.autoAIPrivateKey)".utf8))
        let mac = HMAC<Insecure.SHA1>.authenticationCode(
            for: Data("SIGN_BODY=[]&SIGN_TIME=\(timestamp)".utf8), using: key)
        return Data(mac).base64EncodedString()
    }

    // G_A 信封：OpenSSL 兼容 AES-256-CBC，EVP_BytesToKey(MD5) 派生 key+iv
    static func encryptGApp(_ plaintext: String, keyId: Int = 1) throws -> String {
        guard let password = C.gAppPasswords[keyId] else { throw GWMError.schema("G_A keyId 无效") }
        let salt = randomBytes(8)
        let (key, iv) = deriveOpenSSLKey(password: password, salt: salt)
        let cipher = try aesCBC(data: Data(plaintext.utf8), key: key, iv: iv, encrypt: true)
        let payload = (Data("Salted__".utf8) + salt + cipher).base64EncodedString()
        return "G_A(\(payload),\(keyId))"
    }

    static func decryptGApp(_ wrapped: String) throws -> String {
        guard wrapped.hasPrefix("G_A("), wrapped.hasSuffix(")"),
              let sep = wrapped.lastIndex(of: ",") else {
            throw GWMError.schema("G_A 信封格式错误")
        }
        let keyIdText = wrapped[wrapped.index(after: sep)..<wrapped.index(before: wrapped.endIndex)]
        guard let keyId = Int(keyIdText), let password = C.gAppPasswords[keyId] else {
            throw GWMError.schema("G_A keyId 无效")
        }
        guard wrapped.count <= 1_000_000 else { throw GWMError.schema("G_A 信封过大") }
        let b64 = wrapped[wrapped.index(wrapped.startIndex, offsetBy: 4)..<sep]
            .filter { !$0.isWhitespace }
        guard let encrypted = Data(base64Encoded: String(b64)), encrypted.count >= 32,
              encrypted.count % 16 == 0,
              encrypted.prefix(8) == Data("Salted__".utf8) else {
            throw GWMError.schema("G_A 载荷格式错误")
        }
        let salt = encrypted.subdata(in: 8..<16)
        let cipher = encrypted.subdata(in: 16..<encrypted.count)
        let (key, iv) = deriveOpenSSLKey(password: password, salt: salt)
        let plain = try aesCBC(data: cipher, key: key, iv: iv, encrypt: false)
        guard let text = String(data: plain, encoding: .utf8) else {
            throw GWMError.schema("G_A 解密结果不是 UTF-8")
        }
        return text
    }

    private static func deriveOpenSSLKey(password: String, salt: Data) -> (Data, Data) {
        var derived = Data(), previous = Data()
        while derived.count < 48 {
            previous = Data(Insecure.MD5.hash(data: previous + Data(password.utf8) + salt))
            derived += previous
        }
        return (derived.subdata(in: 0..<32), derived.subdata(in: 32..<48))
    }

    private static func aesCBC(data: Data, key: Data, iv: Data, encrypt: Bool) throws -> Data {
        guard !data.isEmpty, key.count == 32, iv.count == 16 else {
            throw GWMError.schema("AES 输入无效")
        }
        var out = Data(count: data.count + kCCBlockSizeAES128)
        let outCapacity = out.count
        var moved = 0
        let status = out.withUnsafeMutableBytes { outBuf in
            data.withUnsafeBytes { inBuf in
                key.withUnsafeBytes { keyBuf in
                    iv.withUnsafeBytes { ivBuf in
                        CCCrypt(CCOperation(encrypt ? kCCEncrypt : kCCDecrypt),
                                CCAlgorithm(kCCAlgorithmAES),
                                CCOptions(kCCOptionPKCS7Padding),
                                keyBuf.baseAddress, key.count,
                                ivBuf.baseAddress,
                                inBuf.baseAddress, data.count,
                                outBuf.baseAddress, outCapacity, &moved)
                    }
                }
            }
        }
        guard status == kCCSuccess else { throw GWMError.schema("AES 加解密失败（\(status)）") }
        out.count = moved
        return out
    }

    // MARK: 工具

    static func ci(_ dict: [String: Any], _ name: String) -> Any? {
        let folded = name.lowercased()
        for (k, v) in dict where k.lowercased() == folded { return v }
        return nil
    }

    static func normKeys(_ obj: Any, depth: Int = 0) -> Any {
        guard depth < 12 else { return obj }
        if let dict = obj as? [String: Any] {
            var out: [String: Any] = [:]
            for (k, v) in dict { out[k.lowercased()] = normKeys(v, depth: depth + 1) }
            return out
        }
        if let arr = obj as? [Any] { return arr.map { normKeys($0, depth: depth + 1) } }
        return obj
    }

    static func quoteAll(_ s: String) -> String {
        var out = ""
        for byte in s.utf8 {
            let ch = Character(UnicodeScalar(byte))
            if ch.isASCII && (ch.isLetter || ch.isNumber || "-_.~".contains(ch)) { out.append(ch) }
            else { out += String(format: "%%%02X", byte) }
        }
        return out
    }

    static func randomBytes(_ n: Int) -> Data {
        var bytes = [UInt8](repeating: 0, count: n)
        _ = SecRandomCopyBytes(kSecRandomDefault, n, &bytes)
        return Data(bytes)
    }
    static func randomHex(_ n: Int) -> String {
        randomBytes(n).map { String(format: "%02x", $0) }.joined()
    }
    static func randomNonce() -> String { String(sha256Hex(randomHex(16).uppercased()).prefix(16)) }
    static func randomSequence() -> String {
        randomHex(16) + String(Int.random(in: 1000...9999))
    }
    static func nowMs() -> String { String(Int64(Date().timeIntervalSince1970 * 1000)) }
    static func chinaTimestamp() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: 8 * 3600)
        f.dateFormat = "yyyyMMddHHmmss"
        let ms = Int(Date().timeIntervalSince1970 * 1000) % 1000
        return f.string(from: Date()) + String(format: "%03d", ms)
    }
}
