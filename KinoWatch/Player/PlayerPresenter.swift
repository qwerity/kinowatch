#if os(iOS)
import AVKit
import UIKit

/// Presents the system full-screen player (AVPlayerViewController) and handles PiP restore.
@MainActor
final class PlayerPresenter: NSObject, @MainActor AVPlayerViewControllerDelegate {
    private let model: PlayerModel
    private weak var controller: PlayerViewController?
    private var isInPictureInPicture = false

    init(model: PlayerModel) {
        self.model = model
    }

    func present() {
        if let controller, controller.presentingViewController != nil { return }
        let controller = PlayerViewController()
        controller.model = model
        controller.player = model.player
        controller.delegate = self
        controller.allowsPictureInPicturePlayback = true
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        controller.updatesNowPlayingInfoCenter = true
        controller.modalPresentationStyle = .fullScreen
        controller.onDismiss = { [weak self] in
            guard let self, !self.isInPictureInPicture else { return }
            self.model.stop()
        }
        self.controller = controller
        Self.topViewController()?.present(controller, animated: true)
    }

    func playerViewControllerWillStartPictureInPicture(_ playerViewController: AVPlayerViewController) {
        isInPictureInPicture = true
    }

    func playerViewControllerDidStopPictureInPicture(_ playerViewController: AVPlayerViewController) {
        isInPictureInPicture = false
        if playerViewController.presentingViewController == nil { model.stop() }
    }

    func playerViewControllerShouldAutomaticallyDismissAtPictureInPictureStart(_ playerViewController: AVPlayerViewController) -> Bool {
        true
    }

    func playerViewController(
        _ playerViewController: AVPlayerViewController,
        restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void
    ) {
        guard playerViewController.presentingViewController == nil, let top = Self.topViewController() else {
            completionHandler(true)
            return
        }
        top.present(playerViewController, animated: true) { completionHandler(true) }
    }

    private static func topViewController() -> UIViewController? {
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
        var top = window?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}

/// The system player with a Next Episode button. AVKit has no place for custom controls on iOS and doesn't tell when its
/// own are visible, so the button shows for a few seconds after a touch, and throughout the end of an episode.
final class PlayerViewController: AVPlayerViewController, UIGestureRecognizerDelegate {
    private static let visibleTime = Duration.seconds(4)

    var model: PlayerModel?
    var onDismiss: (() -> Void)?
    private var wasTouched = false
    private var hideTask: Task<Void, Never>?

    private lazy var nextButton: UIButton = {
        var configuration = UIButton.Configuration.glass()
        configuration.title = "Next Episode"
        configuration.image = UIImage(systemName: "forward.end.fill")
        configuration.imagePadding = 8
        let button = UIButton(configuration: configuration, primaryAction: UIAction { [weak self] _ in
            self?.model?.playNext()
        })
        button.alpha = 0
        button.translatesAutoresizingMaskIntoConstraints = false
        return button
    }()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.addSubview(nextButton)
        NSLayoutConstraint.activate([
            nextButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20),
            nextButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -110),
        ])
        let tap = UITapGestureRecognizer(target: self, action: #selector(touched))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        view.addGestureRecognizer(tap)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        view.bringSubviewToFront(nextButton)
    }

    /// Runs again whenever the model's `hasNext` or `isEnding` changes.
    override func updateProperties() {
        super.updateProperties()
        let isEnding = model?.isEnding == true
        let isVisible = model?.hasNext == true && (wasTouched || isEnding || UIAccessibility.isVoiceOverRunning)
        UIView.animate(withDuration: 0.25) { self.nextButton.alpha = isVisible ? 1 : 0 }
    }

    @objc private func touched() {
        wasTouched = true
        setNeedsUpdateProperties()
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: Self.visibleTime)
            guard !Task.isCancelled else { return }
            self?.wasTouched = false
            self?.setNeedsUpdateProperties()
        }
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        true
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed || presentingViewController == nil { onDismiss?() }
    }
}
#endif
