import SwiftUI

struct FilesView: View {
    @EnvironmentObject private var store: ProjectStore
    @State private var selectedFile = "project.json"
    @State private var exportURL: URL?
    @State private var jsonText = ""

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("مستعرض الملفات").font(.headline)
                Spacer()
                Menu {
                    Button { selectedFile = "project.json"; refreshContent() } label: { Label("project.json", systemImage: "curlybraces") }
                    Button { selectedFile = "Generated Code"; refreshContent() } label: { Label("Generated Code", systemImage: "chevron.left.forwardslash.chevron.right") }
                } label: { Label(selectedFile, systemImage: "doc.text") }.buttonStyle(.bordered)
            }
            HStack(spacing: 8) {
                Button { do { exportURL = try store.exportProject() } catch { store.statusMessage = error.localizedDescription } } label: {
                    Label("تصدير ZIP", systemImage: "archivebox")
                }.buttonStyle(.borderedProminent)
                ShareLink(item: exportURL ?? URL(fileURLWithPath: NSTemporaryDirectory())) {
                    Label("مشاركة الملف", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.bordered)
                .disabled(exportURL == nil)
            }
            TextEditor(text: $jsonText)
                .font(.system(size: 12, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(AppColors.surface, in: RoundedRectangle(cornerRadius: 14))
                .textSelection(.enabled)
            Text("هذا العرض للقراءة. تعديلات المشروع تتم من محرر التصميم والبلوكات وتحفظ تلقائياً.")
                .font(.caption).foregroundStyle(AppColors.muted).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .onAppear(perform: refreshContent)
        .onChange(of: selectedFile) { _ in refreshContent() }
    }

    private func refreshContent() {
        guard let project = store.activeProject else { jsonText = ""; return }
        if selectedFile == "project.json" {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            if let data = try? encoder.encode(project) { jsonText = String(data: data, encoding: .utf8) ?? "" }
        } else {
            jsonText = CodeGenerator.projectSummary(project)
        }
    }
}
