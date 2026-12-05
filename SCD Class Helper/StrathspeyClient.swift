import Foundation

/// Client for the Strathspey Lists API (https://my.strathspey.org/docs/db/lists-api/).
nonisolated struct StrathspeyClient {
    static let shared = StrathspeyClient()

    private let baseURL = URL(string: "https://my.strathspey.org/dd/api/lists/v1/list")!
    private let session = URLSession.shared

    func searchLists(
        name: String = "",
        owner: String = "",
        type: DanceListType = .any,
        limit: Int = 50,
        offset: Int = 0
    ) async throws -> DanceListPage {
        #if DEBUG
        if TestMode.isUITesting {
            return DanceListPage(items: [TestFixture.publicListSummary], count: 1)
        }
        #endif
        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)!
        var query = [
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "offset", value: String(offset)),
            URLQueryItem(name: "order", value: "-date,name"),
        ]
        if !name.isEmpty { query.append(URLQueryItem(name: "name", value: name)) }
        if !owner.isEmpty { query.append(URLQueryItem(name: "owner", value: owner)) }
        if type != .any { query.append(URLQueryItem(name: "type", value: type.rawValue)) }
        components.queryItems = query
        return try await fetch(components.url!)
    }

    func list(id: Int) async throws -> DanceList {
        #if DEBUG
        if TestMode.isUITesting {
            return TestFixture.publicList
        }
        #endif
        return try await fetch(baseURL.appending(path: String(id)))
    }

    /// Returns the raw JSON too, so a list can be saved for offline use.
    func listData(id: Int) async throws -> Data {
        #if DEBUG
        if TestMode.isUITesting {
            return try JSONEncoder().encode(TestFixture.publicList)
        }
        #endif
        return try await data(from: baseURL.appending(path: String(id)))
    }

    private func fetch<T: Decodable>(_ url: URL) async throws -> T {
        try JSONDecoder().decode(T.self, from: try await data(from: url))
    }

    private func data(from url: URL) async throws -> Data {
        let (data, response) = try await Telemetry.shared.http(url) { try await session.data(from: url) }
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw URLError(.badServerResponse)
        }
        return data
    }
}
