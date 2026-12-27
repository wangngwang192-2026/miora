import Foundation

enum CacheManager {

    static var directory: URL {

        FileManager.default.urls(
            for: .cachesDirectory,
            in: .userDomainMask
        )[0].appendingPathComponent(
            "MioraMedia",
            isDirectory: true
        )
    }

    static func createDirectory() throws {

        try FileManager.default.createDirectory(

            at: directory,

            withIntermediateDirectories: true
        )
    }

    static func size() -> Int64 {

        let keys: Set<URLResourceKey> = [
            .isRegularFileKey,
            .fileAllocatedSizeKey
        ]

        guard let enumerator = FileManager.default.enumerator(

            at: directory,

            includingPropertiesForKeys: Array(keys)

        ) else {

            return 0
        }

        var total: Int64 = 0

        for case let file as URL in enumerator {

            guard let values = try? file.resourceValues(
                forKeys: keys
            ),

            values.isRegularFile == true else {

                continue
            }

            total += Int64(
                values.fileAllocatedSize ?? 0
            )
        }

        return total
    }

    static func clearDisk() throws {

        let manager = FileManager.default

        if manager.fileExists(atPath: directory.path) {

            try manager.removeItem(at: directory)
        }

        try createDirectory()

        // 覆盖适配器实际使用的媒体缓存（Existing/ChatModel.mediaFile
        // 写入 caches/media，头像缓存为 caches/miora-avatar.*），
        // 不触碰登录容器。
        let caches = manager.urls(
            for: .cachesDirectory,
            in: .userDomainMask
        )[0]
        for name in ["media", "miora-avatar.png", "miora-avatar.mp4"] {
            let item = caches.appendingPathComponent(name)
            if manager.fileExists(atPath: item.path) {
                try? manager.removeItem(at: item)
            }
        }
    }

    @MainActor
    static func clear() async throws {

        MessageImageView.cache.removeAllObjects()

        try await Task.detached {

            try clearDisk()

        }.value
    }
}
