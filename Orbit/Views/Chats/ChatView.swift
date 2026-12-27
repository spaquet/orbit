import SwiftUI

/// Messages with a composer below, shared by direct and group chats.
struct ChatView<Extra: View, Closing: View, Replacement: View>: View {
    let thread: UUID
    let isPublic: Bool
    /// The group whose authors can be acted on.
    var group: GroupID?
    let canSend: Bool
    let send: (String, Bool) -> Void
    let retry: (Message) -> Void
    /// Shown in place of the composer when sending is no longer possible.
    var isEnded = false
    /// Shown above the messages, such as a group's description.
    @ViewBuilder var extra: Extra
    /// Shown below the latest message, such as an action about the person.
    @ViewBuilder var closing: Closing
    @ViewBuilder var replacement: Replacement

    @Environment(OrbitModel.self) private var model
    @Environment(Account.self) private var account
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.openURL) private var openURL
    @State private var position = ScrollPosition(edge: .bottom)
    @State private var link: URL?

    var body: some View {
        GeometryReader { space in
            // On a half-open device, messages stay above the fold and the composer moves below it.
            // !!!: Workaround. Keep one `VStack` for every posture. Separate layouts would give the composer a new identity
            // on each fold and lose keyboard focus, scroll position and the visit of an ephemeral message.
            let fold = space.horizontalFold
            VStack(spacing: 0) {
                transcript.frame(height: fold?.minY)
                Group {
                    if isEnded { replacement } else { Composer(thread: thread, canSend: canSend, send: submit) }
                }
                .padding(.top, fold?.height ?? 0)
                .frame(maxHeight: fold == nil ? nil : .infinity, alignment: .top)
            }
        }
        .background(Color(.cloud).ignoresSafeArea())
        .toolbarVisibility(width == .compact ? .hidden : .automatic, for: .tabBar)
        .alert("Open link?", isPresented: Binding { link != nil } set: { if !$0 { link = nil } }, presenting: link) { url in
            Button("Open in browser") { openURL(url) }
            Button("Cancel", role: .cancel) {}
        } message: { url in
            Text("\(url.absoluteString)\n\nOpening it may use the internet and leave browser history.")
        }
    }

    /// A date such as "Today, 9:32 AM", in the person's language.
    private static func heading(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.doesRelativeDateFormatting = true
        return formatter.string(from: date)
    }

    private func submit(_ text: String, _ isEphemeral: Bool) {
        send(text, isEphemeral)
        position.scrollTo(edge: .bottom)
    }

    private var transcript: some View {
        let messages = account.conversation(thread).messages.filter { message in
            message.author.map { !account.isBlocked($0.id) } ?? true
        }
        let lastMine = messages.last { $0.isMine }?.id
        return ScrollView {
            LazyVStack(spacing: 10) {
                VStack(spacing: 6) {
                    Label(isPublic ? "Public group" : "End-to-end encrypted", systemImage: isPublic ? "lock.open" : "lock")
                    extra
                }
                .font(.footnote)
                .foregroundStyle(Color(.slate))
                .multilineTextAlignment(.center)
                .padding(.vertical, 8)
                ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
                    VStack(spacing: 10) {
                        if index == 0 || message.arrivedAt.timeIntervalSince(messages[index - 1].arrivedAt) > 1_800 {
                            Text(Self.heading(message.arrivedAt))
                                .font(.footnote)
                                .foregroundStyle(Color(.slate))
                                .padding(.top, 8)
                        }
                        MessageRow(
                            message: message, thread: thread, group: group,
                            showsDelivery: message.id == lastMine || message.delivery == .failed,
                            retry: canSend ? { retry(message) } : nil)
                    }
                }
                closing.padding(.top, 6)
                if messages.contains(where: \.isEphemeral) {
                    Label("Ephemeral messages disappear when you leave.", systemImage: "timer")
                        .font(.footnote)
                        .foregroundStyle(Color(.slate))
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 12)
        }
        .defaultScrollAnchor(.bottom)
        // Both anchors are needed. The first opens at the latest message, this one keeps a short chat at the top.
        .defaultScrollAnchor(.top, for: .alignment)
        .scrollPosition($position)
        // A line separates the header from the messages.
        .scrollEdgeEffectStyle(.hard, for: .top)
        .scrollDismissesKeyboard(.interactively)
        .environment(\.openURL, OpenURLAction { url in
            link = url
            return .handled
        })
    }
}

extension GeometryProxy {
    /// The band to keep clear while a horizontal fold divides this view.
    ///
    /// `nil` when the device is flat, the fold is vertical, or it runs too close to an edge to leave two usable parts.
    /// Always `nil` before iOS 27.1, which introduced the API.
    var horizontalFold: CGRect? {
        guard #available(iOS 27.1, *) else { return nil }
        return reservedRegions(kind: .division)
            .first { $0.isActive && $0.frame.width > $0.frame.height && $0.frame.minY > 120 && $0.frame.maxY < size.height - 80 }?.frame
    }
}

private struct MessageRow: View {
    let message: Message
    let thread: UUID
    let group: GroupID?
    let showsDelivery: Bool
    /// Nil while nobody can receive it.
    let retry: (() -> Void)?

    @Environment(OrbitModel.self) private var model
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router
    @Environment(\.scenePhase) private var phase
    @Environment(\.isSceneCaptured) private var isCaptured
    @State private var isOnScreen = false

