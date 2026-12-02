import SwiftUI

struct MessagesJokeBrowser: View {
  var library: MessagesJokeLibrary
  var expand: () -> Void
  var playOnStage: (Joke) -> Void
  var insert: (Joke) async throws -> Void

  @State private var filter = MessagesJokeFilter()
  @State private var selection: Joke?
  @State private var isInserting = false
  @State private var didFail = false
  @FocusState private var isSearchFocused: Bool

  private var categories: [String] {
    Set(library.jokes.flatMap(\.categories)).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
  }

  var body: some View {
    Group {
      if let selection {
        preview(selection)
      } else {
        VStack(spacing: 0) {
          searchBar
          Divider()
          results
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(.background)
    .onChange(of: isSearchFocused) { _, focused in
      if focused { expand() }
    }
    .alert("Couldn’t Add Joke", isPresented: $didFail) {
      Button("OK", role: .cancel) { }
    } message: {
      Text("Try adding the joke to the message again.")
    }
  }

  private var searchBar: some View {
    HStack(spacing: 8) {
      HStack(spacing: 8) {
        Image(systemName: "magnifyingglass")
          .foregroundStyle(.secondary)
          .accessibilityHidden(true)
        TextField("Search jokes", text: $filter.query)
          .focused($isSearchFocused)
          .submitLabel(.search)
          .onSubmit { isSearchFocused = false }
        if !filter.query.isEmpty {
          Button { filter.query = "" } label: {
            Label("Clear Search", systemImage: "xmark.circle.fill")
              .labelStyle(.iconOnly)
              .frame(minWidth: 44, minHeight: 44)
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .foregroundStyle(.secondary)
        }
      }
      .padding(.horizontal, 10)
      .frame(minHeight: 44)
      .background(.fill.tertiary, in: .rect(cornerRadius: 12))

      Menu {
        Toggle("Favorites Only", systemImage: "heart", isOn: $filter.favoritesOnly)
        Menu("Category") {
          Picker("Category", selection: $filter.category) {
            Text("All Categories").tag(nil as String?)
            ForEach(categories, id: \.self) { name in Text(name).tag(Optional(name)) }
          }
        }
        Menu("Joke Type") {
          Picker("Joke Type", selection: $filter.format) {
            ForEach(MessagesJokeFilter.Format.allCases, id: \.self) { format in
              Text(format.title).tag(format)
            }
          }
        }
        if filter.hasFilters {
          Button("Clear Filters", systemImage: "xmark") {
            filter = MessagesJokeFilter(query: filter.query)
          }
        }
      } label: {
        Label("Filter Jokes", systemImage: filter.hasFilters ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
          .labelStyle(.iconOnly)
          .font(.title2)
          .frame(width: 44, height: 44)
          .contentShape(Rectangle())
      }
      .accessibilityValue(filter.hasFilters ? Text("Filters applied") : Text("All jokes"))
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 8)
  }

  private var results: some View {
    let matches = filter.matches(library)
    return ScrollView {
      if matches.isEmpty {
        if library.jokes.isEmpty {
          ContentUnavailableView("Your Library Is Empty", systemImage: "books.vertical",
                                 description: Text("Add a joke in Dad Jokes to share it here."))
        } else {
          ContentUnavailableView("No Matching Jokes", systemImage: "magnifyingglass",
                                 description: Text("Try another search or change your filters."))
        }
      } else {
        LazyVStack(spacing: 0) {
          ForEach(matches) { joke in
            Button {
              isSearchFocused = false
              selection = joke
            } label: {
              jokeRow(joke)
            }
            .buttonStyle(.plain)
            Divider()
          }
        }
        .padding(.horizontal, 16)
      }
    }
    .scrollDismissesKeyboard(.interactively)
    .frame(maxWidth: .infinity)
  }

  private func jokeRow(_ joke: Joke) -> some View {
    HStack(spacing: 10) {
      VStack(alignment: .leading, spacing: 3) {
        Text(joke.kind == .knockKnock ? joke.displaySetup.replacingOccurrences(of: "\n", with: " ") : joke.setup)
          .font(.system(.body, design: .serif, weight: .semibold))
          .lineLimit(2)
        if joke.isMature {
          Text("Sensitive Content")
            .font(.caption)
            .foregroundStyle(.secondary)
        } else if let category = joke.categories.first {
          Text(category)
            .font(.caption)
            .foregroundStyle(.secondary)
        }
      }
      Spacer(minLength: 0)
      if library.favorites.contains(joke.id) {
        Image(systemName: "heart.fill")
          .foregroundStyle(.tint)
          .accessibilityLabel("Favorite")
      }
      Image(systemName: "chevron.right")
        .font(.caption.weight(.semibold))
        .foregroundStyle(.tertiary)
        .accessibilityHidden(true)
    }
    .padding(.vertical, 9)
    .frame(minHeight: 44)
    .contentShape(Rectangle())
  }

  private func preview(_ joke: Joke) -> some View {
    VStack(spacing: 4) {
      HStack {
        Button("Library", systemImage: "chevron.left") { selection = nil }
          .frame(minHeight: 44)
        Spacer(minLength: 8)
        Button {
          isInserting = true
          Task {
            defer { isInserting = false }
            do {
              try await insert(joke)
              selection = nil
            } catch {
              didFail = true
            }
          }
        } label: {
          if isInserting {
            ProgressView().accessibilityLabel("Adding Joke")
          } else if JokeMessagePayload.makeURL(for: joke) != nil {
            Text("Add to Message")
          } else {
            Text("Add as File")
          }
        }
        .buttonStyle(.borderedProminent)
        .disabled(isInserting)
      }
      .padding(.horizontal, 16)

      ScrollView {
        MessagesJokeCard(joke: joke, openStage: { playOnStage(joke) })
          .frame(maxWidth: 480)
          .frame(maxWidth: .infinity)
          .padding(.horizontal, 16)
          .padding(.bottom, 12)
      }
    }
    .disabled(isInserting)
  }
}
