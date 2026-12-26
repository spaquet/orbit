import SwiftUI

/// The app mark circled by sample portraits. Positions are fractions of the card, so it keeps its composition at any size.
struct OrbitArt: View {
    /// Width divided by height in the compact layout.
    static let aspectRatio = 418.0 / 177

    var body: some View {
        GeometryReader { space in
            let size = space.size
            let scale = min(1, size.width / 418)
            background(size)
                // !!!: Workaround. Keep overlays. The second ellipse is wider than the card, and in a `ZStack` it stretches the
                // stack and moves every portrait away from its place.
                .overlay { ellipse(size, width: 0.82, height: 0.47, angle: -22) }
                .overlay { ellipse(size, width: 1.22, height: 0.68, angle: 24) }
                .overlay {
                    Image(.orbitMark).resizable().scaledToFit()
                        .frame(width: min(size.width * 0.32, size.height * 0.53))
                        .shadow(color: .black.opacity(0.12), radius: 8, y: 12 * scale)
                }
                .overlay(alignment: .topTrailing) {
                    portrait(.portraitTopRight, 56 * scale).padding(.trailing, size.width * 0.11).padding(.top, size.height * 0.14)
                }
                .overlay(alignment: .topLeading) {
                    portrait(.portraitLeft, 50 * scale).padding(.leading, size.width * 0.09).padding(.top, size.height * 0.38)
                }
                .overlay(alignment: .bottomTrailing) {
                    portrait(.portraitBottom, 46 * scale).padding(.trailing, size.width * 0.23).padding(.bottom, size.height * 0.1)
                }
                .clipped()
        }
        // The drawing is the same in every language direction.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private func background(_ size: CGSize) -> some View {
        // A 145° gradient that reaches the corners, whatever the shape of the card.
        let reach = (size.width * 0.574 + size.height * 0.819) / 2
        let x = 0.574 * reach / max(size.width, 1)
        let y = 0.819 * reach / max(size.height, 1)
        return ZStack {
            LinearGradient(
                colors: [Color(.sky), Color(.wash)],
                startPoint: UnitPoint(x: 0.5 - x, y: 0.5 - y), endPoint: UnitPoint(x: 0.5 + x, y: 0.5 + y))
            EllipticalGradient(
                colors: [Color(.glow), Color(.glow).opacity(0)], center: UnitPoint(x: 0.65, y: 0.4), endRadiusFraction: 0.53)
        }
    }

    private func ellipse(_ size: CGSize, width: CGFloat, height: CGFloat, angle: Double) -> some View {
        Ellipse().stroke(Color(.edge), lineWidth: 1.6)
            .frame(width: size.width * width, height: size.height * height)
            .rotationEffect(.degrees(angle))
    }

    private func portrait(_ image: ImageResource, _ size: CGFloat) -> some View {
        Image(image).resizable().scaledToFill()
            .frame(width: size, height: size)
            .clipShape(.circle)
            .padding(3)
            .background(Color(.edge), in: .circle)
            .shadow(color: .black.opacity(0.12), radius: 8, y: 5)
    }
}
