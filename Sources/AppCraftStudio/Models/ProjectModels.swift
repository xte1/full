import Foundation

indirect enum JSONValue: Codable, Equatable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: JSONValue])
    case array([JSONValue])
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null; return }
        if let value = try? container.decode(Bool.self) { self = .bool(value); return }
        if let value = try? container.decode(Double.self) { self = .number(value); return }
        if let value = try? container.decode(String.self) { self = .string(value); return }
        if let value = try? container.decode([String: JSONValue].self) { self = .object(value); return }
        if let value = try? container.decode([JSONValue].self) { self = .array(value); return }
        throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported JSON value")
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .null: try container.encodeNil()
        }
    }

    var stringValue: String? {
        switch self {
        case .string(let value): return value
        case .number(let value): return value == floor(value) ? String(Int(value)) : String(value)
        case .bool(let value): return value ? "true" : "false"
        default: return nil
        }
    }

    var numberValue: Double? {
        switch self {
        case .number(let value): return value
        case .string(let value): return Double(value)
        default: return nil
        }
    }

    var objectValue: [String: JSONValue]? {
        if case .object(let value) = self { return value }
        return nil
    }
}

struct Viewport: Codable, Equatable {
    var width: Double
    var height: Double
}

struct ProjectMeta: Codable, Equatable {
    var id: String
    var name: String
    var bundleId: String
    var versionName: String
    var versionCode: Int
    var direction: String
    var theme: String
    var referenceViewport: Viewport
    var iconAssetId: String?
    var permissions: [String]
}

struct ProjectAsset: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var type: String
    var url: String
}

struct ElementFrame: Codable, Equatable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var widthMode: String?
    var heightMode: String?
}

struct CanvasElement: Codable, Identifiable, Equatable {
    var id: String
    var type: String
    var zIndex: Int
    var locked: Bool
    var visible: Bool
    var frame: ElementFrame
    var style: [String: JSONValue]
}

struct ProjectVariable: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var type: String
    var initialValue: JSONValue
}

final class BlockNode: Codable, Identifiable {
    var id: String
    var opcode: String
    var category: String
    var inputs: [String: JSONValue]
    var next: BlockNode?

    init(id: String = UUID().uuidString, opcode: String, category: String, inputs: [String: JSONValue] = [:], next: BlockNode? = nil) {
        self.id = id
        self.opcode = opcode
        self.category = category
        self.inputs = inputs
        self.next = next
    }

    enum CodingKeys: String, CodingKey { case id, opcode, category, inputs, next }
}

struct ProjectScreen: Codable, Identifiable {
    var id: String
    var name: String
    var isInitial: Bool
    var layoutMode: String
    var backgroundColor: String
    var statusBarStyle: String
    var elements: [CanvasElement]
    var variables: [ProjectVariable]?
    var blocks: [BlockNode]?
}

struct ProjectDocument: Codable, Identifiable {
    var schemaVersion: String
    var projectMeta: ProjectMeta
    var assets: [ProjectAsset]
    var screens: [ProjectScreen]

    var id: String { projectMeta.id }

    static func new(name: String, bundleID: String) -> ProjectDocument {
        let label = CanvasElement(
            id: "lbl_welcome", type: "Heading", zIndex: 1, locked: false, visible: true,
            frame: ElementFrame(x: 24, y: 82, width: 342, height: 58, widthMode: "fixed", heightMode: "fixed"),
            style: [
                "text": .string("مرحباً بك في AppCraft Studio"),
                "fontSize": .number(23),
                "fontWeight": .string("bold"),
                "textColor": .string("#F8FAFC"),
                "textAlign": .string("center"),
                "backgroundColor": .string("#00000000"),
                "cornerRadius": .number(0)
            ]
        )
        let button = CanvasElement(
            id: "btn_action_primary", type: "Button", zIndex: 2, locked: false, visible: true,
            frame: ElementFrame(x: 45, y: 205, width: 300, height: 58, widthMode: "fixed", heightMode: "fixed"),
            style: [
                "text": .string("اضغط هنا للتجربة"),
                "fontSize": .number(18),
                "fontWeight": .string("bold"),
                "textColor": .string("#FFFFFF"),
                "backgroundColor": .string("#2F80ED"),
                "cornerRadius": .number(16)
            ]
        )
        let setLabel = BlockNode(
            opcode: "ui_set_text", category: "ui",
            inputs: [
                "ELEMENT_ID": .string("lbl_welcome"),
                "TEXT": .object([
                    "opcode": .string("op_join_text"),
                    "inputs": .object([
                        "A": .string("عدد الضغطات: "),
                        "B": .object(["opcode": .string("var_get"), "inputs": .object(["VAR_NAME": .string("العداد")])])
                    ])
                ])
            ]
        )
        let changeCount = BlockNode(opcode: "var_change_by", category: "variables", inputs: ["VAR_NAME": .string("العداد"), "DELTA": .number(1)], next: setLabel)
        let clickEvent = BlockNode(opcode: "event_on_click", category: "events", inputs: ["ELEMENT_ID": .string("btn_action_primary")], next: changeCount)
        let screen = ProjectScreen(
            id: "screen_home", name: "الرئيسية", isInitial: true, layoutMode: "hybrid",
            backgroundColor: "#0F172A", statusBarStyle: "light",
            elements: [label, button],
            variables: [ProjectVariable(id: "var_counter", name: "العداد", type: "number", initialValue: .number(0))],
            blocks: [clickEvent]
        )
        return ProjectDocument(
            schemaVersion: "2.0.0",
            projectMeta: ProjectMeta(
                id: "proj_\(UUID().uuidString.prefix(8).lowercased())", name: name,
                bundleId: bundleID, versionName: "1.0.0", versionCode: 1,
                direction: "rtl", theme: "dark", referenceViewport: Viewport(width: 390, height: 844),
                iconAssetId: nil, permissions: ["INTERNET"]
            ),
            assets: [], screens: [screen]
        )
    }
}

extension Dictionary where Key == String, Value == JSONValue {
    func text(_ key: String, default fallback: String = "") -> String { self[key]?.stringValue ?? fallback }
    func number(_ key: String, default fallback: Double = 0) -> Double { self[key]?.numberValue ?? fallback }
}

extension ProjectScreen {
    func element(id: String) -> CanvasElement? { elements.first(where: { $0.id == id }) }
}
