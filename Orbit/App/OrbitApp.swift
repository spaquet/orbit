import SwiftUI

@main
struct OrbitApp: App {
    @State private var model: OrbitModel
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
    }
}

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

struct MainView: View {
    @Environment(OrbitModel.self) private var model

    var body: some View {
        ContentUnavailableView(
            "Welcome, \(model.selected?.card.name ?? "")", systemImage: "person.2",
            description: Text("People nearby will appear here."))
    }
}
