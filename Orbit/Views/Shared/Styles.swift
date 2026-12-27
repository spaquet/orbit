import SwiftUI

extension View {
    /// The main filled action of a screen.
    func primaryAction() -> some View {
        labelStyle(ActionLabelStyle())
            .buttonStyle(.glassProminent)
            .tint(Color(.cobalt))
            .controlSize(.large)
            .buttonSizing(.flexible)
            .fontWeight(.semibold)
    }

    /// An action of lower priority beside or below the main one.
    func secondaryAction() -> some View {
        labelStyle(ActionLabelStyle())
            .buttonStyle(.glass)
            .tint(.accentColor)
            .controlSize(.large)
            .buttonSizing(.flexible)
            .fontWeight(.semibold)
    }

    /// A full-width action on the screen's background, softer than ``primaryAction()``.
    func softAction() -> some View {
        labelStyle(ActionLabelStyle())
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .tint(Color(.wash))
            .foregroundStyle(Color.accentColor)
            .controlSize(.large)
            .buttonSizing(.flexible)
            .fontWeight(.semibold)
    }

    /// Removes the card behind a form row, for buttons and text that stand on the screen's background.
    func bareRow() -> some View {
        frame(maxWidth: .infinity)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }

    /// Marks the row whose content is open beside the list. Dark blue, the system's choice, would hide secondary text.
    func selectableRow(_ isSelected: Bool) -> some View {
        environment(\.backgroundProminence, .standard)
            .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
            .listRowBackground(isSelected ? Color(.wash) : Color(.cloud))
    }

    /// Explanatory text above a card, quieter than ``SectionHeading``.
    func headerNote() -> some View {
        font(.subheadline).foregroundStyle(Color(.slate)).textCase(nil)
    }

    /// The light ring and shadow around a large portrait.
    func portraitRing() -> some View {
        padding(5)
            .background(Color(.edge), in: .circle)
            .shadow(color: .black.opacity(0.12), radius: 11, y: 7)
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

    /// Background, spacing and switches of every form and list.
    ///
    /// - Important: Workaround. Keep the switch style here as well as on the root view. Sheets don't inherit it, and their
    ///   switches would turn green.
    /// - Parameter backdrop: Decoration at the top, between the background and the content.
    func orbitForm(backdrop: some View = EmptyView()) -> some View {
        scrollContentBackground(.hidden)
            .background(alignment: .top) { backdrop.ignoresSafeArea() }
            .background(Color(.mist))
            .contentMargins(.top, 8, for: .scrollContent)
            .listSectionSpacing(.compact)
            .toggleStyle(OrbitToggleStyle())
    }

    /// A short sheet on the opaque background of the design. The system's glass would tint form rows gray.
    func compactSheet() -> some View {
        presentationDetents([.medium, .large]).presentationBackground(Color(.mist))
    }
}

/// A form whose rows use the card color of the design. The system's rows are gray in the dark appearance and in sidebars.
struct CardForm<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        // A row's own background, such as the one of ``SwiftUICore/View/bareRow()``, wins over this one.
        Form { Group { content }.listRowBackground(Color(.cloud)) }
    }
}

/// A selectable list with the same rows as ``CardForm``.
struct CardList<Selection: Hashable, Content: View>: View {
    @Binding var selection: Selection?
    @ViewBuilder let content: Content

    var body: some View {
        List(selection: $selection) { Group { content }.listRowBackground(Color(.cloud)) }
    }
}

/// Icon and title close together in the button's own color.
///
/// - Important: Workaround. Inside a list, the system style colors the icon with the accent color, which makes it invisible on a
///   filled button.
private struct ActionLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.icon
            configuration.title
        }
    }
}

/// A bold heading above a card.
struct SectionHeading: View {
    let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
        // `Color.primary`, because `.primary` stays gray inside a section header.
        Text(title).font(.title3.bold()).foregroundStyle(Color.primary).textCase(nil).accessibilityAddTraits(.isHeader)
    }
}

/// The label above a text field.
struct FieldLabel: View {
    let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
        Text(title).font(.subheadline).foregroundStyle(Color.primary).textCase(nil)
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

/// The soft blue and mint glow behind profiles and setup artwork, crossed by two orbits.
struct Aura: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(.wash), Color(.wash).opacity(0)], startPoint: .top, endPoint: .bottom)
            EllipticalGradient(colors: [Color(.sky), .clear], center: UnitPoint(x: 0.3, y: 0.25), endRadiusFraction: 0.65)
            EllipticalGradient(colors: [Color(.glow), .clear], center: UnitPoint(x: 0.68, y: 0.38), endRadiusFraction: 0.55)
        }
        .overlay {
            GeometryReader { space in
                orbit(space.size, width: 1.14, height: 0.41, angle: -22)
                orbit(space.size, width: 1.42, height: 0.6, angle: -30)
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }

    private func orbit(_ size: CGSize, width: CGFloat, height: CGFloat, angle: Double) -> some View {
        Ellipse().stroke(Color(.edge), lineWidth: 1.5)
            .frame(width: size.width * width, height: size.height * height)
            .rotationEffect(.degrees(angle))
            .position(x: size.width / 2, y: size.height / 2)
    }
}
