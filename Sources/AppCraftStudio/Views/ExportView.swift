import SwiftUI

struct ExportView: View {
    @EnvironmentObject private var store: ProjectStore
    @AppStorage("github_owner") private var owner = ""
    @AppStorage("github_repository") private var repository = ""
    @AppStorage("github_branch") private var branch = "main"
    @State private var showingSettings = false
    @State private var isBuilding = false
    @State private var message = ""

    private var isConfigured: Bool {
        !owner.isEmpty && !repository.isEmpty && KeychainStore.readToken()?.isEmpty == false
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("مركز البناء والتصدير").font(.title3.bold())
                    Text("يرفع ملف project.json إلى مستودعك، ثم يشغّل بناء IPA وAPK على GitHub Actions.")
                        .font(.caption).foregroundStyle(AppColors.muted)
                }
                HStack(spacing: 10) {
                    BuildTargetCard(title: "iOS", file: ".ipa", icon: "apple.logo")
                    BuildTargetCard(title: "Android", file: ".apk", icon: "smartphone")
                }
                VStack(alignment: .leading, spacing: 8) {
                    Label("إعدادات GitHub", systemImage: "chevron.left.forwardslash.chevron.right").font(.headline)
                    Text(isConfigured ? "\(owner)/\(repository) · الفرع \(branch)" : "اربط المستودع ورمز الوصول أولاً")
                        .font(.caption).foregroundStyle(AppColors.muted)
                    Button { showingSettings = true } label: {
                        Label("إعداد المستودع والرمز", systemImage: "gearshape")
                            .frame(maxWidth: .infinity).padding(.vertical, 8)
                    }.buttonStyle(.bordered)
                }
                .padding(14).background(AppColors.surface, in: RoundedRectangle(cornerRadius: 16))

                Button(action: startBuild) {
                    HStack {
                        if isBuilding { ProgressView().tint(.white) }
                        else { Image(systemName: "hammer.fill") }
                        Text(isBuilding ? "جارٍ إرسال المشروع..." : "بناء IPA + APK")
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 15)
                }
                .buttonStyle(.borderedProminent)
                .disabled(isBuilding || !isConfigured || store.activeProject == nil)

                if !message.isEmpty {
                    Text(message).font(.caption).foregroundStyle(AppColors.muted)
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(AppColors.surface, in: RoundedRectangle(cornerRadius: 12))
                }
                if let url = store.lastBuildURL {
                    Link(destination: url) {
                        Label("فتح سجل البناء والملفات في GitHub", systemImage: "arrow.up.right.square")
                            .frame(maxWidth: .infinity).padding(.vertical, 12)
                    }
                    .buttonStyle(.bordered)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("صلاحيات الرمز المطلوبة").font(.headline)
                    Text("Fine-grained Personal Access Token للمستودع: Contents (Read and write) وActions (Read and write). لا تضع الرمز داخل ملفات المشروع؛ يُحفظ في Keychain.")
                        .font(.caption).foregroundStyle(AppColors.muted)
                }
                .padding(14).background(AppColors.surface, in: RoundedRectangle(cornerRadius: 16))
                Text("ملاحظة التوقيع: IPA الناتج افتراضياً غير موقع. للتثبيت العادي تحتاج شهادة توزيع وملف Provisioning Profile. APK الناتج Debug موقّع بمفتاح Debug للاختبار.")
                    .font(.caption).foregroundStyle(AppColors.muted)
            }
            .padding(14)
        }
        .sheet(isPresented: $showingSettings) { GitHubSettingsView() }
    }

    private func startBuild() {
        guard let project = store.activeProject, let token = KeychainStore.readToken(), !owner.isEmpty, !repository.isEmpty else {
            message = "أكمل إعدادات GitHub أولاً"; return
        }
        isBuilding = true
        message = "يتم رفع مخطط المشروع وتشغيل المهمة..."
        Task {
            do {
                let settings = GitHubBuildService.Settings(owner: owner, repository: repository, branch: branch, token: token)
                let url = try await GitHubBuildService.uploadProjectAndStartBuild(project: project, settings: settings)
                await MainActor.run {
                    store.lastBuildURL = url
                    message = "تم إرسال البناء. افتح سجل GitHub Actions لمتابعة IPA وAPK وتنزيلهما عند اكتمالهما."
                    isBuilding = false
                }
            } catch {
                await MainActor.run { message = error.localizedDescription; isBuilding = false }
            }
        }
    }
}

private struct BuildTargetCard: View {
    let title: String
    let file: String
    let icon: String
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Image(systemName: icon).font(.title2).foregroundStyle(AppColors.accent)
            Text(title).font(.headline)
            Text(file).font(.caption.monospaced()).foregroundStyle(AppColors.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(AppColors.surface, in: RoundedRectangle(cornerRadius: 14))
    }
}

struct GitHubSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("github_owner") private var owner = ""
    @AppStorage("github_repository") private var repository = ""
    @AppStorage("github_branch") private var branch = "main"
    @State private var token = KeychainStore.readToken() ?? ""
    @State private var errorMessage = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("المستودع") {
                    TextField("اسم المستخدم أو المؤسسة", text: $owner).textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("اسم المستودع", text: $repository).textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("الفرع", text: $branch).textInputAutocapitalization(.never).autocorrectionDisabled()
                }
                Section("Fine-grained Token") {
                    SecureField("GitHub Personal Access Token", text: $token)
                    Text("يلزم Contents: Read and write وActions: Read and write للمستودع المحدد.")
                        .font(.caption).foregroundStyle(AppColors.muted)
                }
                if !errorMessage.isEmpty { Text(errorMessage).foregroundStyle(.red) }
                Button("حفظ الإعدادات") {
                    do {
                        try KeychainStore.saveToken(token.trimmingCharacters(in: .whitespacesAndNewlines))
                        dismiss()
                    } catch { errorMessage = error.localizedDescription }
                }
                .disabled(owner.trimmingCharacters(in: .whitespaces).isEmpty || repository.trimmingCharacters(in: .whitespaces).isEmpty || token.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .navigationTitle("إعداد GitHub")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("إغلاق") { dismiss() } } }
        }
        .preferredColorScheme(.dark)
    }
}
