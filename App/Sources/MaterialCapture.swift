#if os(iOS)
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct MaterialCaptureAsset {
    let data: Data
    let filename: String
}

private enum CaptureError: LocalizedError {
    case unavailableImage

    var errorDescription: String? { "Не удалось прочитать фотографию." }
}

struct MaterialPhotoPicker: UIViewControllerRepresentable {
    let onFinish: (Result<MaterialCaptureAsset, Error>?) -> Void

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var options = PHPickerConfiguration()
        options.filter = .images
        options.selectionLimit = 1
        options.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: options)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let onFinish: (Result<MaterialCaptureAsset, Error>?) -> Void

        init(onFinish: @escaping (Result<MaterialCaptureAsset, Error>?) -> Void) {
            self.onFinish = onFinish
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            guard let provider = results.first?.itemProvider else {
                onFinish(nil)
                return
            }
            guard let type = provider.registeredTypeIdentifiers.first(where: { UTType($0)?.conforms(to: .image) == true }) else {
                onFinish(.failure(CaptureError.unavailableImage))
                return
            }
            let preferredName = provider.suggestedName ?? "Фотография"
            provider.loadFileRepresentation(forTypeIdentifier: type) { [onFinish] url, error in
                let asset = Result {
                    if let error { throw error }
                    guard let url else { throw CaptureError.unavailableImage }
                    let filename = url.pathExtension.isEmpty || !(preferredName as NSString).pathExtension.isEmpty
                        ? preferredName : preferredName + "." + url.pathExtension
                    return MaterialCaptureAsset(data: try Data(contentsOf: url), filename: filename)
                }
                DispatchQueue.main.async { onFinish(asset) }
            }
        }
    }
}

#if !targetEnvironment(macCatalyst)
struct MaterialCameraPicker: UIViewControllerRepresentable {
    static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    let onFinish: (Result<MaterialCaptureAsset, Error>?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.mediaTypes = [UTType.image.identifier]
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onFinish: (Result<MaterialCaptureAsset, Error>?) -> Void

        init(onFinish: @escaping (Result<MaterialCaptureAsset, Error>?) -> Void) {
            self.onFinish = onFinish
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { onFinish(nil) }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            guard let photo = info[.originalImage] as? UIImage else {
                onFinish(.failure(CaptureError.unavailableImage))
                return
            }
            DispatchQueue.global(qos: .userInitiated).async { [onFinish] in
                let filename = "Фото \(Int(Date().timeIntervalSince1970)).jpg"
                let result = photo.jpegData(compressionQuality: 0.95).map {
                    Result<MaterialCaptureAsset, Error>.success(MaterialCaptureAsset(data: $0, filename: filename))
                } ?? .failure(CaptureError.unavailableImage)
                DispatchQueue.main.async { onFinish(result) }
            }
        }
    }
}
#endif
#endif
