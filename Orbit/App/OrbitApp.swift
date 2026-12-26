import SwiftUI

/// The app. Owns the model and the shield that covers every window.
@main
struct OrbitApp: App {
    @State private var model: OrbitModel
    @Environment(\.scenePhase) private var phase
    private let shield: PrivacyShield

    init() {
        let model = OrbitModel()
        _model = State(initialValue: model)
        shield = PrivacyShield(lock: model.lock) { !model.profiles.isEmpty }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .tint(.accentColor)
        }
        .onChange(of: phase) { _, phase in
            switch phase {
            case .background: model.enterBackground()
            case .active: model.enterForeground()
            default: break
            }
        }
    }
}

/// Chooses between setup, the main interface and an empty screen behind the lock.
struct RootView: View {
    @Environment(OrbitModel.self) private var model

    var body: some View {
        if model.profiles.isEmpty {
            OnboardingView()
        } else if model.lock.hasUnlocked {
            MainView().toast()
        } else {
            Color(.mist).ignoresSafeArea()
        }
    }
}
