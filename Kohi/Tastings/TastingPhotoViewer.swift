import SwiftUI
import UIKit

/// The photos of a visit, one per page: pinch or double tap to look closer,
/// swipe to the next, pull down to close.
struct TastingPhotoViewer: View {
    let tastingID: UUID
    let names: [String]
    @State var current: String

    @Environment(\.dismiss) private var dismiss
    @State private var pull: CGFloat = 0

    var body: some View {
        TabView(selection: $current) {
            ForEach(names, id: \.self) { name in
                TastingPhotoPage(
                    tastingID: tastingID,
                    name: name,
                    onPull: { pull = max(0, $0) },
                    onRelease: { distance, speed in
                        if distance > 120 || speed > 900 {
                            dismiss()
                        } else {
                            withAnimation(Motion.quick) { pull = 0 }
                        }
                    }
                )
                .tag(name)
                .ignoresSafeArea()
            }
        }
        .tabViewStyle(.page(indexDisplayMode: names.count > 1 ? .automatic : .never))
        .ignoresSafeArea()
        .offset(y: pull)
        .background(Color.black.opacity(1 - min(pull / 500, 0.6)).ignoresSafeArea())
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(.black.opacity(0.4), in: Circle())
            }
            .buttonStyle(.plain)
            .padding(.trailing, 16)
            .accessibilityLabel("Close")
        }
        .statusBarHidden()
    }
}

private struct TastingPhotoPage: View {
    let tastingID: UUID
    let name: String
    var onPull: (CGFloat) -> Void
    var onRelease: (CGFloat, CGFloat) -> Void

    @State private var image: CGImage?

    var body: some View {
        ZStack {
            if let image {
                ZoomableImage(image: UIImage(cgImage: image), onPull: onPull, onRelease: onRelease)
            } else {
                ProgressView().tint(.white)
            }
        }
        .task(id: name) {
            let id = tastingID
            let file = name
            image = await Task.detached { TastingPhotos.image(tastingID: id, name: file, maxPixel: 2048) }.value
        }
        .accessibilityElement()
        .accessibilityLabel("Photo of the tasting")
        .accessibilityAddTraits(.isImage)
    }
}

/// UIKit's scroll view, which already knows how to pinch around the fingers.
private struct ZoomableImage: UIViewRepresentable {
    let image: UIImage
    var onPull: (CGFloat) -> Void
    var onRelease: (CGFloat, CGFloat) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> FittingScrollView {
        let view = FittingScrollView(image: image)
        view.delegate = context.coordinator
        let double = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.doubleTapped))
        double.numberOfTapsRequired = 2
        view.addGestureRecognizer(double)
        let pull = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pulled))
        pull.delegate = context.coordinator
        view.addGestureRecognizer(pull)
        context.coordinator.pull = pull
        return view
    }

    func updateUIView(_ view: FittingScrollView, context: Context) {
        context.coordinator.onPull = onPull
        context.coordinator.onRelease = onRelease
    }

    final class Coordinator: NSObject, UIScrollViewDelegate, UIGestureRecognizerDelegate {
        var onPull: (CGFloat) -> Void = { _ in }
        var onRelease: (CGFloat, CGFloat) -> Void = { _, _ in }
        weak var pull: UIPanGestureRecognizer?

        func viewForZooming(in scrollView: UIScrollView) -> UIView? {
            (scrollView as? FittingScrollView)?.imageView
        }

        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            (scrollView as? FittingScrollView)?.centre()
        }

        @objc func doubleTapped(_ tap: UITapGestureRecognizer) {
            guard let view = tap.view as? FittingScrollView else { return }
            if view.zoomScale > 1.01 {
                view.setZoomScale(1, animated: true)
            } else {
                let point = tap.location(in: view.imageView)
                let size = CGSize(width: view.bounds.width / 2.5, height: view.bounds.height / 2.5)
                view.zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height), animated: true)
            }
        }

        @objc func pulled(_ pan: UIPanGestureRecognizer) {
            // Measured in the window: the page itself moves with the finger.
            let distance = pan.translation(in: pan.view?.window).y
            switch pan.state {
            case .changed: onPull(distance)
            case .ended: onRelease(distance, pan.velocity(in: pan.view?.window).y)
            case .cancelled, .failed: onRelease(0, 0)
            default: break
            }
        }

        /// Only downwards, and only on a photo that is not zoomed: sideways
        /// is the next photo, and a zoomed one is being looked at.
        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard gesture === pull, let pan = gesture as? UIPanGestureRecognizer,
                  let view = pan.view as? UIScrollView else { return true }
            let speed = pan.velocity(in: view)
            return view.zoomScale <= 1.01 && speed.y > abs(speed.x)
        }
    }
}

private final class FittingScrollView: UIScrollView {
    let imageView: UIImageView
    private var laidOut: CGSize = .zero

    init(image: UIImage) {
        imageView = UIImageView(image: image)
        super.init(frame: .zero)
        imageView.contentMode = .scaleAspectFit
        addSubview(imageView)
        minimumZoomScale = 1
        maximumZoomScale = 5
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        backgroundColor = .clear
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != laidOut, bounds.width > 0, let size = imageView.image?.size, size.width > 0 else { return }
        laidOut = bounds.size
        zoomScale = 1
        let scale = min(bounds.width / size.width, bounds.height / size.height)
        imageView.frame = CGRect(x: 0, y: 0, width: size.width * scale, height: size.height * scale)
        contentSize = imageView.frame.size
        centre()
    }

    func centre() {
        let x = max(0, (bounds.width - contentSize.width) / 2)
        let y = max(0, (bounds.height - contentSize.height) / 2)
        contentInset = UIEdgeInsets(top: y, left: x, bottom: y, right: x)
    }
}
