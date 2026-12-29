# GWM CarMate

哈弗第三代车型 iOS 控车 App（SwiftUI，液态玻璃风格）。五页：车况 / 远控 / 行程 / 油耗 / 我的。
包内不带任何车辆信息；用户在自己手机上用手机号短信登录自己的长城汽车账号后，才拉取车辆数据。登录会话存本机 Keychain。

## 接口（已接入）

协议思路移植自开源项目 [chaosl1996/gwm_cn_ha](https://github.com/chaosl1996/gwm_cn_ha)
（其协议源自 ha-gwm-ev 对官方 App 的逆向），Swift 实现在 `HavalCockpit/GWMClient.swift`：

1. G-App（gapp-api.gwmapp-h.com）：短信验证码发送/登录、refreshToken 续期、车辆列表发现；
   请求带 Sign 签名，敏感 body 走 G_A AES 信封加密。
2. BeanTech（gw-app-gateway.gwmapp-h.com）：SSO 登录、v3.0 车况 getLastStatus、
   T5/sendCmd 与 remote-ctrl/timely 远控（beantech 平台）。
3. AutoAI（gapp-api 代理 + ti.gwm.com.cn:8443）：登录取 tokenId；
   gtsp/navinfo 平台远控走 GW.M.SEND_COMMON_COMMAND（空调映射远程启动/熄火）。

远控已接：闭锁/解锁、空调开（24℃·15 分钟）/关、关全车窗、关天窗、寻车（鸣笛+闪灯）、
远程启动（15 分钟）/熄火、鸣笛、闪灯。全部二次确认；会话过期自动恢复重试一次。

车况已接：门锁/车门/车窗/天窗/发动机、续航、剩余油量、油表、平均油耗、总里程、
电池电量、车内温度、四轮胎压/胎温、GPS 坐标（云端返回时）。

## 注意

- 同一账号在官方 App 与本 App 同时登录会互相顶号，建议注册小号专用
  （小号需先在官方 App 登录一次并能看到车辆）。
- 触发风控（1013）时需先在官方 App 完成验证。
- 行程轨迹、加油记账、私有云、桌面组件尚未接入（页面为占位/云端汇总）。
- 未编译验证（本机无 Swift 工具链），打包时需冒烟测试后再装真机验证登录与远控。
