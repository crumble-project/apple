import Foundation
import Testing
@testable import apfelkern

@Test func providerCatalogDecodesCurrentServerCredentialStatus() async throws {
  let response = #"""
    [{"provider":"soma","name":"Soma","configured":true,"credentialType":"oauth",
      "apiKey":{"configured":true,"passwordManager":null,"reference":null},
      "baseUrl":null,"requiresBaseUrl":false}]
    """#
  try await withClient(handler: { request in
    #expect(request.url?.path == "/prefix/v1/providers")
    return StubResponse(body: Data(response.utf8))
  }) { client in
    let providers = try await client.providers()
    #expect(providers.map(\.provider) == ["soma"])
    #expect(providers.first?.configured == true)
  }
}

@Test func modelCatalogDecodesCurrentServerReasoningLevels() async throws {
  let response = #"""
    [{"provider":"soma","id":"default","name":"Default","contextWindow":200000,
      "reasoning":true,"thinkingLevels":["off","high","max"],"images":true}]
    """#
  try await withClient(handler: { request in
    #expect(request.url?.path == "/prefix/v1/models")
    let url = try #require(request.url)
    let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
    #expect(query?.first(where: { $0.name == "provider" })?.value == "soma")
    return StubResponse(body: Data(response.utf8))
  }) { client in
    let models = try await client.models(provider: "soma")
    #expect(models.first?.contextWindow == 200000)
    #expect(models.first?.thinkingLevels == [.off, .high, .max])
  }
}

@Test func mcpCatalogDecodesCurrentServerOAuthState() async throws {
  let response = #"""
    [{"id":"mcp","name":"Calendar","url":"https://calendar.invalid/mcp","enabled":true,
      "agentId":null,"oauthClientId":null,
      "token":{"configured":false,"passwordManager":null,"reference":null},
      "oauthClientSecret":{"configured":false,"passwordManager":null,"reference":null},
      "auth":"oauth","error":null,"authenticated":true}]
    """#
  try await withClient(handler: { request in
    #expect(request.url?.path == "/prefix/v1/mcp-servers")
    return StubResponse(body: Data(response.utf8))
  }) { client in
    let servers = try await client.mcpServers()
    #expect(servers.first?.name == "Calendar")
    #expect(servers.first?.auth == "oauth")
    #expect(servers.first?.authenticated == true)
  }
}

@Test func passwordManagerCatalogDecodesCurrentServerEnvelope() async throws {
  let response = #"""
    {"passwordManagers":[{"id":"1password","name":"1Password","connected":true,
      "connectedAt":"2026-07-01","usedBy":["mcp:calendar"]}]}
    """#
  try await withClient(handler: { request in
    #expect(request.url?.path == "/prefix/v1/password-managers")
    return StubResponse(body: Data(response.utf8))
  }) { client in
    let managers = try await client.passwordManagers()
    #expect(managers.map(\.name) == ["1Password"])
    #expect(managers.first?.connected == true)
  }
}

@Test func pushRegistrationDecodesCurrentServerDeliveryStatus() async throws {
  try await withClient(handler: { request in
    #expect(request.httpMethod == "PUT")
    #expect(request.url?.path == "/prefix/v1/push/devices/installation")
    #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
    let body = try requestJSON(request)
    #expect(body["platform"] == .string("ios"))
    #expect(body["transport"] == .string("apns"))
    #expect(body["environment"] == .string("development"))
    #expect(body["bundleId"] == .string("ng.crumbli.ios"))
    #expect(body["enabled"] == .bool(true))
    return StubResponse(body: Data(#"{"serverId":"server","remoteDelivery":true}"#.utf8))
  }) { client in
    let registration = try await client.registerPush("installation", device: PushDevice(
      platform: "ios", transport: "apns", token: "device", environment: "development", bundleId: "ng.crumbli.ios"))
    #expect(registration.serverId == "server")
    #expect(registration.remoteDelivery)
  }
}

@Test func eventSourcesDecodeCurrentServerEnvelope() async throws {
  let response = #"""
    {"sources":[{"id":"source","name":"Builds","createdAt":"2026-07-01","usedBy":2}]}
    """#
  try await withClient(handler: { request in
    #expect(request.url?.path == "/prefix/v1/event-sources")
    return StubResponse(body: Data(response.utf8))
  }) { client in
    let sources = try await client.eventSources()
    #expect(sources.map(\.id) == ["source"])
    #expect(sources.first?.name == "Builds")
  }
}

@Test func pushStatusDecodesCurrentServerTransports() async throws {
  try await withClient(handler: { request in
    #expect(request.url?.path == "/prefix/v1/push")
    return StubResponse(body: Data(#"{"serverId":"server","transports":{"apns":true,"fcm":false}}"#.utf8))
  }) { client in
    let status = try await client.pushStatus()
    #expect(status.serverId == "server")
    #expect(status.transports == ["apns": true, "fcm": false])
  }
}

@Test func webSettingsLinksMatchCurrentWebRoutes() {
  let client = APIClient(baseURL: "https://server.invalid/prefix", token: "")
  #expect(client.webSettingsURL(.providers)?.absoluteString == "https://server.invalid/settings/providers")
  #expect(client.webSettingsURL(.passwordManagers)?.path == "/settings/password-managers")
  #expect(client.webSettingsURL(.eventRelay)?.path == "/settings/event-relay")
}
