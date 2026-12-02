import SwiftUI

struct MessagesSaveJokeButton: View {
  var joke: Joke
  @State private var isSaved = false
  @State private var showsError = false

  var body: some View {
    Group {
      if isSaved {
        Label("In Library", systemImage: "checkmark")
          .font(.subheadline.weight(.semibold))
          .frame(minHeight: 44)
      } else {
        Button(action: save) {
          Label("Add to Library", systemImage: "plus")
            .font(.subheadline.weight(.semibold))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
      }
    }
    .task(id: joke.id) {
      isSaved = MessagesSavedJokes.contains(joke) || MessagesJokeLibrary.load().hasCopy(of: joke)
    }
    .alert("Couldn’t Add the Joke", isPresented: $showsError) {
      Button("OK", role: .cancel) {}
    } message: {
      Text("Try adding this joke again.")
    }
  }

  private func save() {
    do {
      try MessagesSavedJokes.enqueue(joke)
      isSaved = true
      AccessibilityNotification.Announcement("Added to Library").post()
    } catch {
      showsError = true
    }
  }
}
