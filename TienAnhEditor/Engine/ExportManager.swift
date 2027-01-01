import Foundation
import Photos

enum ExportManager {
    static func saveToPhotos(_ url: URL, completion: @escaping (String) -> Void) {
        PHPhotoLibrary.requestAuthorization { status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async { completion("Chưa cấp quyền Photos") }
                return
            }
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            }) { ok, err in
                DispatchQueue.main.async {
                    completion(ok ? "Đã lưu video vào Photos" : "Lưu lỗi: \(err?.localizedDescription ?? "")")
                }
            }
        }
    }
}
