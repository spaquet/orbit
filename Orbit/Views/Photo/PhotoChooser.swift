import AVFoundation
import PhotosUI
import SwiftUI

extension View {
    /// Offers both photo sources, then a review. `onUse` receives a standardized thumbnail.
    func photoChooser(isPresented: Binding<Bool>, onUse: @escaping (Data) -> Void) -> some View {
        modifier(PhotoChooser(isPresented: isPresented, onUse: onUse))
    }
}

private struct PhotoChooser: ViewModifier {
    @Binding var isPresented: Bool
    let onUse: (Data) -> Void

    @State private var showsLibrary = false
    @State private var showsCamera = false
    @State private var item: PhotosPickerItem?
    @State private var candidate: Candidate?
    @State private var captured: Data?
    @State private var retakes = false
    @State private var problem: Problem?
    @Environment(\.openURL) private var openURL

    private struct Candidate: Identifiable {
        let id = UUID()
        let image: UIImage
        let isFromCamera: Bool
    }

    private enum Problem: Identifiable {
        case denied, noCamera, unreadable
        var id: Self { self }

        var title: LocalizedStringKey {
            switch self {
            case .denied: "Camera access is off"
            case .noCamera: "Camera unavailable"
            case .unreadable: "Photo unavailable"
            }
        }

        var detail: LocalizedStringKey {
            switch self {
            case .denied: "Allow camera access in Settings to take a photo, or choose one from your library."
            case .noCamera: "This device can’t take a photo right now. Choose one from your library instead."
            case .unreadable: "This photo couldn’t be loaded. It may not be downloaded to this device. Choose another one."
            }
        }
    }

    func body(content: Content) -> some View {
        content
            .confirmationDialog("Choose photo", isPresented: $isPresented, titleVisibility: .visible) {
                Button("Photo Library") { showsLibrary = true }
                Button("Take Photo") { takePhoto() }
            }
            .photosPicker(isPresented: $showsLibrary, selection: $item, matching: .images)
            .onChange(of: item) { _, item in
                guard let item else { return }
                // !!!: Workaround. Clear the selection, or choosing the same photo again changes nothing and opens no review.
                self.item = nil
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let image = await PhotoProcessor.load(data) {
                        candidate = Candidate(image: image, isFromCamera: false)
                    } else {
                        problem = .unreadable
                    }
                }
            }
            // !!!: Workaround. Move between the camera and the review in `onDismiss` only. UIKit ignores a screen presented
            // while the previous one is still closing, and the photo would be lost.
            .fullScreenCover(isPresented: $showsCamera, onDismiss: reviewCapture) {
                CameraPicker { data in
                    captured = data
                    showsCamera = false
                }
                .ignoresSafeArea()
            }
            .sheet(item: $candidate, onDismiss: {
                if retakes {
                    retakes = false
                    showsCamera = true
                }
            }) { candidate in
                ReviewPhotoView(source: candidate.image, retake: candidate.isFromCamera ? { retakes = true } : nil, onUse: onUse)
            }
            .alert(problem?.title ?? "", isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }, presenting: problem) { problem in
                if case .denied = problem {
                    Button("Open Settings") { openURL(URL(string: UIApplication.openSettingsURLString)!) }
                }
                Button("Photo Library") { showsLibrary = true }
                Button("Cancel", role: .cancel) {}
            } message: { problem in
                Text(problem.detail)
            }
    }

    private func reviewCapture() {
        guard let data = captured else { return }
        captured = nil
        Task {
            if let image = await PhotoProcessor.load(data) {
                candidate = Candidate(image: image, isFromCamera: true)
            } else {
                problem = .unreadable
            }
        }
    }

    private func takePhoto() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else { return problem = .noCamera }
        Task {
            if await AVCaptureDevice.requestAccess(for: .video) { showsCamera = true } else { problem = .denied }
        }
    }
}

/// The system still camera, including its own retake step.
private struct CameraPicker: UIViewControllerRepresentable {
    let onFinish: (Data?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        if UIImagePickerController.isCameraDeviceAvailable(.front) { picker.cameraDevice = .front }
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onFinish: (Data?) -> Void

        init(onFinish: @escaping (Data?) -> Void) { self.onFinish = onFinish }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            onFinish((info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.95))
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { onFinish(nil) }
    }
}
