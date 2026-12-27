import SwiftUI

/// The current photo with a button to choose another, for profiles and groups.
struct PhotoField: View {
    @Binding var photo: Data?
    var fallback = Avatar.Fallback.person
    /// Places the button beside a smaller photo, where vertical space is short.
    var isCompact = false
    @State private var choosesPhoto = false

    var body: some View {
        let layout = isCompact ? AnyLayout(HStackLayout(spacing: 18)) : AnyLayout(VStackLayout(spacing: 12))
        layout {
            Avatar(photo: photo, size: isCompact ? 60 : 96, fallback: fallback).portraitRing()
            Button { choosesPhoto = true } label: {
                HStack(spacing: 8) {
                    Image(systemName: "photo").accessibilityHidden(true)
                    Text("Choose photo")
                }
            }
            .buttonStyle(.borderless)
            .fontWeight(.medium)
            if isCompact { Spacer() }
        }
        .photoChooser(isPresented: $choosesPhoto) { photo = $0 }
        .padding(.vertical, 6)
        .padding(.horizontal, isCompact ? 16 : 0)
        .bareRow()
    }
}
