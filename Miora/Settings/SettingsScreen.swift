import SwiftUI

struct SettingsScreen: View {

    let service: MuseService

    let onAvatarRefresh: @MainActor (MuseProfile) -> Void

    @ObservedObject private var preferences =
        AvatarPreferences.shared

    @Environment(\.dismiss) private var dismiss

    @State private var resetConfirmation = false

    @State private var logoutConfirmation = false

    @State private var message = ""

    @State private var showMessage = false

    @State private var cacheSize = "计算中"

    @State private var working = false

    private var version: String {

        let info = Bundle.main.infoDictionary

        let version = info?[
            "CFBundleShortVersionString"
        ] as? String ?? "未知"

        let build = info?[
            "CFBundleVersion"
        ] as? String ?? "未知"

        return "\(version) (\(build))"
    }

    var body: some View {

        NavigationStack {

            Form {

                Section("沉浸式头像") {

                    VStack(alignment: .leading, spacing: 12) {

                        HStack {

                            Text("头像大小")

                            Spacer()

                            Text(
                                "\(Int((preferences.width * 100).rounded()))%"
                            )
                            .foregroundStyle(.secondary)
                        }

                        Slider(
                            value: $preferences.width,
                            in: 0.50...1.00,
                            step: 0.01
                        )
                    }

                    VStack(alignment: .leading, spacing: 12) {

                        HStack {

                            Text("不透明度")

                            Spacer()

                            Text(
                                "\(Int((preferences.opacity * 100).rounded()))%"
                            )
                            .foregroundStyle(.secondary)
                        }

                        Slider(
                            value: $preferences.opacity,
                            in: 0.20...1.00,
                            step: 0.01
                        )
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        LabeledContent("左右微调", value: "\(Int((preferences.horizontalOffset * 100).rounded()))%")
                        Slider(value: $preferences.horizontalOffset, in: -0.15...0.15, step: 0.01)
                        Button("居中") { preferences.horizontalOffset = 0 }
                            .buttonStyle(.borderless)
                    }
                    Toggle("空会话时显示原色", isOn: $preferences.vividWhenEmpty)
                    Text("有消息时使用上方不透明度，空会话时保留人物原色。")
                        .font(.footnote).foregroundStyle(.secondary)

                    Button("恢复默认设置") {

                        preferences.reset()
                    }

                    Button("重新同步头像") {

                        perform {

                            let profile = try await service.profile(
                                forceRefresh: true
                            )

                            onAvatarRefresh(profile)

                            notify("已重新获取头像资料")
                        }
                    }
                }

                Section("存储") {

                    Button {

                        perform {

                            try await CacheManager.clear()

                            await updateSize()

                            notify("缓存已清理")
                        }

                    } label: {

                        HStack {

                            Text("清理缓存")

                            Spacer()

                            Text(cacheSize)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("关于") {

                    LabeledContent(
                        "当前版本",
                        value: version
                    )

                    Button("检查更新") {

                        perform {

                            let result = try await UpdateChecker.check()

                            notify(result)
                        }
                    }
                }

                Section {

                    Button("退出登录") {

                        logoutConfirmation = true
                    }

                    Button(
                        "重置账号",
                        role: .destructive
                    ) {

                        resetConfirmation = true
                    }

                } footer: {

                    Text("重置只清理本机登录状态和缓存，不删除服务器账号及聊天记录。")
                }
            }

            .disabled(working)

            .navigationTitle("设置")

            .navigationBarTitleDisplayMode(.inline)

            .toolbar {

                ToolbarItem(placement: .confirmationAction) {

                    Button("完成") {
                        dismiss()
                    }
                }
            }

            .task {

                await updateSize()
            }

            .alert(
                "提示",
                isPresented: $showMessage
            ) {

                Button("确定", role: .cancel) {}

            } message: {

                Text(message)
            }

            .confirmationDialog(
                "确认退出登录？",
                isPresented: $logoutConfirmation
            ) {

                Button("退出登录", role: .destructive) {

                    perform {

                        try await service.logout()

                        dismiss()
                    }
                }

                Button("取消", role: .cancel) {}
            }

            .confirmationDialog(
                "确认清除本机登录状态及缓存？",
                isPresented: $resetConfirmation
            ) {

                Button("仅重置本机", role: .destructive) {

                    perform {

                        try await service.resetLocalSession()

                        try await CacheManager.clear()

                        preferences.reset()

                        dismiss()
                    }
                }

                Button("取消", role: .cancel) {}
            }
        }
    }

    @MainActor
    private func perform(

        _ action: @escaping @MainActor () async throws -> Void

    ) {

        guard !working else {
            return
        }

        working = true

        Task {

            defer {
                working = false
            }

            do {

                try await action()

            } catch {

                notify("操作未完成，请稍后再试。")
            }
        }
    }

    @MainActor
    private func updateSize() async {

        let bytes = await Task.detached {

            CacheManager.size()

        }.value

        cacheSize = ByteCountFormatter.string(
            fromByteCount: bytes,
            countStyle: .file
        )
    }

    private func notify(_ value: String) {

        message = value

        showMessage = true
    }
}
