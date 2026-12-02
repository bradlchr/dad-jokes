import QuickLookThumbnailing

final class JokeThumbnailProvider: QLThumbnailProvider {
  override func provideThumbnail(for request: QLFileThumbnailRequest,
                                 _ handler: @escaping (QLThumbnailReply?, (any Error)?) -> Void) {
    guard let artwork = Bundle(for: JokeThumbnailProvider.self).url(forResource: "Icon", withExtension: "png") else {
      handler(nil, CocoaError(.fileNoSuchFile))
      return
    }
    handler(QLThumbnailReply(imageFileURL: artwork), nil)
  }
}
