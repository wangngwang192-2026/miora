import Foundation

enum UpdateChecker {

    struct Manifest: Decodable {
        let version: String
        let build: Int
    }

    enum UpdateError: Error {
        case missingSource
        case invalidResponse
    }

    static func check() async throws -> String {

        guard let source = Bundle.main.object(
            forInfoDictionaryKey: "MioraUpdateManifest"
        ) as? String,

        let url = URL(string: source),

        url.scheme == "https" else {

            throw UpdateError.missingSource
        }

        var request = URLRequest(url: url)

        request.cachePolicy = .reloadIgnoringLocalCacheData

        request.timeoutInterval = 15

        let configuration = URLSessionConfiguration.ephemeral

        configuration.httpShouldSetCookies = false

        configuration.urlCredentialStorage = nil

        let session = URLSession(configuration: configuration)

        defer {
            session.finishTasksAndInvalidate()
        }

        let (data, response) = try await session.data(
            for: request
        )

        guard let http = response as? HTTPURLResponse,

              http.statusCode == 200,

              data.count < 65536 else {

            throw UpdateError.invalidResponse
        }

        let manifest = try JSONDecoder().decode(
            Manifest.self,
            from: data
        )

        let current = Int(

            Bundle.main.object(
                forInfoDictionaryKey: "CFBundleVersion"
            ) as? String ?? "0"

        ) ?? 0

        if manifest.build > current {

            return "发现新版本 \(manifest.version)"
        }

        return "当前已是最新版本"
    }
}

