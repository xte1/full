import Foundation
import ZIPFoundation

struct ProjectArchive {
    static func export(project: ProjectDocument) throws -> URL {
        let temporary = FileManager.default.temporaryDirectory
        let folder = temporary.appendingPathComponent("AppCraftExport_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let jsonURL = folder.appendingPathComponent("project.json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(project).write(to: jsonURL, options: .atomic)

        let archiveURL = temporary.appendingPathComponent("\(safeFileName(project.projectMeta.name))_AppCraft.zip")
        try? FileManager.default.removeItem(at: archiveURL)
        let archive = try Archive(url: archiveURL, accessMode: .create)
        try archive.addEntry(with: "project.json", relativeTo: folder, compressionMethod: .deflate)
        return archiveURL
    }

    static func importProject(from sourceURL: URL) throws -> ProjectDocument {
        let didStart = sourceURL.startAccessingSecurityScopedResource()
        defer { if didStart { sourceURL.stopAccessingSecurityScopedResource() } }
        let ext = sourceURL.pathExtension.lowercased()
        let jsonData: Data
        if ext == "json" {
            jsonData = try Data(contentsOf: sourceURL)
        } else if ext == "zip" {
            let destination = FileManager.default.temporaryDirectory.appendingPathComponent("AppCraftImport_\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: destination) }
            let archive = try Archive(url: sourceURL, accessMode: .read)
            for entry in archive {
                let components = entry.path.split(separator: "/")
                guard !entry.path.hasPrefix("/"), !components.contains(".."), entry.type == .file else { continue }
                let output = destination.appendingPathComponent(entry.path)
                try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
                try archive.extract(entry, to: output)
            }
            guard let projectFile = findProjectJSON(in: destination) else {
                throw ArchiveError.projectJSONNotFound
            }
            jsonData = try Data(contentsOf: projectFile)
        } else {
            throw ArchiveError.unsupportedFile
        }
        let project = try JSONDecoder().decode(ProjectDocument.self, from: jsonData)
        guard !project.screens.isEmpty else { throw ArchiveError.emptyProject }
        return project
    }

    private static func findProjectJSON(in folder: URL) -> URL? {
        guard let enumerator = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil) else { return nil }
        for case let url as URL in enumerator where url.lastPathComponent.lowercased() == "project.json" {
            return url
        }
        return nil
    }

    private static func safeFileName(_ value: String) -> String {
        let cleaned = value.replacingOccurrences(of: "[^a-zA-Z0-9_-]+", with: "_", options: .regularExpression)
        return cleaned.isEmpty ? "AppCraftProject" : cleaned
    }
}

enum ArchiveError: LocalizedError {
    case unsupportedFile
    case projectJSONNotFound
    case emptyProject
    var errorDescription: String? {
        switch self {
        case .unsupportedFile: return "الملف المدعوم هو JSON أو ZIP فقط"
        case .projectJSONNotFound: return "لم يتم العثور على project.json داخل ZIP"
        case .emptyProject: return "المشروع لا يحتوي على شاشات"
        }
    }
}
