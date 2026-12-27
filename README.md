# Miora

单账号、单窗口、全屏原生 iOS Muse 客户端。沉浸式半透明动态大头像
（默认屏宽 80%、不透明度 70%、可调可存、触摸穿透、键盘开合不动），
聊天记录从头像背后滚动，超透明玻璃 Dock。

## 结构

- `Miora/Core/MuseService.swift` — 客户端数据接口（GPT 原型）
- `Miora/Core/ExistingMuseAdapter.swift` — 适配器：实现 MuseService，
  底层复用实验版已真机验证的纯 Swift 原生协议核心，只做转译
- `Miora/Existing/` — 实验版协议核心副本（NoiseXX、MuseProtocol、
  WebSession、AvatarStore、ChatModel），实验版工程本身未改动；
  副本改动：独立 WKWebsiteDataStore UUID、头像缓存改名、
  新增 renameSession（路径据逆向报告，body 未真机验证）、
  暴露 protocolClient、去掉实验版更新检查地址
- 其余 UI 文件为 GPT 原型还原后静态修复版
- `Miora/Resources/Assets.xcassets` — 独立图标（深蓝紫渐变 + 白色 M
  光带，程序绘制的正式占位图，待老板确认或替换）

## 约束

- Bundle ID `com.miora.personal.chat.b493e2`，与主力版/实验版不冲突
- 只用小号测试，固定出口，不自动审批，不绑卡
- 登录凭据只在独立隔离 WKWebsiteDataStore 与内存，不进日志/源码/仓库
- 重置账号只清本机，不删服务器账号与历史

## 编译（老板确认后才执行）

Codemagic 免费云 Mac（mac_mini_m2，Xcode latest），工作流
`unsigned-ios`：xcodegen generate → scripts/package.sh 出未签名 IPA
并拆包校验（Info.plist 两键、版本号、Bundle ID、ARM64）。
不要一改一编；不要用 GitHub Actions macOS runner。

## 未验证

未经 Xcode 编译；真机登录、流式、头像同步、改名 body、选项卡、
媒体播放均待首包真机验证。检查更新无更新源时明确报错，不伪造成功。
