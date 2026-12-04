import SwiftUI

struct InspectorView: View {
    @EnvironmentObject private var store: ProjectStore

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("الخصائص").font(.headline)
                Spacer()
                if store.selectedElement != nil {
                    Button(role: .destructive) { store.deleteSelectedElement() } label: {
                        Label("حذف العنصر", systemImage: "trash").font(.caption)
                    }
                }
            }
            if let element = store.selectedElement {
                ElementInspector(element: element)
            } else {
                ScreenInspector()
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColors.surface, in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct ElementInspector: View {
    @EnvironmentObject private var store: ProjectStore
    let element: CanvasElement

    private func styleBinding(_ key: String, fallback: String) -> Binding<String> {
        Binding(
            get: { element.style.text(key, default: fallback) },
            set: { store.updateElementStyle(elementID: element.id, key: key, value: .string($0)) }
        )
    }

    private func numberBinding(_ key: String, fallback: Double) -> Binding<String> {
        Binding(
            get: {
                let value: Double
                switch key {
                case "x": value = element.frame.x
                case "y": value = element.frame.y
                case "width": value = element.frame.width
                default: value = element.frame.height
                }
                return value == floor(value) ? String(Int(value)) : String(value)
            },
            set: { if let value = Double($0) { store.updateElementGeometry(elementID: element.id, key: key, value: value) } }
        )
    }

    var body: some View {
        VStack(spacing: 9) {
            HStack {
                Text(element.type).font(.subheadline.weight(.semibold))
                Spacer()
                Text(element.id).font(.caption2.monospaced()).foregroundStyle(AppColors.muted).lineLimit(1)
            }
            TextField("النص", text: styleBinding("text", fallback: element.type))
                .textFieldStyle(.roundedBorder)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                InspectorNumberField(label: "X", value: numberBinding("x", fallback: 0))
                InspectorNumberField(label: "Y", value: numberBinding("y", fallback: 0))
                InspectorNumberField(label: "العرض", value: numberBinding("width", fallback: 100))
                InspectorNumberField(label: "الارتفاع", value: numberBinding("height", fallback: 50))
            }
            HStack(spacing: 8) {
                TextField("لون النص #FFFFFF", text: styleBinding("textColor", fallback: "#FFFFFF"))
                    .textFieldStyle(.roundedBorder).textInputAutocapitalization(.characters)
                TextField("لون الخلفية #2F80ED", text: styleBinding("backgroundColor", fallback: "#00000000"))
                    .textFieldStyle(.roundedBorder).textInputAutocapitalization(.characters)
            }
            HStack {
                Toggle("ظاهر", isOn: Binding(
                    get: { element.visible },
                    set: { value in
                        store.commit { project in
                            guard let si = project.screens.firstIndex(where: { $0.id == store.activeScreenID }),
                                  let ei = project.screens[si].elements.firstIndex(where: { $0.id == element.id }) else { return }
                            project.screens[si].elements[ei].visible = value
                        }
                    }
                ))
                Toggle("قفل", isOn: Binding(
                    get: { element.locked },
                    set: { value in
                        store.commit { project in
                            guard let si = project.screens.firstIndex(where: { $0.id == store.activeScreenID }),
                                  let ei = project.screens[si].elements.firstIndex(where: { $0.id == element.id }) else { return }
                            project.screens[si].elements[ei].locked = value
                        }
                    }
                ))
            }
            .font(.caption)
        }
    }
}

private struct InspectorNumberField: View {
    let label: String
    @Binding var value: String
    var body: some View {
        HStack(spacing: 5) {
            Text(label).font(.caption).foregroundStyle(AppColors.muted).frame(minWidth: 42)
            TextField("0", text: $value).keyboardType(.decimalPad).textFieldStyle(.roundedBorder)
        }
    }
}

private struct ScreenInspector: View {
    @EnvironmentObject private var store: ProjectStore
    @State private var background = "#0F172A"

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("خلفية الشاشة").font(.subheadline.weight(.semibold))
            Text("اختر عنصراً من إطار الهاتف لتعديل خصائصه، أو عدّل لون خلفية الشاشة.")
                .font(.caption).foregroundStyle(AppColors.muted)
            HStack {
                TextField("HEX", text: $background).textFieldStyle(.roundedBorder).textInputAutocapitalization(.characters)
                Button("تطبيق") { store.updateScreenBackground(background) }
                    .buttonStyle(.borderedProminent)
            }
            .onAppear { background = store.currentScreen?.backgroundColor ?? "#0F172A" }
        }
    }
}
