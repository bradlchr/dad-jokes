import Foundation

struct JokePackCatalog: Sendable {
  static let live = Self(
    baseURL: URL(string: "https://bradlchr.github.io/dad-jokes/joke-packs/v1/")!,
    cacheDirectory: URL.applicationSupportDirectory.appending(path: "JokePackDownloads", directoryHint: .isDirectory)
  )

  var baseURL: URL
  var cacheDirectory: URL
  var session: URLSession = .shared

  private static let catalogName = "catalog.json"
  private static let maximumCatalogBytes = 1_000_000
  private static let maximumPackBytes = 2_000_000

  func cachedPacks() -> [HostedJokePack] {
    let file = cacheDirectory.appending(path: Self.catalogName)
    guard let data = try? Data(contentsOf: file) else { return [] }
    return (try? Self.decodeCatalog(data)) ?? []
  }

  func refresh() async throws -> [HostedJokePack] {
    let data = try await fetch(Self.catalogName, limit: Self.maximumCatalogBytes)
    let packs = try Self.decodeCatalog(data)
    cache(data, as: Self.catalogName)
    return packs
  }

  func jokes(for pack: HostedJokePack) async throws -> [Joke] {
    if let data = try? Data(contentsOf: cacheDirectory.appending(path: pack.fileName)),
       data.count <= Self.maximumPackBytes, let jokes = try? pack.decodeJokes(from: data) {
      return jokes
    }
    let data = try await fetch(pack.fileName, limit: Self.maximumPackBytes)
    let jokes = try pack.decodeJokes(from: data)
    cache(data, as: pack.fileName)
    return jokes
  }

  private func fetch(_ fileName: String, limit: Int) async throws -> Data {
    let url = baseURL.appending(path: fileName)
    let request = URLRequest(url: url, timeoutInterval: 12)
    let (data, response) = try await session.data(for: request)
    guard let response = response as? HTTPURLResponse, response.statusCode == 200,
          response.url?.scheme == "https", response.url?.host == baseURL.host else {
      throw URLError(.badServerResponse)
    }
    guard data.count <= limit else { throw URLError(.dataLengthExceedsMaximum) }
    return data
  }

  private func cache(_ data: Data, as fileName: String) {
    try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
    var directory = cacheDirectory
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try? directory.setResourceValues(values)
    try? data.write(to: cacheDirectory.appending(path: fileName), options: .atomic)
  }

  private static func decodeCatalog(_ data: Data) throws -> [HostedJokePack] {
    guard data.count <= maximumCatalogBytes else { throw CocoaError(.fileReadCorruptFile) }
    let manifest = try JSONDecoder().decode(Manifest.self, from: data)
    let reserved = Set(JokePack.bundled.map(\.product.id))
    guard manifest.version == 1, manifest.packs.count <= 128,
          Set(manifest.packs.map(\.slug)).count == manifest.packs.count,
          manifest.packs.allSatisfy({ $0.isValid && !reserved.contains($0.product.id) }) else {
      throw CocoaError(.fileReadCorruptFile)
    }
    return manifest.packs
  }

  private struct Manifest: Decodable {
    var version: Int
    var packs: [HostedJokePack]
  }
}
