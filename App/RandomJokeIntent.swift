import AppIntents
import Foundation

struct RandomJokeIntent: CustomIntentMigratedAppIntent {
  static let intentClassName = "RandomJokeIntent"
  static let title: LocalizedStringResource = "Tell Me a Dad Joke"
  static let description = IntentDescription("Get a random joke from your Dad Jokes library.")

  @Parameter(title: "Include Mature Jokes")
  var allowAdult: Bool?

  static var parameterSummary: some ParameterSummary {
    Summary("Tell me a dad joke") {
      \.$allowAdult
    }
  }

  func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
    let allowsMature = allowAdult ?? UserDefaults.standard.bool(forKey: "include-mature-jokes")
    let jokes = JokeLibrary.loadArchive().jokes.filter { allowsMature || !$0.isMature }
    let joke = jokes.randomElement() ?? JokeCatalog.daily(on: Date())
    return .result(value: joke.text, dialog: "\(joke.text)")
  }
}

struct DadJokesShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: RandomJokeIntent(),
      phrases: [
        "Get a dad joke from \(.applicationName)",
        "Tell me a joke with \(.applicationName)",
        "Ask \(.applicationName) for a joke"
      ],
      shortTitle: "Tell Me a Dad Joke",
      systemImageName: "mustache.fill"
    )
  }
}
