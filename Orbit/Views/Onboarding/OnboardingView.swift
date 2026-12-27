import SwiftUI

/// Three-step setup. State lives here, so folding or resizing never loses progress.
struct OnboardingView: View {
    @Environment(OrbitModel.self) private var model
    @State private var step = Step.welcome
    @State private var draft = ProfileDraft()
    @State private var sharesNow = false
    @State private var failure: String?

    private enum Step: Int, CaseIterable {
        case welcome, permissions, profile
    }

    var body: some View {
        GeometryReader { space in
            let isWide = space.size.width >= 700 && space.size.width > space.size.height
            let isTall = space.size.width >= 600 && !isWide
            let layout = isWide ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 12))
            layout {
                if isWide || isTall || step == .welcome {
                    visual
                        .clipShape(.rect(cornerRadius: 29))
                        .frame(width: isWide ? space.size.width * 0.44 : nil,
                               height: isWide ? nil : isTall ? space.size.height * 0.42 : min((space.size.width - 48) / OrbitArt.aspectRatio, space.size.height * 0.3))
                        .padding(.horizontal, isWide ? 0 : 24)
                }
                VStack(spacing: 0) {
                    header
                    content(showsPreview: !isWide && !isTall).frame(maxHeight: .infinity)
                    action
                }
                .frame(maxWidth: isWide ? .infinity : 640)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(isWide ? 16 : 0)
        }
        .background(Color(.mist).ignoresSafeArea())
        .animation(.default, value: step)
        .alert("Setup couldn’t finish", isPresented: Binding { failure != nil } set: { if !$0 { failure = nil } }) {} message: {
            Text(failure ?? "")
        }
    }

    // MARK: Frame

    private var header: some View {
        HStack(spacing: 14) {
            if let previous = Step(rawValue: step.rawValue - 1) {
                Button("Previous step", systemImage: "chevron.left") { step = previous }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
            }
            HStack(spacing: 5) {
                ForEach(Step.allCases, id: \.self) { item in
                    Capsule().fill(item.rawValue <= step.rawValue ? Color.accentColor : Color(.pebble)).frame(height: 5)
                }
            }
            Text("\(step.rawValue + 1) of \(Step.allCases.count)")
                .font(.footnote.monospacedDigit())
                .foregroundStyle(Color(.slate))
        }
        .frame(minHeight: 46)
        .padding(.horizontal, 26)
        .padding(.vertical, 6)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var visual: some View {
        switch step {
        case .welcome: OrbitArt()
        case .permissions: PermissionArt()
        case .profile: ProfilePreview(name: draft.name, bio: draft.bio, photo: draft.photo).background(Color(.wash))
        }
    }

    @ViewBuilder
    private func content(showsPreview: Bool) -> some View {
        switch step {
        case .welcome: welcome
        case .permissions: permissions
        case .profile: profile(showsPreview: showsPreview)
        }
    }

    @ViewBuilder
    private var action: some View {
        Group {
            switch step {
            case .welcome:
                next("Get started") { step = .permissions }
            case .permissions where model.radio.status == .notAsked:
                next("Review Bluetooth") { model.radio.activate() }
            case .permissions where model.notifier.access == .notAsked:
                next("Review notifications") { Task { await model.notifier.request() } }
            case .permissions:
                next(model.radio.status == .denied ? "Continue offline" : "Continue") { step = .profile }
            case .profile:
                next("Finish setup", action: finish).disabled(!draft.isValid)
            }
        }
        .primaryAction()
        .padding(.horizontal, 28)
        .padding(.vertical, 12)
    }

    private func next(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Text(title)
                Image(systemName: "arrow.forward").accessibilityHidden(true)
            }
        }
    }

    // MARK: Steps

    private var welcome: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Welcome to Orbit").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                Text("Meet people nearby and chat over Bluetooth, even without internet.").foregroundStyle(Color(.slate))
                feature("dot.radiowaves.left.and.right", "Reach beyond one connection",
                        "Nearby phones automatically pass along live messages.")
                feature("eye.slash", "Choose when to be seen",
                        "Keep your profile hidden until you’re ready to share it.")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 28)
            .padding(.vertical, 12)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func feature(_ symbol: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 15) {
            Image(systemName: symbol).font(.title2).foregroundStyle(.tint).frame(width: 34).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).fontWeight(.semibold)
                Text(detail).font(.subheadline).foregroundStyle(Color(.slate))
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var permissions: some View {
        CardForm {
            Section {
                PermissionRow(
                    symbol: "antenna.radiowaves.left.and.right", title: "Bluetooth",
                    reason: "Required to find people and send messages.", status: bluetoothStatus) { model.radio.activate() }
                PermissionRow(
                    symbol: "bell", title: "Notifications",
                    reason: "Optional alerts without names or message previews.", status: notificationStatus) {
                        Task { await model.notifier.request() }
                    }
            } header: {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Stay connected").font(.largeTitle.bold()).foregroundStyle(Color.primary).accessibilityAddTraits(.isHeader)
                    Text("Review each permission. You can change your mind later in Settings.").font(.body).foregroundStyle(Color(.slate))
                }
                .textCase(nil)
                .padding(.bottom, 12)
            } footer: {
                if model.radio.status == .denied {
                    Text("Bluetooth access is off. You can finish setup, but discovery and chat will be unavailable until you allow it in Settings.")
                } else if model.radio.status == .off {
                    Text("Bluetooth is turned off on this device. Turn it on to find people and chat.")
                }
            }
        }
        .orbitForm()
        .onScenePhaseActive { Task { await model.notifier.refresh() } }
    }

    private var bluetoothStatus: PermissionRow.Status {
        switch model.radio.status {
        case .notAsked: .review
        case .denied: .off
        default: .allowed
        }
    }

    private var notificationStatus: PermissionRow.Status {
        switch model.notifier.access {
        case .notAsked: .review
        case .denied: .off
        case .allowed: .allowed
        }
    }

    private func profile(showsPreview: Bool) -> some View {
        CardForm {
            // !!!: Workaround. An empty section is how a `Form` shows a large title that scrolls with its fields.
            Section {} header: {
                Text("Create your profile").font(.largeTitle.bold()).foregroundStyle(Color.primary).textCase(nil)
                    .accessibilityAddTraits(.isHeader)
            }
            ProfileFields(draft: $draft, isCompact: true)
            if showsPreview { PreviewSection(draft: draft) }
            Section {
                if model.radio.status == .on {
                    Toggle("Share this profile now", isOn: $sharesNow)
                }
            } footer: {
                Text(model.radio.status == .on
                    ? "When on, people nearby can see your photo, name and bio."
                    : "Sharing is off until you enable Bluetooth.")
            }
        }
        .orbitForm()
        .scrollDismissesKeyboard(.interactively)
    }

    private func finish() {
        do {
            try model.createProfile(draft, sharing: sharesNow)
            model.lock.unlockAfterSetup()
            model.toast = model.isSharing
                ? String(localized: "Your profile is visible nearby")
                : String(localized: "Profile created · Sharing is off")
        } catch {
            failure = String(localized: "Your profile couldn’t be saved on this device. Try again.")
        }
    }
}

