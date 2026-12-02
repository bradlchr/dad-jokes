import SwiftUI

struct JokeShareOptions: View {
  var joke: Joke
  @Environment(JokeSharing.self) private var sharing

  var body: some View {
    Button("Share as Text", systemImage: "text.quote") { sharing.present(joke, asFile: false) }
    Button("Share .dadjoke File", systemImage: "doc") { sharing.present(joke, asFile: true) }
  }
}
