import SwiftUI

struct EditorView: View {
    @EnvironmentObject private var store: ProjectStore

    var body: some View {
        VStack(spacing: 0) {
            editorHeader
            screenBar
            tabBar
            Group {
                switch store.activeTab {
                case .design: designWorkspace
                case .blocks: BlocksView()
                case .preview: PreviewView()
                case .files: FilesView()
                case .export: ExportView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(AppColors.background)
    }

    private var editorHeader: some View {
        HStack(spacing: 10) {
            Button { store.closeProject() } label: { Image(systemName: "chevron.backward") }
                .buttonStyle(.bordered)
            VStack(alignment: .leading, spacing: 2) {
                Text(store.activeProject?.projectMeta.name ?? "AppCraft").font(.headline).lineLimit(1)
                Text(store.activeProject?.projectMeta.bundleId ?? "").font(.caption2.monospaced()).foregroundStyle(AppColors.muted).lineLimit(1)
            }
            Spacer(minLength: 2)
            Button { store.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                .buttonStyle(.bordered).disabled(store.activeProject == nil)
            Button { store.redo() } label: { Image(systemName: "arrow.uturn.forward") }
                .buttonStyle(.bordered).disabled(store.activeProject == nil)
            Menu {
                Button { store.activeTab = .export } label: { Label("إعدادات GitHub", systemImage: "gearshape") }
                Button { store.saveActiveProject(); store.statusMessage = "تم حفظ المشروع" } label: { Label("حفظ المشروع", systemImage: "checkmark") }
            } label: { Image(systemName: "ellipsis.circle") }
                .buttonStyle(.bordered)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(AppColors.surface)
    }

    private var screenBar: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(store.activeProject?.screens ?? [], id: \.id) { screen in
                    Button {
                        store.activeScreenID = screen.id
                        store.selectedElementID = nil
                        store.resetPreviewRuntime()
                    } label: {
                        if screen.id == store.activeScreenID {
                            Label(screen.name, systemImage: "checkmark")
                        } else { Text(screen.name) }
                    }
                }
            } label: {
                Label(store.currentScreen?.name ?? "الشاشة", systemImage: "rectangle.on.rectangle")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(AppColors.elevated, in: Capsule())
            }
            Spacer()
            Button { store.addScreen() } label: { Label("شاشة", systemImage: "plus") }
                .buttonStyle(.bordered)
            Button { store.saveActiveProject(); store.statusMessage = "تم حفظ التغييرات" } label: { Image(systemName: "checkmark") }
                .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
    }

    private var tabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(EditorTab.allCases) { tab in
                    Button { store.activeTab = tab } label: {
                        Text(tab.rawValue)
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 15).padding(.vertical, 9)
                            .foregroundStyle(store.activeTab == tab ? .white : AppColors.muted)
                            .background(store.activeTab == tab ? AppColors.accent : AppColors.elevated, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
        }
        .background(AppColors.surface.opacity(0.7))
    }

    private var designWorkspace: some View {
        VStack(spacing: 8) {
            WidgetQuickBar()
            CanvasView()
            InspectorView()
        }
        .padding(.horizontal, 10).padding(.top, 8).padding(.bottom, 6)
    }
}

struct WidgetQuickBar: View {
    @EnvironmentObject private var store: ProjectStore
    private struct WidgetOption: Identifiable {
        let title: String
        let icon: String
        var id: String { title }
    }
    private let widgets: [WidgetOption] = [
        WidgetOption(title: "Text", icon: "textformat"),
        WidgetOption(title: "Heading", icon: "textformat.size.larger"),
        WidgetOption(title: "Button", icon: "rectangle.and.hand.point.up.left"),
        WidgetOption(title: "TextField", icon: "character.cursor.ibeam"),
        WidgetOption(title: "Image", icon: "photo"),
        WidgetOption(title: "Toggle", icon: "switch.2"),
        WidgetOption(title: "Slider", icon: "slider.horizontal.3"),
        WidgetOption(title: "Divider", icon: "rectangle.split.1x2")
    ]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(widgets) { widget in
                    Button { store.addElement(type: widget.title) } label: {
                        VStack(spacing: 4) {
                            Image(systemName: widget.icon).font(.system(size: 17))
                            Text(widget.title).font(.caption2)
                        }
                        .foregroundStyle(.white)
                        .frame(width: 65, height: 54)
                        .background(AppColors.elevated, in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(height: 58)
    }
}
