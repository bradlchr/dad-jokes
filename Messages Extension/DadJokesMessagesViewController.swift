import Messages
import SwiftUI

final class DadJokesMessagesViewController: MSMessagesAppViewController {
  private let host = UIHostingController(rootView: AnyView(
    Label("Dad Jokes", systemImage: "sparkles")
      .font(.headline)
      .padding(16)
  ))
  private var displayedMessageID: URL?
  private var stageIsOpen = false
  private var pendingStage: (() -> Void)?
  private static var stageRequest: (url: URL, expires: ContinuousClock.Instant)?

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .clear
    host.view.backgroundColor = .clear
    addChild(host)
    host.view.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(host.view)
    NSLayoutConstraint.activate([
      host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      host.view.topAnchor.constraint(equalTo: view.topAnchor),
      host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
    ])
    host.didMove(toParent: self)
  }

  override func willBecomeActive(with conversation: MSConversation) {
    super.willBecomeActive(with: conversation)
    if let message = conversation.selectedMessage, showCard(message, in: conversation) { return }
    if presentationStyle == .transcript {
      if conversation.selectedMessage != nil {
        host.rootView = AnyView(Text("Joke Unavailable").font(.headline).padding())
      }
    } else {
      showBrowser()
    }
  }

  override func didBecomeActive(with conversation: MSConversation) {
    super.didBecomeActive(with: conversation)
    if !stageIsOpen, let message = conversation.selectedMessage { _ = showCard(message, in: conversation) }
  }

  override func didResignActive(with conversation: MSConversation) {
    super.didResignActive(with: conversation)
    pendingStage = nil
    if stageIsOpen { closeStage() }
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    if presentationStyle == .transcript { loadTranscriptCard() }
  }

  override func didTransition(to presentationStyle: MSMessagesAppPresentationStyle) {
    super.didTransition(to: presentationStyle)
    if presentationStyle == .expanded, let pendingStage {
      self.pendingStage = nil
      pendingStage()
    } else if presentationStyle == .expanded, !stageIsOpen,
              let conversation = activeConversation, let message = conversation.selectedMessage {
      _ = showCard(message, in: conversation)
    } else if presentationStyle == .compact, stageIsOpen {
      closeStage()
    }
  }

  override func contentSizeThatFits(_ size: CGSize) -> CGSize {
    guard presentationStyle == .transcript else { return super.contentSizeThatFits(size) }
    loadViewIfNeeded()
    loadTranscriptCard()
    let width = min(size.width, 330)
    let fitted = host.sizeThatFits(in: CGSize(width: width, height: size.height))
    return CGSize(width: width, height: min(size.height, max(80, fitted.height)))
  }

  override func didSelect(_ message: MSMessage, conversation: MSConversation) {
    super.didSelect(message, conversation: conversation)
    if !showCard(message, in: conversation) { showBrowser() }
  }

  private func loadTranscriptCard() {
    if displayedMessageID == nil, let conversation = activeConversation, let message = conversation.selectedMessage {
      _ = showCard(message, in: conversation)
    }
  }

  private func showCard(_ message: MSMessage, in conversation: MSConversation, force: Bool = false) -> Bool {
    guard let url = message.url, let joke = JokeMessagePayload.read(url) else { return false }
    let canSave = !message.isPending && message.senderParticipantIdentifier != conversation.localParticipantIdentifier
    if presentationStyle != .transcript, let request = Self.stageRequest, request.url == url {
      Self.stageRequest = nil
      if request.expires > .now {
        displayedMessageID = url
        openStage(joke, canSave: canSave)
        return true
      }
    }
    if !force, url == displayedMessageID { return true }
    displayedMessageID = url
    stageIsOpen = false
    if presentationStyle == .transcript {
      host.rootView = AnyView(MessagesJokeCard(joke: joke, isInline: true, openStage: { [weak self] in
        Self.stageRequest = (url, .now.advanced(by: .seconds(5)))
        self?.requestPresentationStyle(.expanded)
      }, canSave: canSave).id(url))
      return true
    }
    host.rootView = AnyView(ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        MessagesJokeCard(joke: joke, openStage: { [weak self] in self?.openStage(joke, canSave: canSave) },
                         canSave: canSave)
        Button("Browse Library", systemImage: "books.vertical") { [weak self] in self?.showBrowser() }
          .buttonStyle(.bordered)
      }
      .frame(maxWidth: 520)
      .frame(maxWidth: .infinity)
      .padding(16)
    }.id(url))
    return true
  }

  private func showBrowser() {
    displayedMessageID = nil
    stageIsOpen = false
    host.rootView = AnyView(MessagesJokeBrowser(library: .load()) { [weak self] in
      self?.requestPresentationStyle(.expanded)
    } playOnStage: { [weak self] joke in
      self?.openStage(joke)
    } insert: { [weak self] joke in
      guard let self, let conversation = self.activeConversation else {
        throw CocoaError(.featureUnsupported)
      }
      try await self.insert(joke, into: conversation)
      if self.presentationStyle == .expanded { self.requestPresentationStyle(.compact) }
    })
  }

  private func openStage(_ joke: Joke, canSave: Bool = false) {
    if presentationStyle != .expanded {
      pendingStage = { [weak self] in self?.openStage(joke, canSave: canSave) }
      requestPresentationStyle(.expanded)
      return
    }
    stageIsOpen = true
    host.rootView = AnyView(MessagesStageView(joke: joke, canSave: canSave) { [weak self] in self?.closeStage() })
  }

  private func closeStage() {
    stageIsOpen = false
    if let conversation = activeConversation, let message = conversation.selectedMessage,
       showCard(message, in: conversation, force: true) { return }
    showBrowser()
  }

  private func insert(_ joke: Joke, into conversation: MSConversation) async throws {
    guard let url = JokeMessagePayload.makeURL(for: joke) else {
      let file = try SharedJokeFile(joke: joke).makeTemporaryFile()
      defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
      try await conversation.insertAttachment(file, withAlternateFilename: file.lastPathComponent)
      return
    }

    let layout = MSMessageTemplateLayout()
    let cover = ImageRenderer(content: MessagesJokeCard.Cover())
    cover.scale = 2
    let coverImage = cover.uiImage
    layout.image = coverImage ?? UIImage(named: "MessageMark")
    let action = joke.hasPunchline
      ? String(localized: "Reveal Punchline") : String(localized: "Open Joke")
    let setup = joke.isMature ? String(localized: "Sensitive Content") : joke.displaySetup
    layout.caption = setup.replacingOccurrences(of: "\n", with: " ")
    layout.subcaption = action

    let message = MSMessage()
    message.layout = layout
    message.summaryText = layout.caption
    message.accessibilityLabel = String(localized: "Dad Jokes. \(setup) \(action)")
    message.url = url
    try await conversation.insert(message)
  }
}
