import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        @Bindable var session = model.session
        Group {
            if model.showOnboarding {
                OnboardingView(startPage: model.onboardingPage)
                    .transition(.opacity)
            } else {
                MainTabs()
            }
        }
        .animation(.default, value: model.showOnboarding)
        .fullScreenCover(isPresented: $session.showGoBack) {
            GoBackView()
                .environment(model)
        }
        .alert(session.alert?.title ?? "",
               isPresented: Binding(get: { session.alert != nil }, set: { if !$0 { session.alert = nil } }),
               presenting: session.alert) { alert in
            switch alert {
            case .microphoneDenied:
                Button("Open Settings") { model.openSettings() }
                Button("Cancel", role: .cancel) {}
            case .noModel:
                Button("Download") {
                    model.models.download()
                }
                Button("Not Now", role: .cancel) {}
            default:
                Button("OK", role: .cancel) {}
            }
        } message: { alert in
            Text(alert.message)
        }
    }
}

struct MainTabs: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let history = model.history
        TabView(selection: $model.tab) {
            Tab("Home", systemImage: "waveform", value: AppTab.home) {
                NavigationStack { HomeView() }
            }
            Tab("History", systemImage: "clock.arrow.circlepath", value: AppTab.history) {
                NavigationStack { HistoryView() }
            }
            Tab("Settings", systemImage: "gearshape", value: AppTab.settings) {
                NavigationStack { SettingsView() }
            }
        }
        .alert("History couldn't be saved",
               isPresented: Binding(get: { history.saveError != nil }, set: { if !$0 { history.saveError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(history.saveError ?? "")
        }
    }
}
