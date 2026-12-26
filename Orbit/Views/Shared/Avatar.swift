import SwiftUI

/// A circular portrait. Falls back to a neutral symbol when no photo is available.
struct Avatar: View {
    let photo: Data?
    var size: CGFloat = 47
    var isLive = false
    var fallback = Fallback.person

    /// What to draw without a photo.
    enum Fallback {
        case person, group
    }

    var body: some View {
        image
            .frame(width: size, height: size)
            .clipShape(.circle)
            .overlay(alignment: .bottomTrailing) {
                if isLive {
                    Circle()
                        .fill(Color(.satellite))
                        .stroke(Color(.cloud), lineWidth: 2)
                        .frame(width: size * 0.23, height: size * 0.23)
                }
            }
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var image: some View {
        if let photo, let image = PhotoCache.image(photo) {
            Image(uiImage: image).resizable().scaledToFill()
        } else if fallback == .group {
            Image(.orbitMark).resizable().scaledToFill()
        } else {
            Image(systemName: "person.crop.circle.fill")
                .resizable()
                .symbolRenderingMode(.palette)
                .foregroundStyle(.tint, Color(.wash))
        }
    }
}

/// Decoded portraits, so lists never decode the same photo twice.
enum PhotoCache {
    private static let cache: NSCache<NSData, UIImage> = {
        let cache = NSCache<NSData, UIImage>()
        cache.countLimit = 150
        return cache
    }()

    /// Decodes a photo once. The data has already passed ``StandardImage``.
    static func image(_ data: Data) -> UIImage? {
        if let image = cache.object(forKey: data as NSData) { return image }
        guard let image = UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: data as NSData)
        return image
    }

    /// Forgets every portrait, so none stays readable in memory while Orbit is in the background.
    static func clear() {
        cache.removeAllObjects()
    }
}
