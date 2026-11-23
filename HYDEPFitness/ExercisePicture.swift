import ImageIO
import SwiftUI
import UIKit

struct ExercisePicture: View {
    let media: ExerciseMedia?
    var animated = false

    var body: some View {
        ZStack {
            Color(rgb: animated ? 0xe9e9e9 : 0xeeeeee)
            if let media {
                ExerciseImage(filename: media.filename, animated: animated)
            } else {
                Color(rgb: 0x343839)
                Text("GIF не сопоставлен").font(.system(size: 11))
                    .foregroundStyle(Color(rgb: 0x9fa5a6)).multilineTextAlignment(.center)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct ExerciseImage: UIViewRepresentable {
    let filename: String
    let animated: Bool
    private static let thumbnails: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 45
        return cache
    }()

    final class ImageView: UIImageView {
        override var intrinsicContentSize: CGSize {
            CGSize(width: UIView.noIntrinsicMetric, height: UIView.noIntrinsicMetric)
        }
    }

    func makeUIView(context: Context) -> ImageView {
        let view = ImageView()
        view.contentMode = .scaleAspectFit
        view.clipsToBounds = true
        return view
    }

    func updateUIView(_ view: ImageView, context: Context) {
        guard view.accessibilityIdentifier != filename else { return }
        view.accessibilityIdentifier = filename
        view.image = nil
        if !animated, let cached = Self.thumbnails.object(forKey: filename as NSString) {
            view.image = cached
            return
        }
        guard let url = Bundle.main.url(forResource: filename, withExtension: nil, subdirectory: "Media"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return }
        let options: [CFString: Any] = [
            kCGImageSourceThumbnailMaxPixelSize: animated ? 500 : 180,
            kCGImageSourceCreateThumbnailFromImageAlways: true
        ]
        if !animated {
            if let frame = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
                let thumbnail = UIImage(cgImage: frame)
                view.image = thumbnail
                Self.thumbnails.setObject(thumbnail, forKey: filename as NSString)
            }
            return
        }
        var frames: [UIImage] = []
        for index in 0..<CGImageSourceGetCount(source) {
            guard let frame = CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary) else { continue }
            let gif = (CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any])?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let delay = gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double ?? gif?[kCGImagePropertyGIFDelayTime] as? Double ?? 0.1
            let hold = max(1, Int((min(5, max(0.02, delay)) / 0.02).rounded()))
            frames.append(contentsOf: Array(repeating: UIImage(cgImage: frame), count: hold))
        }
        view.image = frames.count <= 1 ? frames.first : UIImage.animatedImage(with: frames, duration: Double(frames.count) * 0.02)
    }
}
