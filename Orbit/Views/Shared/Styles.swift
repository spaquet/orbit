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

    /// Form background matching the design palette.
    func orbitForm() -> some View {
        scrollContentBackground(.hidden).background(Color(.mist))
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
