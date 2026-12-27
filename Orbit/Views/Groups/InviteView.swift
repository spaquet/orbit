import CoreImage.CIFilterBuiltins
import SwiftUI

/// Shows a short-lived, single-use code to someone standing next to the admin.
struct InviteView: View {
    let id: GroupID
    @Environment(OrbitModel.self) private var model
    @Environment(Account.self) private var account
    @Environment(\.dismiss) private var dismiss
    @State private var code: Image?
    @State private var hasJoined = false

    var body: some View {
        NavigationStack {
            CardForm {
                if let group = account.state.groups[id] { Section { GroupHeader(summary: group.summary) } }
                Section {
                    Group {
                        if hasJoined {
                            ContentUnavailableView("They’ve joined", systemImage: "checkmark.circle")
                        } else if model.isVisible, let code {
                            code.interpolation(.none).resizable().scaledToFit()
                                .padding(16)
                                .frame(maxWidth: 260)
                                // !!!: Workaround. Keep white in the dark appearance too. Many scanners fail on light codes over dark.
                                .background(.white, in: .rect(cornerRadius: 20))
                                .accessibilityLabel("Invitation code")
                        } else {
                            ContentUnavailableView("Turn on sharing and Bluetooth to invite people.", systemImage: "eye.slash")
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                } footer: {
                    Text("Keep both phones together. The code works once, only over a direct Bluetooth link, and renews every two minutes.")
                }
                if hasJoined { Section { Button("Invite someone else") { hasJoined = false } } }
            }
            .orbitForm()
            .navigationTitle("Invite in person")
            .navigationBarTitleDisplayMode(.inline)
            .closeButton()
        }
        .task(id: [hasJoined, model.isVisible]) {
            while !hasJoined, model.isVisible, !Task.isCancelled {
                code = account.makeInvitation(for: id).flatMap { Self.image($0.code) }
                // Renews early, so the code on screen never expires while someone scans it.
                try? await Task.sleep(for: .seconds(Invitation.lifetime - 5))
            }
        }
        .onChange(of: account.invitation == nil) { _, isGone in
            if isGone, code != nil, account.live.isEmpty == false { hasJoined = true }
        }
        .onDisappear { account.invitation = nil }
    }

    private static func image(_ text: String) -> Image? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage, let image = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return Image(decorative: image, scale: 1)
    }
}
