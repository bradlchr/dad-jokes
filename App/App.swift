import AppIntents
import AVFoundation
import SwiftUI

@main
struct DadJokesApp: App {
  @State private var library = JokeLibrary()
  @State private var store = JokeStore()
  @State private var countedOpening = false
  @Environment(\.scenePhase) private var scenePhase
  #if os(iOS)
  @AppStorage(MessagesJokeLibrary.maturityPreference) private var includesMature = false
  @AppStorage(StagePerformer.preferenceKey) private var favoritePerformer = StagePerformer.randomPreference
  #endif
  #if os(macOS)
  @AppStorage("joke-theme") private var theme: JokeTheme = .plum
  #endif

  init() {
    DadJokesShortcuts.updateAppShortcutParameters()
  }

  var body: some Scene {
    mainWindow
    #if os(macOS)
    Settings {
      NavigationStack {
        PreferencesView(library: library, theme: $theme)
      }
        .environment(\.categoryIcons, library.archive.categoryIcons ?? [:])
        .environment(\.originalCategoryNames, library.originalCategoryNames)
        .environment(store)
        .tint(theme.accent)
        .frame(minWidth: 460, idealWidth: 500, minHeight: 420, idealHeight: 475)
    }
    #endif
  }

  private var mainWindow: some Scene {
    WindowGroup {
      ContentView(library: library)
        .environment(\.categoryIcons, library.archive.categoryIcons ?? [:])
        .environment(\.originalCategoryNames, library.originalCategoryNames)
        .environment(store)
        .task { store.start() }
        .task { AVSpeechSynthesisProviderVoice.updateSpeechVoices() }
        .task {
          #if os(iOS)
          library.publishMessagesLibrary()
          #endif
          await library.recoverOriginalLibrary()
          library.narrationOptimizer.refresh(for: library)
        }
        #if os(iOS)
        .onChange(of: includesMature) { library.publishMessagesLibrary() }
        .onChange(of: favoritePerformer, initial: true) {
          MessagesStageSettings.publishFavorite(favoritePerformer)
        }
        #if arch(arm64)
        .task { KokoroModel.shareInstalledModel() }
        #endif
        #endif
        .onChange(of: scenePhase, initial: true) {
          if scenePhase == .background { countedOpening = false }
          if scenePhase == .active {
            #if os(iOS)
            library.importJokesSavedInMessages()
            #endif
            if !countedOpening {
              countedOpening = true
              JokeReview.shared.record(.opened)
            }
            library.migrateKnockKnockJokes()
            library.narrationOptimizer.refresh(for: library)
          }
        }
    }
    #if os(macOS)
    .defaultSize(width: 1000, height: 730)
    #endif
  }
}
