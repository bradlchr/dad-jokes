import Foundation
import UniformTypeIdentifiers
#if os(macOS)
import QuickLookUI
#else
import QuickLook
#endif

final class JokePreviewProvider: QLPreviewProvider, QLPreviewingController {
  func providePreview(for request: QLFilePreviewRequest) async throws -> QLPreviewReply {
    let url = request.fileURL
    let reply = QLPreviewReply(dataOfContentType: .html, contentSize: .zero) { reply in
      let file = try SharedJokeFile.read(url)
      let joke = try file.joke()
      let heading = String(localized: "A joke from Dad Jokes")
      let setup = joke.isMature ? String(localized: "This joke is marked mature.") : joke.displaySetup
      let openButton: String
      if let link = file.appLink {
        let title = Self.escape(String(localized: "Open in Dad Jokes"))
        openButton = "<a href=\"\(Self.escape(link.absoluteString))\">\(title)</a>"
      } else {
        openButton = ""
      }
      let tip = Self.escape(String(localized: "You can also open this attachment in Dad Jokes from the Share menu."))
      let logo: String
      if let artwork = Bundle(for: JokePreviewProvider.self).url(forResource: "Icon", withExtension: "png"),
         let data = try? Data(contentsOf: artwork) {
        reply.attachments = ["dad-jokes-icon": QLPreviewReplyAttachment(data: data, contentType: .png)]
        logo = "<img class=\"logo\" src=\"cid:dad-jokes-icon\" alt=\"\">"
      } else {
        logo = ""
      }
      return Data("""
      <!doctype html>
      <html lang="en"><head><meta charset="utf-8">
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <style>
      :root { color-scheme: light dark; }
      body { margin: 0; font: -apple-system-body; padding: 24px; }
      main { max-width: 38rem; margin: 2rem auto; }
      .logo { display: block; width: 72px; height: 72px; border-radius: 17px; margin-bottom: 1rem; }
      h1 { font-size: 1rem; margin-bottom: 1.5rem; }
      p { overflow-wrap: anywhere; }
      .setup { font: -apple-system-title1; white-space: pre-wrap; }
      a { display: inline-block; padding: .7rem 1rem; border-radius: .7rem; background: #4f2cb0; color: white; text-decoration: none; }
      </style></head><body><main>
      \(logo)
      <h1>\(Self.escape(heading))</h1>
      <p class="setup">\(Self.escape(setup))</p>
      \(openButton)
      <p>\(tip)</p>
      </main></body></html>
      """.utf8)
    }
    reply.title = String(localized: "Dad Joke")
    return reply
  }

  private static func escape(_ text: String) -> String {
    text.replacingOccurrences(of: "&", with: "&amp;")
      .replacingOccurrences(of: "<", with: "&lt;")
      .replacingOccurrences(of: ">", with: "&gt;")
      .replacingOccurrences(of: "\"", with: "&quot;")
  }
}
