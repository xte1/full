import Foundation

struct CodeGenerator {
    static func projectSummary(_ project: ProjectDocument) -> String {
        let screenLines = project.screens.map { screen in
            "// \(screen.name) [\(screen.id)] — \(screen.elements.count) عناصر"
        }.joined(separator: "\n")
        let elementLines = project.screens.flatMap { screen in
            screen.elements.map { element in
                "// \(screen.name): \(element.type) id=\(element.id) frame=(\(Int(element.frame.x)),\(Int(element.frame.y)),\(Int(element.frame.width)),\(Int(element.frame.height)))"
            }
        }.joined(separator: "\n")
        return """
        // AppCraft Studio — project.json preview
        // Bundle ID: \(project.projectMeta.bundleId)
        // Version: \(project.projectMeta.versionName) (\(project.projectMeta.versionCode))
        \(screenLines)

        \(elementLines)
        """
    }
}
