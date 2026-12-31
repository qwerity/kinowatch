import Foundation

extension URLSession {
    /// A session for other services' APIs, separate from kino.watch's, so its cookies and headers are never sent there.
    static func withoutCookies() -> URLSession {
        let config = URLSessionConfiguration.default
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        return URLSession(configuration: config)
    }

    /// Fetches `url`, reporting a cancelled request as `CancellationError`.
    func fetch(_ url: URL) async throws -> (data: Data, response: HTTPURLResponse?) {
        do {
            let (data, response) = try await data(from: url)
            return (data, response as? HTTPURLResponse)
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        }
    }
}
