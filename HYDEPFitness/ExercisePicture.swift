import ImageIO
import SwiftUI
import UIKit

struct ExercisePicture: View {
    @Environment(\.scenePhase) private var scenePhase
    let media: ExerciseMedia?
    var animated = false

    var body: some View {
        ZStack {
            Color.white
            if let media {
                ExerciseImage(filename: media.filename, fullSize: animated, plays: animated && scenePhase == .active)
                    // Leave room for the rounded mask used by the workout and thumbnail cards.
                    .padding(animated ? 12 : 7)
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
    let fullSize: Bool
    let plays: Bool

    func makeUIView(context: Context) -> ExerciseFrameView {
        ExerciseFrameView(frame: .zero)
    }

    func updateUIView(_ view: ExerciseFrameView, context: Context) {
        view.show(filename: filename, fullSize: fullSize, plays: plays)
    }

    static func dismantleUIView(_ view: ExerciseFrameView, coordinator: ()) {
        view.clear()
    }
}

final class ExerciseFrameView: UIImageView {
    private static let thumbnails: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 45
        return cache
    }()

    private var currentKey: String?
    private var playbackID = UUID()

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: UIView.noIntrinsicMetric)
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentMode = .scaleAspectFit
        clipsToBounds = true
    }

    required init?(coder: NSCoder) { return nil }

    func show(filename: String, fullSize: Bool, plays: Bool) {
        let key = "\(filename)/\(fullSize)/\(plays)"
        guard currentKey != key else { return }
        clear()
        currentKey = key

        let cacheKey = filename as NSString
        if !fullSize, let cached = Self.thumbnails.object(forKey: cacheKey) {
            image = cached
            return
        }
        guard let url = Bundle.main.url(forResource: filename, withExtension: nil, subdirectory: "Media"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return }
        if fullSize {
            if let frame = CGImageSourceCreateImageAtIndex(source, 0, nil) {
                image = UIImage(cgImage: frame)
            }
        } else {
            let options: [CFString: Any] = [
                kCGImageSourceThumbnailMaxPixelSize: 224,
                kCGImageSourceCreateThumbnailFromImageAlways: true
            ]
            if let frame = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
                let thumbnail = UIImage(cgImage: frame)
                image = thumbnail
                Self.thumbnails.setObject(thumbnail, forKey: cacheKey)
            }
        }

        guard plays, url.pathExtension == "gif", CGImageSourceGetCount(source) > 1 else { return }
        let id = playbackID
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            _ = CGAnimateImageAtURLWithBlock(url as CFURL, nil) { [weak self] _, frame, stop in
                // Image I/O calls this block on the main queue at the GIF's original frame delays.
                MainActor.assumeIsolated {
                    guard let self, self.playbackID == id else {
                        stop.pointee = true
                        return
                    }
                    self.image = UIImage(cgImage: frame)
                }
            }
        }
    }

    func clear() {
        currentKey = nil
        playbackID = UUID()
        image = nil
    }
}
