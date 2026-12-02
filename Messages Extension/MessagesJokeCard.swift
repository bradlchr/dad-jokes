import SwiftUI

struct MessagesJokeCard: View {
  var joke: Joke
  var isInline = false
  var openStage: (() -> Void)?
  var canSave = false

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var showsSensitiveContent = false
  @State private var revealed = false
  @ScaledMetric(relativeTo: .body) private var markSize = 28

  private static let ink = Color(red: 0.19, green: 0.10, blue: 0.32)
  private static let paper = Color(red: 1, green: 0.86, blue: 0.51)

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Self.brand(size: isInline ? min(markSize, 24) : markSize)
      if joke.isMature && !showsSensitiveContent {
        Text("This joke is marked as sensitive.")
          .font(.subheadline)
        cardButton("Show Joke", systemImage: "eye") { showsSensitiveContent = true }
      } else if joke.hasPunchline {
        jokeFaces
        cardButton(revealed ? "Back to Setup" : "Reveal Punchline",
                   systemImage: revealed ? "arrow.uturn.backward" : "sparkles") { reveal(!revealed) }
      } else {
        jokeText(joke.displaySetup)
      }
      if !joke.isMature || showsSensitiveContent {
        if let openStage {
          Button("Play on Stage", systemImage: "play.fill", action: openStage)
            .font(.subheadline.weight(.semibold))
            .frame(minHeight: 44, alignment: .leading)
            .buttonStyle(.plain)
        }
        if canSave {
          MessagesSaveJokeButton(joke: joke)
        }
      }
    }
    .padding(isInline ? 14 : 20)
    .frame(maxWidth: .infinity, alignment: .leading)
    .foregroundStyle(Self.ink)
    .background(Self.paper, in: .rect(cornerRadius: isInline ? 15 : 24))
  }

  private var jokeFaces: some View {
    ZStack(alignment: .topLeading) {
      jokeText(joke.displaySetup)
        .opacity(revealed ? 0 : 1)
        .accessibilityHidden(revealed)
      jokeText(joke.punchline)
        .opacity(revealed ? 1 : 0)
        .accessibilityHidden(!revealed)
    }
  }

  private func jokeText(_ text: String) -> some View {
    Text(text)
      .font(.system(isInline ? .body : .title2, design: .serif, weight: .bold))
      .lineLimit(isInline ? 5 : nil)
      .fixedSize(horizontal: false, vertical: true)
  }

  private func cardButton(_ title: LocalizedStringResource, systemImage: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Label { Text(title) } icon: { Image(systemName: systemImage) }
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, 13)
        .frame(minHeight: 44)
        .foregroundStyle(Self.paper)
        .background(Self.ink, in: .capsule)
    }
    .buttonStyle(.plain)
  }

  private func reveal(_ value: Bool) {
    withAnimation(reduceMotion ? nil : .snappy(duration: 0.24)) { revealed = value }
    AccessibilityNotification.Announcement(value ? joke.punchline : joke.displaySetup).post()
  }

  private static func brand(size: CGFloat) -> some View {
    HStack(spacing: 7) {
      Image("MessageMark")
        .resizable()
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: size * 0.24))
        .accessibilityHidden(true)
      Text("Dad Jokes")
        .font(.subheadline.weight(.heavy))
        .accessibilityAddTraits(.isHeader)
    }
  }

  struct Cover: View {
    var body: some View {
      Text("Dad Jokes")
        .font(.system(.title3, design: .serif, weight: .heavy))
        .padding(.leading, 44)
        .frame(width: 300, height: 68, alignment: .leading)
        .foregroundStyle(MessagesJokeCard.ink)
        .background(MessagesJokeCard.paper)
    }
  }
}
