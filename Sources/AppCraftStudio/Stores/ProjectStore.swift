import Foundation
import Combine

@MainActor
final class ProjectStore: ObservableObject {
    @Published private(set) var projects: [ProjectDocument] = []
    @Published var activeProject: ProjectDocument?
    @Published var activeScreenID: String?
    @Published var selectedElementID: String?
    @Published var activeTab: EditorTab = .design
    @Published var previewTextOverrides: [String: String] = [:]
    @Published var runtimeVariables: [String: Double] = [:]
    @Published var statusMessage: String?
    @Published var lastBuildURL: URL?

    private var undoStack: [Data] = []
    private var redoStack: [Data] = []
    private var canvasTransaction: Data?
    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return encoder
    }()

    init() { loadProjects() }

    var currentScreen: ProjectScreen? {
        guard let project = activeProject else { return nil }
        return project.screens.first(where: { $0.id == activeScreenID }) ?? project.screens.first
    }

    var selectedElement: CanvasElement? {
        guard let id = selectedElementID else { return nil }
        return currentScreen?.elements.first(where: { $0.id == id })
    }

    func createProject(name: String, bundleID: String? = nil) {
        let normalized = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { statusMessage = "اكتب اسم المشروع أولاً"; return }
        let slug = normalized.lowercased()
            .replacingOccurrences(of: "[^a-z0-9]+", with: ".", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        let finalBundle = bundleID ?? "com.appcraft.\(slug.isEmpty ? "myapp" : slug)"
        let project = ProjectDocument.new(name: normalized, bundleID: finalBundle)
        projects.insert(project, at: 0)
        activeProject = project
        activeScreenID = project.screens.first?.id
        selectedElementID = nil
        undoStack.removeAll(); redoStack.removeAll()
        persist(project)
    }

    func openProject(_ project: ProjectDocument) {
        activeProject = project
        activeScreenID = project.screens.first(where: { $0.isInitial })?.id ?? project.screens.first?.id
        selectedElementID = nil
        undoStack.removeAll(); redoStack.removeAll()
        resetPreviewRuntime()
    }

    func closeProject() {
        saveActiveProject()
        activeProject = nil
        activeScreenID = nil
        selectedElementID = nil
        activeTab = .design
    }

    func saveActiveProject() {
        guard let project = activeProject else { return }
        persist(project)
    }

    func deleteProject(_ project: ProjectDocument) {
        projects.removeAll { $0.id == project.id }
        let url = projectURL(id: project.id)
        try? FileManager.default.removeItem(at: url)
        if activeProject?.id == project.id { closeProject() }
    }

    func commit(_ mutation: (inout ProjectDocument) -> Void) {
        guard var project = activeProject else { return }
        if let snapshot = try? encoder.encode(project) {
            undoStack.append(snapshot)
            if undoStack.count > 100 { undoStack.removeFirst() }
            redoStack.removeAll()
        }
        mutation(&project)
        activeProject = project
        persist(project)
    }

    func undo() {
        guard let current = activeProject, let previous = undoStack.popLast(), let currentData = try? encoder.encode(current),
              let restored = try? JSONDecoder().decode(ProjectDocument.self, from: previous) else { return }
        redoStack.append(currentData)
        activeProject = restored
        activeScreenID = restored.screens.first(where: { $0.isInitial })?.id ?? restored.screens.first?.id
        persist(restored)
    }

    func redo() {
        guard let current = activeProject, let next = redoStack.popLast(), let currentData = try? encoder.encode(current),
              let restored = try? JSONDecoder().decode(ProjectDocument.self, from: next) else { return }
        undoStack.append(currentData)
        activeProject = restored
        activeScreenID = restored.screens.first(where: { $0.isInitial })?.id ?? restored.screens.first?.id
        persist(restored)
    }

    func beginCanvasTransaction() {
        guard canvasTransaction == nil, let project = activeProject else { return }
        canvasTransaction = try? encoder.encode(project)
    }

    func updateFrameTransient(elementID: String, frame: ElementFrame) {
        guard var project = activeProject,
              let screenIndex = project.screens.firstIndex(where: { $0.id == activeScreenID }),
              let elementIndex = project.screens[screenIndex].elements.firstIndex(where: { $0.id == elementID }) else { return }
        project.screens[screenIndex].elements[elementIndex].frame = frame
        activeProject = project
    }

    func finishCanvasTransaction() {
        guard let before = canvasTransaction, let project = activeProject else { canvasTransaction = nil; return }
        canvasTransaction = nil
        if let after = try? encoder.encode(project), before != after {
            undoStack.append(before)
            if undoStack.count > 100 { undoStack.removeFirst() }
            redoStack.removeAll()
            persist(project)
        }
    }

    func addElement(type: String) {
        let defaults = defaultStyle(for: type)
        let element = CanvasElement(
            id: "\(type.lowercased())_\(UUID().uuidString.prefix(6).lowercased())",
            type: type, zIndex: (currentScreen?.elements.map(\.zIndex).max() ?? 0) + 1,
            locked: false, visible: true,
            frame: ElementFrame(x: 40, y: 300, width: type == "Button" ? 300 : 250, height: type == "Button" ? 56 : 48, widthMode: "fixed", heightMode: "fixed"),
            style: defaults
        )
        commit { project in
            guard let index = project.screens.firstIndex(where: { $0.id == activeScreenID }) else { return }
            project.screens[index].elements.append(element)
        }
        selectedElementID = element.id
    }

    func deleteSelectedElement() {
        guard let id = selectedElementID else { return }
        commit { project in
            guard let index = project.screens.firstIndex(where: { $0.id == activeScreenID }) else { return }
            project.screens[index].elements.removeAll { $0.id == id }
        }
        selectedElementID = nil
    }

    func updateElementStyle(elementID: String, key: String, value: JSONValue) {
        commit { project in
            guard let screenIndex = project.screens.firstIndex(where: { $0.id == activeScreenID }),
                  let elementIndex = project.screens[screenIndex].elements.firstIndex(where: { $0.id == elementID }) else { return }
            project.screens[screenIndex].elements[elementIndex].style[key] = value
        }
    }

    func updateElementGeometry(elementID: String, key: String, value: Double) {
        commit { project in
            guard let screenIndex = project.screens.firstIndex(where: { $0.id == activeScreenID }),
                  let elementIndex = project.screens[screenIndex].elements.firstIndex(where: { $0.id == elementID }) else { return }
            switch key {
            case "x": project.screens[screenIndex].elements[elementIndex].frame.x = value
            case "y": project.screens[screenIndex].elements[elementIndex].frame.y = value
            case "width": project.screens[screenIndex].elements[elementIndex].frame.width = max(24, value)
            case "height": project.screens[screenIndex].elements[elementIndex].frame.height = max(24, value)
            default: break
            }
        }
    }

    func updateScreenBackground(_ color: String) {
        commit { project in
            guard let index = project.screens.firstIndex(where: { $0.id == activeScreenID }) else { return }
            project.screens[index].backgroundColor = color
        }
    }

    func addScreen() {
        let number = (activeProject?.screens.count ?? 0) + 1
        let screen = ProjectScreen(
            id: "screen_\(UUID().uuidString.prefix(8).lowercased())", name: "شاشة \(number)",
            isInitial: false, layoutMode: "hybrid", backgroundColor: "#0F172A", statusBarStyle: "light",
            elements: [], variables: [], blocks: []
        )
        commit { $0.screens.append(screen) }
        activeScreenID = screen.id
        selectedElementID = nil
    }

    func addBlock(opcode: String, category: String) {
        let inputs: [String: JSONValue]
        switch opcode {
        case "event_on_click": inputs = ["ELEMENT_ID": .string(selectedElementID ?? "btn_action_primary")]
        case "var_change_by": inputs = ["VAR_NAME": .string("العداد"), "DELTA": .number(1)]
        case "var_set": inputs = ["VAR_NAME": .string("العداد"), "VALUE": .number(0)]
        case "ui_set_text": inputs = ["ELEMENT_ID": .string(selectedElementID ?? "lbl_welcome"), "TEXT": .string("نص جديد")]
        case "ui_alert": inputs = ["TITLE": .string("تنبيه"), "MESSAGE": .string("تم تنفيذ البلوك")]
        case "storage_set": inputs = ["KEY": .string("sample"), "VALUE": .string("value")]
        case "network_get": inputs = ["URL": .string("https://example.com")]
        case "open_url": inputs = ["URL": .string("https://example.com")]
        default: inputs = [:]
        }
        let node = BlockNode(opcode: opcode, category: category, inputs: inputs)
        commit { project in
            guard let index = project.screens.firstIndex(where: { $0.id == activeScreenID }) else { return }
            if project.screens[index].blocks == nil { project.screens[index].blocks = [] }
            let roots = project.screens[index].blocks ?? []
            if let last = roots.last {
                var cursor = last
                while let next = cursor.next { cursor = next }
                cursor.next = node
            } else {
                project.screens[index].blocks = [node]
            }
        }
    }

    func removeBlock(id: String) {
        commit { project in
            guard let index = project.screens.firstIndex(where: { $0.id == activeScreenID }) else { return }
            project.screens[index].blocks?.removeAll { $0.id == id }
        }
    }

    func resetPreviewRuntime() {
        previewTextOverrides.removeAll()
        runtimeVariables.removeAll()
        guard let screen = currentScreen else { return }
        for variable in screen.variables ?? [] {
            runtimeVariables[variable.name] = variable.initialValue.numberValue ?? 0
        }
    }

    func runClick(elementID: String) {
        guard let screen = currentScreen else { return }
        for root in screen.blocks ?? [] {
            guard root.opcode == "event_on_click", root.inputs["ELEMENT_ID"]?.stringValue == elementID else { continue }
            var cursor = root.next
            while let block = cursor {
                execute(block, screen: screen)
                cursor = block.next
            }
        }
    }

    private func execute(_ block: BlockNode, screen: ProjectScreen) {
        switch block.opcode {
        case "var_change_by":
            let name = block.inputs["VAR_NAME"]?.stringValue ?? "value"
            runtimeVariables[name, default: 0] += block.inputs["DELTA"]?.numberValue ?? 1
        case "var_set":
            let name = block.inputs["VAR_NAME"]?.stringValue ?? "value"
            runtimeVariables[name] = block.inputs["VALUE"]?.numberValue ?? 0
        case "ui_set_text":
            let id = block.inputs["ELEMENT_ID"]?.stringValue ?? ""
            previewTextOverrides[id] = resolve(block.inputs["TEXT"], depth: 0)
        case "ui_alert":
            statusMessage = block.inputs["MESSAGE"]?.stringValue ?? "تم تنفيذ البلوك"
        case "storage_set":
            let key = block.inputs["KEY"]?.stringValue ?? ""
            let value = block.inputs["VALUE"]?.stringValue ?? ""
            UserDefaults.standard.set(value, forKey: "AppCraft.Storage.\(key)")
        default:
            break
        }
    }

    private func resolve(_ value: JSONValue?, depth: Int) -> String {
        guard let value, depth < 12 else { return "" }
        if let text = value.stringValue { return text }
        if let object = value.objectValue {
            let opcode = object["opcode"]?.stringValue ?? ""
            let inputs = object["inputs"]?.objectValue ?? [:]
            if opcode == "var_get" {
                let name = inputs["VAR_NAME"]?.stringValue ?? ""
                let number = runtimeVariables[name] ?? 0
                return number == floor(number) ? String(Int(number)) : String(number)
            }
            if opcode == "op_join_text" {
                return resolve(inputs["A"], depth: depth + 1) + resolve(inputs["B"], depth: depth + 1)
            }
        }
        return value.stringValue ?? ""
    }

    func exportProject() throws -> URL {
        guard let project = activeProject else { throw ProjectStoreError.noActiveProject }
        return try ProjectArchive.export(project: project)
    }

    func importProject(from url: URL) throws {
        let project = try ProjectArchive.importProject(from: url)
        if let index = projects.firstIndex(where: { $0.id == project.id }) { projects[index] = project }
        else { projects.insert(project, at: 0) }
        activeProject = project
        activeScreenID = project.screens.first(where: { $0.isInitial })?.id ?? project.screens.first?.id
        selectedElementID = nil
        persist(project)
    }

    private func defaultStyle(for type: String) -> [String: JSONValue] {
        switch type {
        case "Button": return ["text": .string("زر جديد"), "fontSize": .number(17), "textColor": .string("#FFFFFF"), "backgroundColor": .string("#2F80ED"), "cornerRadius": .number(14)]
        case "Heading": return ["text": .string("عنوان جديد"), "fontSize": .number(24), "fontWeight": .string("bold"), "textColor": .string("#FFFFFF"), "backgroundColor": .string("#00000000")]
        case "Text": return ["text": .string("نص جديد"), "fontSize": .number(16), "textColor": .string("#FFFFFF"), "backgroundColor": .string("#00000000")]
        case "TextField": return ["text": .string("حقل إدخال"), "fontSize": .number(16), "textColor": .string("#FFFFFF"), "backgroundColor": .string("#1E293B"), "cornerRadius": .number(10)]
        case "Image": return ["text": .string("صورة"), "systemImage": .string("photo"), "backgroundColor": .string("#1E293B"), "cornerRadius": .number(10)]
        case "Toggle": return ["text": .string("تفعيل الخيار"), "textColor": .string("#FFFFFF"), "backgroundColor": .string("#00000000")]
        case "Slider": return ["text": .string("القيمة"), "backgroundColor": .string("#00000000")]
        case "Divider": return ["backgroundColor": .string("#475569")]
        default: return ["text": .string(type), "textColor": .string("#FFFFFF"), "backgroundColor": .string("#1E293B"), "cornerRadius": .number(8)]
        }
    }

    private func loadProjects() {
        let folder = projectsFolder()
        guard let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return }
        projects = files.filter { $0.pathExtension.lowercased() == "json" }.compactMap { url in
            guard let data = try? Data(contentsOf: url) else { return nil }
            return try? JSONDecoder().decode(ProjectDocument.self, from: data)
        }.sorted { $0.projectMeta.name.localizedCompare($1.projectMeta.name) == .orderedAscending }
    }

    private func persist(_ project: ProjectDocument) {
        do {
            let data = try encoder.encode(project)
            try data.write(to: projectURL(id: project.id), options: .atomic)
            if let index = projects.firstIndex(where: { $0.id == project.id }) { projects[index] = project }
            else { projects.insert(project, at: 0) }
        } catch {
            statusMessage = "تعذر حفظ المشروع: \(error.localizedDescription)"
        }
    }

    private func projectsFolder() -> URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let folder = documents.appendingPathComponent("AppCraftProjects", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func projectURL(id: String) -> URL {
        projectsFolder().appendingPathComponent("\(id).json")
    }
}

enum EditorTab: String, CaseIterable, Identifiable {
    case design = "التصميم"
    case blocks = "البلوكات"
    case preview = "المعاينة"
    case files = "الملفات"
    case export = "التصدير"
    var id: String { rawValue }
}

enum ProjectStoreError: LocalizedError {
    case noActiveProject
    var errorDescription: String? { "لا يوجد مشروع مفتوح" }
}
