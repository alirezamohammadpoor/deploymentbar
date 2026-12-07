import Foundation

/// The optional GitHub token for CI checks, shared by Settings and the setup guide so both show
/// the same "Connected as @handle" state.
@MainActor
final class GitHubAccount: ObservableObject {
  static let shared = GitHubAccount()

  @Published private(set) var hasToken = false
  @Published private(set) var login: String?
  @Published private(set) var isValidating = false
  @Published private(set) var error: String?

  private let credentialStore = CredentialStore.shared
  private var didLoad = false

  /// Reads Keychain once, then looks up the handle for a token saved in an earlier run.
  func loadIfNeeded() {
    guard !didLoad else { return }
    didLoad = true
    guard let token = credentialStore.loadGitHubToken() else { return }
    hasToken = true
    Task {
      if let login = await GitHubValidator.fetchLogin(token: token), hasToken {
        self.login = login
      }
    }
  }

  func connect(token: String) {
    let token = token.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !token.isEmpty, !isValidating else { return }
    isValidating = true
    error = nil
    Task {
      if let fetched = await GitHubValidator.fetchLogin(token: token) {
        credentialStore.saveGitHubToken(token)
        login = fetched
        hasToken = true
      } else {
        error = "That token didn't work. Check it has the repo scope and isn't expired."
      }
      isValidating = false
    }
  }

  func clear() {
    credentialStore.clearGitHubToken()
    hasToken = false
    login = nil
    error = nil
  }

  #if DEBUG
  /// Screenshot harness only: no Keychain access.
  func setPreviewState(login: String?) {
    didLoad = true
    hasToken = login != nil
    self.login = login
  }
  #endif
}

/// Validates a GitHub token by fetching the authenticated user.
enum GitHubValidator {
  static func fetchLogin(token: String) async -> String? {
    guard let url = URL(string: "https://api.github.com/user") else { return nil }
    var request = URLRequest(url: url)
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
    guard let (data, response) = try? await URLSession.shared.data(for: request),
          let http = response as? HTTPURLResponse,
          (200...299).contains(http.statusCode),
          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let login = json["login"] as? String else {
      return nil
    }
    return login
  }
}
