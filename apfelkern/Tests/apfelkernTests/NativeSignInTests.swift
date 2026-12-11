import CryptoKit
import Foundation
import Testing
@testable import apfelkern

private func startItems(_ transaction: NativeSignInTransaction) throws -> [String: String] {
  let parts = try #require(URLComponents(url: transaction.startURL, resolvingAgainstBaseURL: false))
  return Dictionary(uniqueKeysWithValues: (parts.queryItems ?? []).map { ($0.name, $0.value ?? "") })
}

@Test(arguments: ["ng.crumbli.ios", "ng.crumbli.mac", "ng.crumbli.mac.dev"])
func nativeSignInUsesTheAllowedCallbackAndFreshState(scheme: String) throws {
  let first = try NativeSignInTransaction(baseURL: "https://crumble.test/prefix/", callbackScheme: scheme)
  let second = try NativeSignInTransaction(baseURL: "https://crumble.test", callbackScheme: scheme)
  let items = try startItems(first)
  #expect(first.startURL.path == "/prefix/api/auth/native/start")
  #expect(items["redirect_uri"] == scheme + ":/auth/callback")
  #expect(items.count == 3)
  #expect(items["state"]?.count == 43)
  #expect(items["code_challenge"]?.count == 43)
  #expect(items["state"] != (try startItems(second))["state"])
  #expect(items["code_challenge"] != (try startItems(second))["code_challenge"])
}

@Test func nativeSignInExchangesOnlyTheCodeAndMatchingPKCEVerifier() async throws {
  let transaction = try NativeSignInTransaction(baseURL: "https://crumble.test", callbackScheme: "ng.crumbli.ios")
  let expectedChallenge = try #require(startItems(transaction)["code_challenge"])
  try await withClient(handler: { request in
    #expect(request.httpMethod == "POST")
    #expect(request.url?.path == "/prefix/api/auth/native/exchange")
    #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
    let body = try requestJSON(request)
    guard case let .object(fields) = body, case let .string(verifier) = fields["codeVerifier"] else {
      Issue.record("Missing verifier")
      return StubResponse(status: 400, body: Data())
    }
    #expect(fields.count == 2)
    #expect(fields["code"] == .string("single-use-code"))
    #expect(verifier.count >= 43)
    let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString()
      .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "=", with: "")
    #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
    #expect(challenge == expectedChallenge)
    return StubResponse(body: Data(#"{"token":"crumble-session"}"#.utf8))
  }, test: { client in
    let state = try #require(startItems(transaction)["state"])
    let callback = try #require(URL(string: "ng.crumbli.ios:/auth/callback?code=single-use-code&state=\(state)"))
    let token = try await transaction.exchange(callback: callback, baseURL: client.baseURL, session: client.session)
    #expect(token == "crumble-session")
  })
}

@Test(arguments: [
  "ng.crumbli.mac:/auth/callback?code=c&state=STATE",
  "ng.crumbli.ios:/oauth/callback?code=c&state=STATE",
  "ng.crumbli.ios://host/auth/callback?code=c&state=STATE",
  "ng.crumbli.ios:/auth/callback?code=c&state=wrong",
  "ng.crumbli.ios:/auth/callback?code=&state=STATE",
  "ng.crumbli.ios:/auth/callback?code=c&state=STATE&state=STATE",
  "ng.crumbli.ios:/auth/callback?code=c&state=STATE&token=secret",
  "ng.crumbli.ios:/auth/callback?code=c&state=STATE#fragment",
  "ng.crumbli.ios:/auth%2Fcallback?code=c&state=STATE"
])
func nativeSignInRejectsInvalidCallbacksBeforeSending(callback: String) async throws {
  try await withClient(handler: { _ in
    Issue.record("Invalid callback reached the server")
    return StubResponse(status: 500, body: Data())
  }, test: { client in
    let transaction = try NativeSignInTransaction(baseURL: client.baseURL, callbackScheme: "ng.crumbli.ios")
    let state = try #require(startItems(transaction)["state"])
    let url = try #require(URL(string: callback.replacingOccurrences(of: "STATE", with: state)))
    await #expect(throws: URLError.self) {
      try await transaction.exchange(callback: url, baseURL: client.baseURL, session: client.session)
    }
  })
}

@Test func nativeExchangeRejectsAnEmptyToken() async throws {
  try await withClient(handler: { _ in StubResponse(body: Data(#"{"token":""}"#.utf8)) }, test: { client in
    await #expect(throws: AccountSignInError.noSession) {
      try await APIClient.exchangeNativeCode(baseURL: client.baseURL, code: "c", codeVerifier: "v", session: client.session)
    }
  })
}
