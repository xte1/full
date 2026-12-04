import SwiftUI
import UniformTypeIdentifiers

struct DashboardView: View {
    @EnvironmentObject private var store: ProjectStore
    @State private var showingCreate = false
    @State private var showingImporter = false
    @State private var projectName = "تطبيقي الجديد"
    @State private var exportURL: URL?

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 10) {
                        Image(systemName: "hammer.fill")
                            .font(.system(size: 26, weight: .bold))
                            .foregroundStyle(AppColors.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("AppCraft Studio").font(.title2.bold())
                            Text("بيئة بناء التطبيقات من هاتفك").font(.caption).foregroundStyle(AppColors.muted)
                        }
                        Spacer()
                    }
                    .padding(18)
                    .background(AppColors.surface, in: RoundedRectangle(cornerRadius: 18))

                    HStack(spacing: 10) {
                        Button { showingCreate = true } label: {
                            Label("مشروع جديد", systemImage: "plus")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 15)
                        }
                        .buttonStyle(.borderedProminent)
                        Button { showingImporter = true } label: {
                            Label("استيراد", systemImage: "arrow.down.doc")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 15)
                        }
                        .buttonStyle(.bordered)
                    }

                    HStack {
                        Text("مشاريعي").font(.headline)
                        Spacer()
                        Text("\(store.projects.count) مشروع").font(.caption).foregroundStyle(AppColors.muted)
                    }

                    if store.projects.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "square.stack.3d.up").font(.system(size: 36)).foregroundStyle(AppColors.muted)
                            Text("لا توجد مشاريع بعد").font(.headline)
                            Text("أنشئ مشروعاً جديداً أو استورد ملف JSON أو ZIP").font(.caption).foregroundStyle(AppColors.muted)
                            Button("إنشاء أول مشروع") { showingCreate = true }.buttonStyle(.borderedProminent)
                        }
                        .frame(maxWidth: .infinity).padding(.top, 30)
                    } else {
                        LazyVStack(spacing: 12) {
                            ForEach(store.projects) { project in
                                ProjectCard(project: project) {
                                    store.openProject(project)
                                } onExport: {
                                    do { exportURL = try ProjectArchive.export(project: project) }
                                    catch { store.statusMessage = error.localizedDescription }
                                } onDelete: {
                                    store.deleteProject(project)
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("الأدوات المتوفرة").font(.headline)
                        FeatureLine(icon: "hand.draw", title: "محرر Canvas", detail: "تحديد العناصر وتحريكها وتغيير الحجم")
                        FeatureLine(icon: "square.stack.3d.up", title: "نظام البلوكات", detail: "أحداث ومتغيرات وتعديل النصوص")
                        FeatureLine(icon: "play.rectangle", title: "المعاينة", detail: "اختبار التفاعلات داخل المشروع")
                        FeatureLine(icon: "archivebox", title: "ملفات المشروع", detail: "استيراد وتصدير JSON وZIP")
                        FeatureLine(icon: "shippingbox", title: "بناء IPA وAPK", detail: "إرسال المشروع إلى GitHub Actions")
                    }
                    .padding(16)
                    .background(AppColors.surface, in: RoundedRectangle(cornerRadius: 18))
                }
                .padding(16)
            }
        }
        .background(AppColors.background)
        .alert("مشروع جديد", isPresented: $showingCreate) {
            TextField("اسم المشروع", text: $projectName)
            Button("إنشاء") { store.createProject(name: projectName) }
            Button("إلغاء", role: .cancel) { }
        } message: {
            Text("سيتم إنشاء مشروع JSON قابل للتعديل والتصدير")
        }
        .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.json, .zip], allowsMultipleSelection: false) { result in
            do {
                let url = try result.get().first
                if let url { try store.importProject(from: url) }
            } catch { store.statusMessage = error.localizedDescription }
        }
        .sheet(item: Binding(get: { exportURL.map(ExportURL.init(url:)) }, set: { exportURL = $0?.url })) { item in
            ExportShareSheet(url: item.url)
                .presentationDetents([.medium])
        }
    }

    private var header: some View {
        HStack {
            Image(systemName: "hammer.circle.fill").font(.title).foregroundStyle(AppColors.accent)
            Text("استوديو التطبيقات").font(.headline)
            Spacer()
            Button { showingImporter = true } label: { Image(systemName: "square.and.arrow.down") }
                .buttonStyle(.bordered)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(AppColors.surface)
    }
}

private struct ExportURL: Identifiable {
    let id = UUID()
    let url: URL
}

private struct ExportShareSheet: View {
    let url: URL
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "checkmark.circle.fill").font(.largeTitle).foregroundStyle(.green)
            Text("ملف المشروع جاهز")
            ShareLink(item: url) { Label("حفظ أو مشاركة ZIP", systemImage: "square.and.arrow.up") }
                .buttonStyle(.borderedProminent)
            Text(url.lastPathComponent).font(.caption).foregroundStyle(AppColors.muted)
        }.padding(24)
    }
}

private struct ProjectCard: View {
    let project: ProjectDocument
    let onOpen: () -> Void
    let onExport: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 12).fill(AppColors.elevated).frame(width: 48, height: 48)
                .overlay(Image(systemName: "app.fill").font(.title2).foregroundStyle(AppColors.accent))
            VStack(alignment: .leading, spacing: 4) {
                Text(project.projectMeta.name).font(.headline)
                Text(project.projectMeta.bundleId).font(.caption2.monospaced()).foregroundStyle(AppColors.muted)
                Text("\(project.screens.count) شاشة · \(project.screens.reduce(0) { $0 + $1.elements.count }) عنصر")
                    .font(.caption2).foregroundStyle(AppColors.muted)
            }
            Spacer(minLength: 0)
            Button(action: onOpen) { Image(systemName: "arrow.up.left") }
                .buttonStyle(.borderedProminent)
            Menu {
                Button(action: onExport) { Label("تصدير ZIP", systemImage: "archivebox") }
                Button(role: .destructive, action: onDelete) { Label("حذف المشروع", systemImage: "trash") }
            } label: { Image(systemName: "ellipsis") }
                .buttonStyle(.bordered)
        }
        .padding(12)
        .background(AppColors.surface, in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct FeatureLine: View {
    let icon: String
    let title: String
    let detail: String
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(AppColors.accent).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(AppColors.muted)
            }
            Spacer()
        }
    }
}
