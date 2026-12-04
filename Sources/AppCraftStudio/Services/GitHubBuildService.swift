import Foundation

struct GitHubBuildService {
    struct Settings {
        let owner: String
        let repository: String
        let branch: String
        let token: String
    }

    static func uploadProjectAndStartBuild(project: ProjectDocument, settings: Settings) async throws -> URL {
        let base = "https://api.github.com/repos/\(settings.owner)/\(settings.repository)"
        let filePath = "build-input/project.json"
        let contentsURL = URL(string: "\(base)/contents/\(filePath)")!

        var existingSHA: String?
        var readRequest = URLRequest(url: contentsURL.appending(queryItems: [URLQueryItem(name: "ref", value: settings.branch)]))
        configure(&readRequest, token: settings.token)
        let (readData, readResponse) = try await URLSession.shared.data(for: readRequest)
        if let http = readResponse as? HTTPURLResponse {
            if http.statusCode == 200 {
                existingSHA = (try? JSONSerialization.jsonObject(with: readData) as? [String: Any])?["sha"] as? String
            } else if http.statusCode != 404 {
                throw GitHubBuildError.http(http.statusCode, "تعذر فحص ملف المشروع في GitHub")
            }
        }

        let projectData = try JSONEncoder.pretty.encode(project)
        var body: [String: Any] = [
            "message": "AppCraft Studio: update build-input/project.json",
            "content": projectData.base64EncodedString(),
            "branch": settings.branch
        ]
        if let existingSHA { body["sha"] = existingSHA }
        var uploadRequest = URLRequest(url: contentsURL)
        uploadRequest.httpMethod = "PUT"
        configure(&uploadRequest, token: settings.token)
        uploadRequest.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (_, uploadResponse) = try await URLSession.shared.data(for: uploadRequest)
        guard let uploadHTTP = uploadResponse as? HTTPURLResponse, (200...201).contains(uploadHTTP.statusCode) else {
            let code = (uploadResponse as? HTTPURLResponse)?.statusCode ?? -1
            throw GitHubBuildError.http(code, "فشل رفع project.json إلى المستودع")
        }

        let dispatchURL = URL(string: "\(base)/actions/workflows/build-all.yml/dispatches")!
        var dispatchRequest = URLRequest(url: dispatchURL)
        dispatchRequest.httpMethod = "POST"
        configure(&dispatchRequest, token: settings.token)
        dispatchRequest.httpBody = try JSONSerialization.data(withJSONObject: [
            "ref": settings.branch,
            "inputs": ["project_file": filePath]
        ])
        let (_, dispatchResponse) = try await URLSession.shared.data(for: dispatchRequest)
        guard let dispatchHTTP = dispatchResponse as? HTTPURLResponse, dispatchHTTP.statusCode == 204 else {
            let code = (dispatchResponse as? HTTPURLResponse)?.statusCode ?? -1
            throw GitHubBuildError.http(code, "تم رفع المشروع لكن تعذر تشغيل GitHub Actions. تحقق من صلاحيات Actions")
        }
        return URL(string: "https://github.com/\(settings.owner)/\(settings.repository)/actions")!
    }

    private static func configure(_ request: inout URLRequest, token: String) {
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("AppCraftStudio-iOS", forHTTPHeaderField: "User-Agent")
    }
}

private extension JSONEncoder {
    static var pretty: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return encoder
    }
}

enum GitHubBuildError: LocalizedError {
    case http(Int, String)
    var errorDescription: String? {
        if case .http(let code, let message) = self { return "\(message) (HTTP \(code))" }
        return "حدث خطأ في GitHub"
    }
}
