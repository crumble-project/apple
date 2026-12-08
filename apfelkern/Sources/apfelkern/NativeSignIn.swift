import AuthenticationServices
import CryptoKit
import Foundation
import Security
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// One short-lived browser transaction. Neither the verifier nor an identity-provider token is persisted.
struct NativeSignInTransaction {
  let startURL: URL
  private let verifier: String
  private let state: String
  private let callback: URL

  init(baseURL: String, callbackScheme: String) throws {
    guard ["ng.crumbli.ios", "ng.crumbli.mac", "ng.crumbli.mac.dev"].contains(callbackScheme),
      let callback = URL(string: callbackScheme + ":/auth/callback"),
      var parts = URLComponents(string: APIClient(baseURL: baseURL, token: "").baseURL),
      ["http", "https"].contains(parts.scheme ?? ""), parts.host?.isEmpty == false,
      parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil
    else { throw URLError(.badURL) }
    verifier = try Self.random()
    state = try Self.random()
    self.callback = callback
    parts.path += "/api/auth/native/start"
    parts.queryItems = [
      URLQueryItem(name: "redirect_uri", value: callback.absoluteString),
      URLQueryItem(name: "state", value: state),
      URLQueryItem(name: "code_challenge", value: Self.base64URL(Data(SHA256.hash(data: Data(verifier.utf8)))))
    ]
    guard let url = parts.url else { throw URLError(.badURL) }
    startURL = url
  }

  func exchange(callback url: URL, baseURL: String, session: URLSession) async throws -> String {
    guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
      parts.scheme == callback.scheme, parts.host == nil, parts.percentEncodedPath == callback.path,
      parts.user == nil, parts.password == nil, parts.port == nil, parts.fragment == nil,
      let items = parts.queryItems, items.count == 2,
      items.filter({ $0.name == "state" }).count == 1,
      items.filter({ $0.name == "code" }).count == 1,
      items.first(where: { $0.name == "state" })?.value == state,
      let code = items.first(where: { $0.name == "code" })?.value, !code.isEmpty
    else { throw URLError(.badServerResponse) }
    return try await APIClient.exchangeNativeCode(baseURL: baseURL, code: code, codeVerifier: verifier, session: session)
  }

  private static func random() throws -> String {
    var bytes = [UInt8](repeating: 0, count: 32)
    guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
      throw URLError(.unknown)
    }
    return base64URL(Data(bytes))
  }

  private static func base64URL(_ data: Data) -> String {
    data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
      .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
  }
}

/// Retained by the app model for the entire browser presentation.
@MainActor
public final class NativeSignIn: NSObject, ASWebAuthenticationPresentationContextProviding {
  private var browser: ASWebAuthenticationSession?
  private var anchor: ASPresentationAnchor?

  public override init() { super.init() }

  public func cancel() { browser?.cancel() }

  public func signIn(baseURL: String, callbackScheme: String) async throws -> String {
    guard browser == nil else { throw URLError(.resourceUnavailable) }
    let transaction = try NativeSignInTransaction(baseURL: baseURL, callbackScheme: callbackScheme)
    #if os(macOS)
    anchor = NSApp.keyWindow ?? NSApp.mainWindow
    #else
    anchor = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
      .filter { $0.activationState == .foregroundActive }.flatMap(\.windows).first { $0.isKeyWindow }
    #endif
    guard anchor != nil else { throw URLError(.cannotLoadFromNetwork) }
    defer { browser = nil; anchor = nil }
    let callback: URL = try await withCheckedThrowingContinuation { continuation in
      let browser = ASWebAuthenticationSession(url: transaction.startURL, callbackURLScheme: callbackScheme) { url, error in
        if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
          continuation.resume(throwing: CancellationError())
        } else if let error {
          continuation.resume(throwing: error)
        } else if let url {
          continuation.resume(returning: url)
        } else {
          continuation.resume(throwing: URLError(.badServerResponse))
        }
      }
      self.browser = browser
      browser.presentationContextProvider = self
      if !browser.start() { continuation.resume(throwing: URLError(.cannotLoadFromNetwork)) }
    }
    return try await transaction.exchange(
      callback: callback, baseURL: baseURL, session: URLSession(configuration: .ephemeral))
  }

  public func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    // Set before starting the session and retained until completion; never creates a detached window.
    anchor!
  }
}
