import UIKit

enum ImageUtils {
    static func compressToBase64(_ image: UIImage, maxDimension: CGFloat = 1400, quality: CGFloat = 0.8) -> (base64: String, data: Data)? {
        let resized = resizeImage(image, maxDimension: maxDimension)
        guard let jpegData = resized.jpegData(compressionQuality: quality) else { return nil }
        return (jpegData.base64EncodedString(), jpegData)
    }

    static func thumbnailBase64(_ image: UIImage, maxDimension: CGFloat = 320, quality: CGFloat = 0.65) -> String {
        let resized = resizeImage(image, maxDimension: maxDimension)
        return resized.jpegData(compressionQuality: quality)?.base64EncodedString() ?? ""
    }

    static func decodeBase64Image(_ base64: String) -> UIImage? {
        let cleaned = base64
            .replacingOccurrences(of: "data:image/jpeg;base64,", with: "")
            .replacingOccurrences(of: "data:image/png;base64,", with: "")
        guard !cleaned.isEmpty, let data = Data(base64Encoded: cleaned, options: .ignoreUnknownCharacters) else {
            return nil
        }
        return UIImage(data: data)
    }

    static func resizeImage(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxDimension, longest > 0 else { return image }
        let scale = maxDimension / longest
        let targetSize = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: targetSize)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }
}
