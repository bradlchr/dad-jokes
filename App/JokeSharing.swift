import Observation
import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import LinkPresentation
import UIKit
#else
import AppKit
#endif

@MainActor
@Observable
final class JokeSharing: NSObject {
  private(set) var isPresenting = false
  var showsError = false

  @ObservationIgnored private var file: URL?
  #if os(iOS)
  @ObservationIgnored fileprivate weak var anchor: UIView?
  #else
  @ObservationIgnored fileprivate weak var anchor: NSView?
  @ObservationIgnored private var picker: NSSharingServicePicker?
  #endif

  func present(_ joke: Joke, asFile: Bool) {
    guard !isPresenting else { return }
    do {
      isPresenting = true
      var items: [Any] = [joke.text]
      if asFile {
        let document = SharedJokeFile(joke: joke)
        let url = try document.makeTemporaryFile()
        file = url
        #if os(iOS)
        items = [JokeShareAttachment(url: url, data: try document.attachmentData())]
        #else
        items = [url]
        #endif
      }
      presentPicker(items)
    } catch {
      finish(completed: false)
      showsError = true
    }
  }

  private func presentPicker(_ items: [Any]) {
    guard let anchor, anchor.window != nil else {
      finish(completed: false)
      showsError = true
      return
    }
    #if os(iOS)
    var presenter = anchor.window?.rootViewController
    while let next = presenter?.presentedViewController, !next.isBeingDismissed { presenter = next }
    guard let presenter else {
      finish(completed: false)
      showsError = true
      return
    }
    let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
    sheet.popoverPresentationController?.sourceView = presenter.view
    sheet.popoverPresentationController?.sourceRect = CGRect(
      x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 1, height: 1
    )
    sheet.completionWithItemsHandler = { [weak self] activity, completed, _, _ in
      let shared = completed && activity != .copyToPasteboard
      Task { @MainActor in self?.finish(completed: shared) }
    }
    presenter.present(sheet, animated: true)
    #else
    let source = anchor.window?.attachedSheet?.contentView ?? anchor
    let picker = NSSharingServicePicker(items: items)
    picker.delegate = self
    self.picker = picker
    picker.show(relativeTo: CGRect(x: source.bounds.midX, y: source.bounds.midY, width: 1, height: 1),
                of: source, preferredEdge: .maxY)
    #endif
  }

  fileprivate func finish(completed: Bool) {
    if let file { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
    file = nil
    #if os(macOS)
    picker = nil
    #endif
    isPresenting = false
    if completed { JokeReview.shared.record(.shared) }
  }
}

#if os(iOS)
private final class JokeShareAttachment: NSObject, UIActivityItemSource {
  private static let artwork = Bundle.main.url(forResource: "Icon", withExtension: "png")
    .flatMap { UIImage(contentsOfFile: $0.path) }
  let url: URL
  let data: Data

  init(url: URL, data: Data) {
    self.url = url
    self.data = data
  }

  func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any { url }

  func activityViewController(_ activityViewController: UIActivityViewController,
                              itemForActivityType activityType: UIActivity.ActivityType?) -> Any? {
    if activityType == .message { return data }
    return url
  }

  func activityViewController(_ activityViewController: UIActivityViewController,
                              dataTypeIdentifierForActivityType activityType: UIActivity.ActivityType?) -> String {
    UTType.dadJoke.identifier
  }

  func activityViewController(_ activityViewController: UIActivityViewController,
                              thumbnailImageForActivityType activityType: UIActivity.ActivityType?,
                              suggestedSize size: CGSize) -> UIImage? {
    Self.artwork?.preparingThumbnail(of: size) ?? Self.artwork
  }

  func activityViewControllerLinkMetadata(_ activityViewController: UIActivityViewController) -> LPLinkMetadata? {
    guard let artwork = Self.artwork else { return nil }
    let metadata = LPLinkMetadata()
    metadata.title = url.deletingPathExtension().lastPathComponent
    metadata.iconProvider = NSItemProvider(object: artwork)
    return metadata
  }
}
#else
extension JokeSharing: NSSharingServicePickerDelegate, NSSharingServiceDelegate {
  nonisolated func sharingServicePicker(_ sharingServicePicker: NSSharingServicePicker,
                                        delegateFor sharingService: NSSharingService) -> (any NSSharingServiceDelegate)? { self }

  nonisolated func sharingServicePicker(_ sharingServicePicker: NSSharingServicePicker,
                                        didChoose service: NSSharingService?) {
    if service == nil { Task { @MainActor in finish(completed: false) } }
  }

  nonisolated func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) {
    Task { @MainActor in finish(completed: true) }
  }

  nonisolated func sharingService(_ sharingService: NSSharingService, didFailToShareItems items: [Any], error: any Error) {
    Task { @MainActor in finish(completed: false) }
  }
}
#endif

#if os(iOS)
struct JokeSharingAnchor: UIViewRepresentable {
  var sharing: JokeSharing

  func makeUIView(context: Context) -> UIView {
    let view = UIView()
    sharing.anchor = view
    return view
  }

  func updateUIView(_ uiView: UIView, context: Context) {}
}
#else
struct JokeSharingAnchor: NSViewRepresentable {
  var sharing: JokeSharing

  func makeNSView(context: Context) -> NSView {
    let view = NSView()
    sharing.anchor = view
    return view
  }

  func updateNSView(_ nsView: NSView, context: Context) {}
}
#endif
