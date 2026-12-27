import AVFoundation
import SwiftUI
import Vision
import VisionKit

/// Lists groups offered nearby and scans in-person invitations.
struct JoinGroupView: View {
    @Environment(OrbitModel.self) private var model
    @Environment(Account.self) private var account
    @State private var path: [Step] = []
    @State private var problem: Problem?
    @State private var isOpening = false
    @Environment(\.openURL) private var openURL

    /// A screen after the list of nearby groups.
    enum Step: Hashable {
        case review(NearbyGroup)
        case scan
        case invitation(Invitation, admin: ProfileID, GroupSummary)
    }

    private enum Problem {
        case denied, noCamera, invalid, unreachable

        var title: LocalizedStringKey {
            switch self {
            case .denied: "Camera access is off"
            case .noCamera: "Camera unavailable"
            case .invalid: "This code isn’t valid"
            case .unreachable: "Couldn’t reach the admin"
            }
        }

        var detail: LocalizedStringKey {
            switch self {
            case .denied: "Allow camera access in Settings to scan an invitation."
            case .noCamera: "This device can’t scan codes right now. Ask an admin to turn on access requests instead."
            case .invalid: "Ask the admin to show a new invitation. Each code works once and for two minutes."
            case .unreachable: "Stay next to the admin with Bluetooth on, then scan a new code."
            }
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            CardForm {
                if !model.isVisible {
                    Section { Text("Turn on sharing and Bluetooth to find and join groups.").foregroundStyle(Color(.slate)) }
                } else {
                    Section {
                        let groups = account.joinableGroups
                        if groups.isEmpty { Text("Groups will appear when their members are nearby.").foregroundStyle(Color(.slate)) }
                        ForEach(groups) { group in
                            NavigationLink(value: Step.review(group)) { GroupRow(summary: group.summary, showsAbout: true) }
                                .onAppear { account.loadNearbyImage(group) }
                        }
                    } header: {
                        SectionHeading("Nearby")
                    }
                    Section {
                        Button("Scan invitation", systemImage: "qrcode.viewfinder", action: scan).softAction().bareRow()
                    } footer: {
                        Text("An admin can show an invitation to someone next to them.")
                    }
                }
            }
            .orbitForm()
            .navigationTitle("Join a group")
            .navigationBarTitleDisplayMode(.inline)
            .closeButton()
            .overlay { if isOpening { ProgressView("Contacting the admin…").padding(24).glassEffect(in: .rect(cornerRadius: 24)) } }
            .navigationDestination(for: Step.self) { step in
                switch step {
                case .review(let group): ReviewGroupView(summary: group.summary, joins: !group.summary.isPrivate) { await account.join(group) }
                case .scan:
                    CodeScanner(onScan: open)
                        .ignoresSafeArea()
                        .navigationTitle("Scan invitation")
                        .navigationBarTitleDisplayMode(.inline)
                case .invitation(let invitation, let admin, let summary):
                    ReviewGroupView(summary: summary, joins: true) { await account.accept(invitation, from: admin) }
                }
            }
            .alert(problem?.title ?? "", isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }, presenting: problem) { problem in
                if problem == .denied {
                    Button("Open Settings") { openURL(URL(string: UIApplication.openSettingsURLString)!) }
                }
                Button("OK", role: .cancel) {}
            } message: { problem in
                Text(problem.detail)
            }
        }
    }

    private func scan() {
        guard DataScannerViewController.isSupported else { return problem = .noCamera }
        Task {
            guard await AVCaptureDevice.requestAccess(for: .video) else { return problem = .denied }
            if DataScannerViewController.isAvailable { path.append(.scan) } else { problem = .noCamera }
        }
    }

    private func open(_ code: String) {
        guard !isOpening else { return }
        path = []
        guard let invitation = Invitation(code: code), invitation.isValid() else { return problem = .invalid }
        isOpening = true
        Task {
            let result = await account.open(invitation)
            isOpening = false
            guard let result else { return problem = .unreachable }
            path = [.invitation(invitation, admin: result.admin.id, result.summary)]
        }
    }
}

private struct ReviewGroupView: View {
    let summary: GroupSummary
    /// False when an admin has to approve first.
    let joins: Bool
    let action: () async -> Account.JoinResult
    @Environment(OrbitModel.self) private var model
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router
    @State private var isWorking = false

    var body: some View {
        CardForm {
            Section { GroupHeader(summary: summary) }
            Section {
                Button(action: join) {
                    HStack {
                        Text(joins ? "Join group" : "Request access")
                        if isWorking { ProgressView() }
                    }
                }
                .primaryAction()
                .disabled(isWorking)
                .bareRow()
            } header: {
                Text("Continue as \(account.profile.card.name)").headerNote().frame(maxWidth: .infinity)
            } footer: {
                Text(summary.isPrivate
                    ? (joins ? "Only members can read messages. They can see your name in the member list."
                        : "Only members can read messages. An admin must approve access.")
                    : "Anyone on the mesh can join and read messages.")
            }
        }
        .orbitForm()
        .navigationTitle(joins && summary.isPrivate ? "Confirm invitation" : "Group details")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func join() {
        isWorking = true
        let known = Set(account.state.groups.keys)
        Task {
            let result = await action()
            isWorking = false
            switch result {
            case .joined:
                if let id = account.state.groups.keys.first(where: { !known.contains($0) }) { router.open(.group(id)) }
            case .requested:
                router.sheet = nil
                model.toast = String(localized: "Request sent")
            case .unavailable:
                model.toast = String(localized: "The group is out of reach. Try again closer.")
                router.sheet = nil
            }
        }
    }
}

private struct CodeScanner: UIViewControllerRepresentable {
    let onScan: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])], isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        // !!!: Workaround. Start here, not in `makeUIViewController`. Scanning needs a view that is already part of a window.
        if !scanner.isScanning { try? scanner.startScanning() }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onScan: onScan) }

    final class Coordinator: DataScannerViewControllerDelegate {
        let onScan: (String) -> Void
        private var hasScanned = false

        init(onScan: @escaping (String) -> Void) { self.onScan = onScan }

        func dataScanner(_ scanner: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            for case .barcode(let code) in items {
                // !!!: Workaround. The scanner can report the same code again before it stops, which would spend a
                // single-use invitation twice.
                guard !hasScanned, let text = code.payloadStringValue else { continue }
                hasScanned = true
                scanner.stopScanning()
                onScan(text)
            }
        }
    }
}
