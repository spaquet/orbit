import SwiftUI

extension View {
    /// The main filled action of a screen.
    func primaryAction() -> some View {
        buttonStyle(.glassProminent)
            .tint(Color(.cobalt))
            .controlSize(.large)
            .buttonSizing(.flexible)
            .fontWeight(.semibold)
    }

    /// An action of lower priority beside or below the main one.
    func secondaryAction() -> some View {
        buttonStyle(.glass)
            .tint(.accentColor)
            .controlSize(.large)
            .buttonSizing(.flexible)
            .fontWeight(.semibold)
    }

    /// Shows brief confirmations, such as "Request sent".
    func toast() -> some View {
        modifier(ToastModifier())
    }

    /// Standard close button for sheets without a decision.
    func closeButton() -> some View {
        modifier(CloseButton())
    }

    /// Asks before a destructive or lasting action.
    func confirmation(
        _ title: LocalizedStringKey, isPresented: Binding<Bool>, role: ButtonRole? = .destructive,
        message: LocalizedStringKey, action: @escaping () -> Void
    ) -> some View {
        alert(title, isPresented: isPresented) {
            Button(title, role: role, action: action)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(message)
        }
    }

    /// Marks a sheet that hides the conversation below it. Messages that arrive meanwhile stay unread.
    ///
    /// - Important: Privacy. Add this beside every `sheet` presented from a chat. Without it, an ephemeral message could be
    ///   consumed below the sheet before anyone saw it.
    /// - Parameter isCovered: Whether the sheet is visible now.
    func coversChat(_ isCovered: Bool) -> some View {
        modifier(ChatCover(isCovered: isCovered))
    }

    /// Form background matching the design palette.
    func orbitForm() -> some View {
        scrollContentBackground(.hidden).background(Color(.mist))
    }
}

/// The system switch in Orbit's blue. Switches don't follow the accent color of the asset catalog.
struct OrbitToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Toggle(configuration).toggleStyle(.switch).tint(Color(.cobalt))
    }
}

private struct ChatCover: ViewModifier {
    let isCovered: Bool
    @Environment(Router.self) private var router
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onChange(of: isCovered, initial: true) { _, isCovered in
                if isCovered { router.covers.insert(id) } else { uncover() }
            }
            .onDisappear(perform: uncover)
    }

    private func uncover() {
        if router.covers.contains(id) { router.covers.remove(id) }
    }
}

private struct CloseButton: ViewModifier {
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() } }
        }
    }
}

private struct ToastModifier: ViewModifier {
    @Environment(OrbitModel.self) private var model

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let toast = model.toast {
                Text(toast)
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 20)
                    .padding(.vertical, 13)
                    .glassEffect()
                    .padding(.horizontal)
                    .padding(.bottom, 90)
                    .transition(.opacity)
                    .allowsHitTesting(false)
                    .task(id: toast) {
                        AccessibilityNotification.Announcement(toast).post()
                        guard (try? await Task.sleep(for: .seconds(2.3))) != nil else { return }
                        model.toast = nil
                    }
            }
        }
        .animation(.default, value: model.toast)
    }
}

/// The soft blue and mint glow behind profiles and setup artwork.
struct Aura: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(.wash), Color(.wash).opacity(0)], startPoint: .top, endPoint: .bottom)
            EllipticalGradient(colors: [Color(.sky), .clear], center: UnitPoint(x: 0.3, y: 0.25), endRadiusFraction: 0.65)
            EllipticalGradient(colors: [Color(.glow), .clear], center: UnitPoint(x: 0.68, y: 0.38), endRadiusFraction: 0.55)
        }
        .accessibilityHidden(true)
    }
}