    /// An ephemeral message counts as read only when a person can see it.
    private var isSeen: Bool {
        // !!!: Privacy. Every condition matters. Tabs, pushed profiles and sheets keep this row alive while they hide it, and
        // a message that arrives then must stay unread.
        isOnScreen && phase == .active && !isCaptured && !model.lock.isLocked && !router.isCovered
            && router.openThread(in: account) == thread
    }

    var body: some View {
        VStack(alignment: message.isMine ? .trailing : .leading, spacing: 4) {
            HStack(alignment: .bottom, spacing: 8) {
                if message.isMine {
                    Spacer(minLength: 48)
                } else if let author = message.author {
                    if let group {
                        MemberMenu(member: author, group: group) {
                            Avatar(photo: account.photo(of: author.id), size: 32).frame(minWidth: 44, minHeight: 44).contentShape(.rect)
                        }
                    } else {
                        Avatar(photo: account.photo(of: author.id), size: 30)
                    }
                }
                bubble
                if !message.isMine { Spacer(minLength: 48) }
            }
            if message.isMine, showsDelivery { delivery }
        }
        .onScrollVisibilityChange(threshold: 0.05) { isOnScreen = $0 }
        .onChange(of: isSeen, initial: true) { _, isSeen in
            if isSeen, message.isEphemeral, !message.isMine { account.conversation(thread).read(message.id) }
        }
    }

    private var bubble: some View {
        VStack(alignment: .leading, spacing: 4) {
            if group != nil, let author = message.author {
                Text(author.name).font(.caption.weight(.semibold)).foregroundStyle(.tint)
            }
            if message.isEphemeral {
                Label("Ephemeral", systemImage: "timer").font(.caption.weight(.semibold)).opacity(0.85)
            }
            Text(text).tint(message.isMine && !message.isEphemeral ? .white : .accentColor)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .foregroundStyle(message.isEphemeral ? Color.accentColor : message.isMine ? .white : .primary)
        .background(fill, in: shape)
        .overlay {
            if message.isEphemeral {
                shape.strokeBorder(Color.accentColor, style: .init(lineWidth: 1, dash: [4, 3]))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(message.isMine ? Text("You") : Text(message.author?.name ?? ""))
    }

    private var fill: Color {
        message.isEphemeral ? Color(.wash) : message.isMine ? Color(.cobalt) : Color(.pebble)
    }

    /// The corner beside the author is tighter, so a bubble points to its side.
    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: 20, bottomLeadingRadius: message.isMine ? 20 : 6,
            bottomTrailingRadius: message.isMine ? 6 : 20, topTrailingRadius: 20)
    }

    /// Links differ from other text by more than their color.
    private var text: AttributedString {
        var text = WebLinks.attributed(message.text)
        for run in text.runs where run.link != nil { text[run.range].underlineStyle = .single }
        return text
    }

    private var delivery: some View {
        HStack(spacing: 8) {
            switch message.delivery {
            case .sending: Text("Sending…")
            case .sent: Text("Sent")
            case .delivered: Text("Delivered")
            case .failed:
                Label("Not delivered", systemImage: "exclamationmark.circle").foregroundStyle(Color(.signal))
                if let retry { Button("Retry", action: retry).fontWeight(.semibold).foregroundStyle(Color.accentColor) }
            case nil: EmptyView()
            }
        }
        .font(.caption)
        .foregroundStyle(Color(.slate))
    }
}

private struct Composer: View {
    let thread: UUID
    let canSend: Bool
    let send: (String, Bool) -> Void
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router

    private var isEphemeral: Bool { router.lifetimes[thread] ?? account.profile.prefersEphemeral }
    private var text: String { router.drafts[thread] ?? "" }
    private var isEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Menu {
                Picker("Message lifetime", selection: Binding { isEphemeral } set: { router.lifetimes[thread] = $0 }) {
                    Label("Standard · Up to 90 days", systemImage: "calendar").tag(false)
                    Label("Ephemeral · View once", systemImage: "timer").tag(true)
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: isEphemeral ? "timer" : "calendar")
                    Text(isEphemeral ? "Ephemeral" : "Standard")
                    Image(systemName: "chevron.down").imageScale(.small)
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(isEphemeral ? Color.accentColor : Color(.slate))
                .frame(minHeight: 32)
                .contentShape(.rect)
            }
            .accessibilityLabel("Message lifetime")
            .accessibilityValue(isEphemeral ? "Ephemeral" : "Standard")
            if isEphemeral {
                Text("Unread messages expire 24 hours after sending. Screenshots are possible.")
                    .font(.caption)
                    .foregroundStyle(Color(.slate))
            }
            HStack(alignment: .bottom, spacing: 10) {
                TextField(canSend ? "Message" : "Unavailable offline", text: Binding { text } set: {
                    router.drafts[thread] = TextRules.limited($0, to: TextRules.message)
                }, axis: .vertical)
                .lineLimit(1...6)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))
                .accessibilityLabel("Message")
                Button("Send message", systemImage: "arrow.up") { submit() }
                    .labelStyle(.iconOnly)
                    .fontWeight(.bold)
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
                    .tint(Color(.cobalt))
                    .disabled(!canSend || isEmpty)
                    .keyboardShortcut(.return, modifiers: .command)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
    }

    private func submit() {
        guard canSend, !isEmpty else { return }
        send(text.trimmingCharacters(in: .whitespacesAndNewlines), isEphemeral)
        router.drafts[thread] = nil
        // The next message starts from the profile's default again.
        router.lifetimes[thread] = nil
    }
}
