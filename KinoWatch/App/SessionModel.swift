import Foundation
import Observation

/// Tracks whether the app has a signed-in kino.watch session.
@MainActor
@Observable
final class SessionModel {
    enum State: Equatable {
        case checking
        case loggedOut
        case failed(String)
        case loggedIn(username: String)
    }

    private(set) var state: State = .checking
    private let repository: any KinoRepository
    @ObservationIgnored private var expiryObserver: NSObjectProtocol?

    init(repository: any KinoRepository) {
        self.repository = repository
        expiryObserver = NotificationCenter.default.addObserver(
            forName: .kinoSessionExpired, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                if case .loggedIn = self?.state { self?.state = .loggedOut }
            }
        }
    }

    var username: String? {
        if case .loggedIn(let name) = state { return name }
        return nil
    }

    /// Picks up the web view's cookies and checks them against the site.
    func restore() async {
        state = .checking
        await CookieSync.importFromWebKit()
        do {
            let name = try await repository.username()
            dataLog.debug("session: signed in")
            state = .loggedIn(username: name)
        } catch KinoError.notLoggedIn {
            state = .loggedOut
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    /// Called by the login web view once it lands on a signed-in page.
    func didLogIn() async {
        await KinoClient.shared.resetCSRF()
        await restore()
    }

    func logOut() async {
        await CookieSync.clearAll()
        await KinoClient.shared.resetCSRF()
        state = .loggedOut
    }
}
