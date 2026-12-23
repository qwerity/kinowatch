import Foundation

/// HTTP access to kino.watch using the signed-in web session's cookies.
///
/// GETs return HTML or JSON; POSTs mirror the site's own `post()` helper
/// (form body + Yii CSRF token in both the body and `X-CSRF-Token`).
actor KinoClient {
    struct CSRFToken: Sendable, Equatable {
        let param: String
        let token: String
    }

    static let shared = KinoClient()

    nonisolated let session: URLSession
    private var csrf: CSRFToken?

    init() {
        let config = URLSessionConfiguration.default
        config.httpCookieStorage = .shared
        config.httpCookieAcceptPolicy = .always
        config.httpShouldSetCookies = true
        config.httpAdditionalHeaders = [
            "User-Agent": AppConfig.userAgent,
            "Accept-Language": "ru,en;q=0.8",
        ]
        config.urlCache = URLCache(memoryCapacity: 32 << 20, diskCapacity: 256 << 20)
        session = URLSession(configuration: config)
    }

    /// Forgets the cached CSRF token (after login/logout the server issues a new one).
    func resetCSRF() {
        csrf = nil
    }

    /// Fetches an HTML page.
    /// - Parameters:
    ///   - path: Site path, optionally with a query string (`/serial?page=2`).
    ///   - query: Extra query items appended to `path`.
    /// - Throws: `KinoError.notLoggedIn` when the site redirects to its login page.
    func html(_ path: String, query: [URLQueryItem] = []) async throws -> String {
        var request = URLRequest(url: AppConfig.url(path, query: query))
        request.setValue("text/html", forHTTPHeaderField: "Accept")
        let data = try await send(request)
        let page = String(decoding: data, as: UTF8.self)
        if let token = SiteParser.csrf(in: page) { csrf = token }
        return page
    }

    /// Fetches and decodes a JSON endpoint.
    func json<T: Decodable & Sendable>(_ type: T.Type, _ path: String, query: [URLQueryItem] = []) async throws -> T {
        var request = URLRequest(url: AppConfig.url(path, query: query))
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
        let data = try await send(request)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw KinoError.parse(path)
        }
    }

    /// Sends a form POST with the session's CSRF token, refreshing the token once if the server rejects it.
    @discardableResult
    func post(_ path: String, form: [(String, String)]) async throws -> Data {
        var lastError: Error = KinoError.http(400)
        for attempt in 0..<2 {
            let token = try await csrfToken()
            var request = URLRequest(url: AppConfig.url(path))
            request.httpMethod = "POST"
            request.httpBody = FormEncoder.encode(form + [(token.param, token.token)])
            request.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
            request.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
            request.setValue(token.token, forHTTPHeaderField: "X-CSRF-Token")
            do {
                return try await send(request)
            } catch KinoError.http(let code) where attempt == 0 && (code == 400 || code == 403) {
                csrf = nil
                lastError = KinoError.http(code)
            }
        }
        throw lastError
    }

    private func csrfToken() async throws -> CSRFToken {
        if let csrf { return csrf }
        _ = try await html("/")
        guard let csrf else { throw KinoError.parse("the security token") }
        return csrf
    }

    /// Sends a request, retrying reads that hit a transient failure (the site's gateway answering 502/503/504,
    /// or a dropped connection) with a short backoff. POSTs are sent once: a gateway error doesn't tell
    /// whether the site already applied the change.
    private func send(_ request: URLRequest) async throws -> Data {
        let retryDelays: [Duration] = request.httpMethod == "POST" ? [] : [.milliseconds(500), .seconds(1), .seconds(2)]
        var attempt = 0
        while true {
            do {
                return try await sendOnce(request)
            } catch where attempt < retryDelays.count && Self.isTransient(error) {
                try await Task.sleep(for: retryDelays[attempt])
                attempt += 1
            }
        }
    }

    private static func isTransient(_ error: Error) -> Bool {
        switch error {
        case KinoError.http(let code):
            return [502, 503, 504].contains(code)
        case let error as URLError:
            return [.timedOut, .networkConnectionLost, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed]
                .contains(error.code)
        default:
            return false
        }
    }

    private func sendOnce(_ request: URLRequest) async throws -> Data {
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError where error.code == .cancelled {
            // URLSession reports a cancelled task (e.g. its page went off screen) as a URLError; callers expect this.
            throw CancellationError()
        }
        guard let http = response as? HTTPURLResponse else { throw KinoError.http(-1) }
        if http.statusCode == 401 || http.url?.path.hasPrefix("/user/login") == true {
            csrf = nil
            await MainActor.run { NotificationCenter.default.post(name: .kinoSessionExpired, object: nil) }
            throw KinoError.notLoggedIn
        }
        guard (200..<300).contains(http.statusCode) else { throw KinoError.http(http.statusCode) }
        return data
    }
}
