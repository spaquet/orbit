import ImagePlayground
import SwiftUI

/// Crops and optionally adjusts a photo. The original stays available until Use Photo.
struct ReviewPhotoView: View {
    let source: UIImage
    /// Called before this screen closes. Nil for a photo from the library.
    let retake: (() -> Void)?
    let onUse: (Data) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.supportsImagePlayground) private var supportsImagePlayground
    @State private var look = Look.original
    @State private var results: [Look: UIImage] = [:]
    @State private var working: Look?
    @State private var problem = false
    @State private var showsPlayground = false
    @State private var showsServerNotice = false
    /// Remembered on this device, so the notice appears once.
    @AppStorage("acceptedPhotoStyleServers") private var acceptedServers = false
    @State private var requestedStyle = ImagePlaygroundStyle.animation

    @State private var zoom: CGFloat = 1
    @State private var offset = CGSize.zero
    @GestureState private var pinch: CGFloat = 1
    @GestureState private var drag = CGSize.zero

    private let side: CGFloat = 220

    private enum Look: Hashable {
        case original, enhanced, background
        case style(ImagePlaygroundStyle)
    }

    private static let styles: [(style: ImagePlaygroundStyle, name: LocalizedStringKey, symbol: String)] = [
        (.animation, "Animation", "sparkles"), (.illustration, "Illustration", "paintpalette"), (.sketch, "Sketch", "pencil.and.scribble"),
    ]

    /// Whether a style sends the photo to Apple.
    ///
    /// - Important: Privacy. Image Playground works on the device on iOS 26, and on Apple's servers (Private Cloud Compute)
    ///   from iOS 27. No option keeps it on the device there. Keep the notice before the first use.
    private var stylesUseServers: Bool {
        if #available(iOS 27, *) { true } else { false }
    }

    private var image: UIImage { results[look] ?? source }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    portrait
                    Text("Drag or pinch to adjust the photo.").font(.footnote).foregroundStyle(Color(.slate))
                    if supportsImagePlayground { stylePicker }
                    adjustments
                    if let retake {
                        Button("Retake") {
                            retake()
                            dismiss()
                        }
                        .secondaryAction()
                    }
                }
                .padding(20)
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity)
            }
            .background(Color(.mist))
            .navigationTitle("Review photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark", role: .cancel) { dismiss() }
                        .labelStyle(.iconOnly)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Use Photo", action: use).disabled(working != nil)
                }
            }
            .alert("This change isn’t available", isPresented: $problem) {} message: {
                Text("The original photo is unchanged.")
            }
            .alert("Send photo to Apple?", isPresented: $showsServerNotice) {
                Button("Continue") {
                    acceptedServers = true
                    showsPlayground = true
                }
                Button(role: .cancel) {}
            } message: {
                Text("Your photo and any description you add are sent to Apple’s servers to create this style. This needs internet access.")
            }
        }
        .imagePlaygroundSheet(isPresented: $showsPlayground, concept: "", sourceImage: Image(uiImage: source)) { url in
            Task {
                defer { try? FileManager.default.removeItem(at: url) }
                guard let data = try? Data(contentsOf: url), let result = await PhotoProcessor.load(data) else { return problem = true }
                select(.style(requestedStyle), result)
            }
        }
        .imagePlaygroundGenerationStyle(requestedStyle, in: Self.styles.map(\.style))
    }

    // MARK: Crop

    private var fitted: CGSize {
        let scale = side / min(image.size.width, image.size.height)
        return CGSize(width: image.size.width * scale, height: image.size.height * scale)
    }

    private func clamped(_ offset: CGSize, zoom: CGFloat) -> CGSize {
        let limit = CGSize(width: (fitted.width * zoom - side) / 2, height: (fitted.height * zoom - side) / 2)
        return CGSize(
            width: min(max(offset.width, -limit.width), limit.width),
            height: min(max(offset.height, -limit.height), limit.height))
    }

    private var portrait: some View {
        let zoom = min(max(zoom * pinch, 1), 5)
        let position = clamped(CGSize(width: offset.width + drag.width, height: offset.height + drag.height), zoom: zoom)
        return Image(uiImage: image)
            .resizable()
            .frame(width: fitted.width * zoom, height: fitted.height * zoom)
            .offset(position)
            .frame(width: side, height: side)
            .clipShape(.circle)
            .contentShape(.circle)
            .overlay { if working != nil { ProgressView().controlSize(.large) } }
            .gesture(
                DragGesture()
                    .updating($drag) { value, state, _ in state = value.translation }
                    .onEnded { offset = clamped(CGSize(width: offset.width + $0.translation.width, height: offset.height + $0.translation.height), zoom: self.zoom) }
                    .simultaneously(with: MagnifyGesture()
                        .updating($pinch) { value, state, _ in state = value.magnification }
                        .onEnded {
                            self.zoom = min(max(self.zoom * $0.magnification, 1), 5)
                            offset = clamped(offset, zoom: self.zoom)
                        }))
            .accessibilityLabel("Profile photo preview")
            .accessibilityAdjustableAction { direction in
                self.zoom = min(max(self.zoom + (direction == .increment ? 0.25 : -0.25), 1), 5)
                offset = clamped(offset, zoom: self.zoom)
            }
    }

    private func use() {
        let scale = min(image.size.width, image.size.height) / side / zoom
        let length = side * scale
        let crop = CGRect(
            x: image.size.width / 2 - offset.width * scale - length / 2,
            y: image.size.height / 2 - offset.height * scale - length / 2,
            width: length, height: length)
        guard let data = PhotoProcessor.standardize(image, crop: crop) else { return problem = true }
        onUse(data)
        dismiss()
    }

    // MARK: Looks

    private var stylePicker: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Style with Apple Intelligence").font(.headline)
            HStack(alignment: .top) {
                lookButton(.original, "Original") { Image(uiImage: source).resizable().scaledToFill() }
                ForEach(Self.styles, id: \.style) { entry in
                    lookButton(.style(entry.style), entry.name) {
                        if let result = results[.style(entry.style)] {
                            Image(uiImage: result).resizable().scaledToFill()
                        } else {
                            Image(systemName: entry.symbol).font(.title3).foregroundStyle(.tint)
                                .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(.wash))
                        }
                    }
                }
            }
            Text(stylesUseServers
                ? "Each style creates a new interpretation of your photo on Apple’s servers. This needs internet access."
                : "Each style creates a new interpretation of your photo.").font(.footnote).foregroundStyle(Color(.slate))
        }
    }

    private func lookButton(_ value: Look, _ name: LocalizedStringKey, @ViewBuilder thumbnail: () -> some View) -> some View {
        Button {
            if value == .original || results[value] != nil {
                select(value, results[value])
            } else if case .style(let style) = value {
                requestedStyle = style
                if stylesUseServers, !acceptedServers { showsServerNotice = true } else { showsPlayground = true }
            }
        } label: {
            VStack(spacing: 8) {
                thumbnail()
                    .frame(width: 52, height: 52)
                    .clipShape(.circle)
                    .overlay { Circle().inset(by: -4).stroke(Color.accentColor, lineWidth: look == value ? 3 : 0) }
                Text(name).font(.caption).fontWeight(look == value ? .semibold : .regular)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 6)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(look == value ? .isSelected : [])
    }

    private var adjustments: some View {
        VStack(spacing: 0) {
            if !supportsImagePlayground {
                toolRow(.original, "Original", "photo") { select(.original, nil) }
                Divider()
            }
            toolRow(.enhanced, "Enhance", "wand.and.stars") { apply(.enhanced, PhotoProcessor.enhance) }
            Divider()
            toolRow(.background, "Replace background", "person.and.background.dotted") { apply(.background, PhotoProcessor.replaceBackground) }
        }
        .background(Color(.cloud), in: .rect(cornerRadius: 23))
    }

    private func toolRow(_ value: Look, _ name: LocalizedStringKey, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Label(name, systemImage: symbol)
                Spacer()
                if look == value { Image(systemName: "checkmark").accessibilityHidden(true) }
            }
            .padding(16)
            .contentShape(.rect)
        }
        .disabled(working != nil)
        .accessibilityAddTraits(look == value ? .isSelected : [])
    }

    private func apply(_ value: Look, _ transform: @escaping @concurrent @Sendable (UIImage) async -> UIImage?) {
        if let result = results[value] { return select(value, result) }
        working = value
        Task {
            let result = await transform(source)
            working = nil
            if let result { select(value, result) } else { problem = true }
        }
    }

    private func select(_ value: Look, _ result: UIImage?) {
        results[value] = result
        look = value
        offset = clamped(offset, zoom: zoom)
    }
}
