import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: ProjectStore

    private var statusBinding: Binding<Bool> {
        Binding(
            get: { store.statusMessage != nil },
            set: { if !$0 { store.statusMessage = nil } }
        )
    }

    var body: some View {
        NavigationStack {
            Group {
                if store.activeProject == nil {
                    DashboardView()
                } else {
                    EditorView()
                }
            }
            .background(AppColors.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
        .alert("AppCraft Studio", isPresented: statusBinding) {
            Button("حسناً", role: .cancel) { store.statusMessage = nil }
        } message: {
            Text(store.statusMessage ?? "")
        }
    }
}
