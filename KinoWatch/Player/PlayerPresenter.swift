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

/// Reports when the user closes the full-screen player.
final class PlayerViewController: AVPlayerViewController {
    var onDismiss: (() -> Void)?

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed || presentingViewController == nil { onDismiss?() }
    }
}
#endif