private struct PermissionRow: View {
    enum Status {
        case review, allowed, off
    }

    let symbol: String
    let title: LocalizedStringKey
    let reason: LocalizedStringKey
    let status: Status
    let request: () -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button {
            if status == .review { request() } else { openURL(URL(string: UIApplication.openSettingsURLString)!) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.title2).foregroundStyle(.tint).frame(width: 34)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).fontWeight(.semibold)
                    Text(reason).font(.subheadline).foregroundStyle(Color(.slate))
                }
                Spacer()
                Text(label).font(.subheadline.weight(.semibold))
                    .foregroundStyle(status == .allowed ? Color(.liveTeal) : .accentColor)
            }
            .padding(.vertical, 6)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint(status == .review ? "Shows the system prompt" : "Opens Settings")
    }

    private var label: LocalizedStringKey {
        switch status {
        case .review: "Review"
        case .allowed: "Allowed"
        case .off: "Off"
        }
    }
}

private struct PermissionArt: View {
    var body: some View {
        ZStack {
            Aura().background(Color(.wash))
            Image(systemName: "antenna.radiowaves.left.and.right")
                .font(.system(size: 56))
                .foregroundStyle(.white)
                .padding(32)
                .background(Color(.cobalt), in: .circle)
                .background { Circle().fill(Color(.cobalt).opacity(0.16)).padding(-18) }
                .background { Circle().fill(Color(.cobalt).opacity(0.08)).padding(-38) }
        }
        .accessibilityHidden(true)
    }
}

extension View {
    /// Runs when the scene becomes active again, such as after visiting Settings.
    func onScenePhaseActive(_ action: @escaping () -> Void) -> some View {
        modifier(ActivePhase(action: action))
    }
}

private struct ActivePhase: ViewModifier {
    @Environment(\.scenePhase) private var phase
    let action: () -> Void

    func body(content: Content) -> some View {
        content.onChange(of: phase) { _, phase in
            if phase == .active { action() }
        }
    }
}

#Preview {
    OnboardingView().environment(OrbitModel())
}
