import apfelkern
import AuthenticationServices
import BotAvatar
import Foundation
import Observation
import SwiftUI
import UIKit

/// The window's state and the actions that change it. Network work runs in tasks that report back
/// on the main actor; results from a replaced connection or a previous agent are dropped.
@MainActor @Observable
final class AppModel {
  /// Localhost works in the simulator. On a physical iPhone use the Mac's LAN address.
  var serverURL = "http://127.0.0.1:7337"
  var token = ""
  private(set) var client: APIClient?
  private(set) var generation = 0

  var agents: [Agent] = [] {
    didSet { botsLoaded = true }
  }
  var capabilities: ServerCapabilities?
  var route: Route? {
    didSet { if route != oldValue { updateChatAttention() } }
  }
  var botDesktop: BotDesktopTarget?
  private(set) var selectedAgentID = ""
  var selectionVersion = 0

  var conversationSummaries: [Route: ConversationSummary] = [:]
  var groupChats: [GroupChat] = [] {
    didSet { groupsLoaded = true }
  }
  /// Whether this connection's bot and group lists have arrived. Pins are written whole, cut down to
  /// the conversations that exist, so writing before both lists load would drop every pin.
  private(set) var botsLoaded = false
  private(set) var groupsLoaded = false
  /// The open group chat; empty while a bot chat or nothing is open.
  var selectedGroupID = ""
  /// The open group's chat and members' activity, without its messages, which live in `messages`.
  var groupSnapshot: GroupChatSnapshot?
  var groupDraft: GroupDraft?
  var groupStreamTask: Task<Void, Never>?
  var composerDrafts = ComposerDrafts()
  /// The account's pinned conversations, which every app shares.
  let pinBoard = PinBoard()
  var groupArrivals = 0

  var snapshot: ChatSnapshot?
  var messages: [Message] = []
  var hasMore = false
  var oldestEntryID = ""
  var loadingOlder = false
  var expanded: Set<String> = []
  /// The selected bot's jobs, refreshed when the chat shows job activity.
  let jobBoard = JobBoard()
  let heldActionBoard = HeldActionBoard()
  let botRequestBoard = BotRequestBoard()
  let callRequestBoard = CallRequestBoard()
  var openedCall: OpenCall?
  let botSecretBoard = BotSecretBoard()
  let serverAccountBoard = ServerAccountBoard()
  let accountBoard = AccountBoard()
  let themeBoard = ThemeBoard()
  let connectedServices = ConnectedServices()
  let changeBoard = ChangeBoard()
  let automationBoard = AutomationBoard()
  let activityBoard = ActivityBoard()
  let avatarBoard = AvatarBoard()
  let reasoningBoard = ReasoningBoard()
  let passkeyBoard = PasskeyBoard()
  var unread = UnreadCounts() {
    didSet { if unread != oldValue { showUnreadBadge() } }
  }
  let botSkillBoard = BotSkillBoard()
  let sharedSkillBoard = SharedSkillBoard()
  let skillBulkBoard = SkillBulkBoard()

  var draft = "" {
    didSet {
      composerDrafts[selectedGroupID.isEmpty ? selectedAgentID : GroupChat.deliveryKey(selectedGroupID)] = draft
    }
  }
  var attachments: [PendingAttachment] = []
  var replyTo: Message?
  var sending = false
  var draftRequestID = ""
  var failedDraft = ""
  var failedReplyTo = ""
  var failedAttachments: [UUID] = []
  var delivery = BotChatDelivery()
  var deletedFiles = DeletedFiles()
  /// Sent images, keyed by chat and file ID; a new connection clears them.
  private(set) var attachmentImages: [String: UIImage] = [:]

  private var activeRequests = 0
  private(set) var pendingMutations: Set<String> = []
  private(set) var mutationRevision = 0
  var loading = false
  var errorText = ""
  var notice = ""
  var streamStatus = ""
  private(set) var savingConnection = false
  private var connectionAttempt = 0
  private let nativeSignIn = NativeSignIn()
  private var browserSignIn: (@MainActor (String, String) async throws -> String)?
  var streamTask: Task<Void, Never>?
  var activityTask: Task<Void, Never>?
  /// Prevents a chat request that was already in flight when the app backgrounded from
  /// reopening its SSE stream after suspension.
  var streamsSuspended = false
  var chatStreamVersion = 0
  var activityVersion = 0
  /// Which chat the scene shows, for the server's push suppression, and which replies the owner saw.
  let chatAttention = ChatAttention()
  /// The scene is in the foreground and active.
  @ObservationIgnored var attentionActive = false {
    didSet { if attentionActive != oldValue { updateChatAttention() } }
  }
  @ObservationIgnored var attentionGrace = UIBackgroundTaskIdentifier.invalid
  @ObservationIgnored var snapshotRevision = 0

  var agentMemories: [String: [Memory]] = [:]
  var memoryLoadVersion = 0
  var sharedMemories: [Memory] = []
  var executions: [Execution] = []
  var mcpServers: [MCPServer] = []
  var providers: [ProviderStatus] = []
  var models: [ModelSummary] = []

  var agentDraft: AgentDraft?
  var memoryDraft: MemoryDraft?
  var skillDraft: SkillDraft?
  var confirmingDelete = false

  init(
    environment: [String: String] = ProcessInfo.processInfo.environment, loadKeychain: Bool = true
  ) {
    if loadKeychain {
      composerDrafts = ComposerDrafts(defaults: .standard)
      if let saved = Keychain.read("server-url"), !saved.isEmpty { serverURL = saved }
      if let saved = Keychain.read("server-token") { token = saved }
    }
    if let url = environment["CRUMBLE_URL"]?.trimmingCharacters(in: .whitespaces), !url.isEmpty {
      serverURL = url.trimmingTrailingSlashes
    }
    if let envToken = environment["CRUMBLE_TOKEN"], !envToken.isEmpty { token = envToken }
    client = APIClient(baseURL: serverURL, token: token)
  }

  init(client: APIClient, browserSignIn: (@MainActor (String, String) async throws -> String)? = nil) {
    self.client = client
    self.browserSignIn = browserSignIn
  }

  var isSignedIn: Bool { client?.token.isEmpty == false && !serverAccountBoard.sessionEnded }

  var selectedAgent: Agent? { agents.first { $0.id == selectedAgentID } }
  var selectedGroup: GroupChat? { groupChats.first { $0.id == selectedGroupID } }

  func botState(_ agent: Agent) -> BotState {
    if !agent.enabled { return .sleeping }
    if agent.id == selectedAgentID, snapshot?.isRunning == true { return .working }
    return .idle
  }

  // MARK: Requests

  func request(
    _ work: @escaping @MainActor (APIClient) async throws -> (@MainActor () -> Void)?
  ) {
    guard let client else {
      errorText = "Connect to your server in Settings."
      return
    }
    let generation = generation
    activeRequests += 1
    loading = true
    errorText = ""
    Task {
      do {
        let apply = try await work(client)
        guard self.generation == generation else { return }
        finishRequest()
        apply?()
      } catch {
        guard self.generation == generation else { return }
        finishRequest()
        errorText = friendlyError(error)
      }
    }
  }

  private func finishRequest() {
    activeRequests = max(0, activeRequests - 1)
    loading = activeRequests > 0
  }

  /// Applies local intent immediately; failed requests restore only the affected record.
  func optimisticMutation(
    key: String,
    update: () -> Void,
    rollback: @escaping @MainActor () -> Void,
    work: @escaping @MainActor (APIClient) async throws -> (@MainActor () -> Void)?
  ) {
    guard let client else {
      errorText = "Connect to your server in Settings."
      return
    }
    guard pendingMutations.insert(key).inserted else { return }
    let generation = generation
    mutationRevision += 1
    update()
    activeRequests += 1
    loading = true
    errorText = ""
    Task {
      do {
        let confirm = try await work(client)
        guard self.generation == generation else { return }
        pendingMutations.remove(key)
        mutationRevision += 1
        finishRequest()
        confirm?()
      } catch {
        guard self.generation == generation else { return }
        pendingMutations.remove(key)
        mutationRevision += 1
        finishRequest()
        rollback()
        errorText = friendlyError(error)
      }
    }
  }

  func showNotice(_ text: String) {
    notice = text
    Task {
      try? await Task.sleep(for: .seconds(2.5))
      if notice == text { notice = "" }
    }
  }

  func clearDeletedSelection() {
    cancelStream()
    selectionVersion += 1
    selectedAgentID = ""
    snapshot = nil
    messages = []
    jobBoard.reset()
    heldActionBoard.reset()
    botRequestBoard.reset()
    resetCalls()
    botSecretBoard.reset()
    botSkillBoard.reset()
    if case .agent = route {
      if UIDevice.current.userInterfaceIdiom != .phone, let next = agents.first {
        selectAgent(next.id)
      } else {
        route = nil
      }
    }
  }
  func updateSelectedAgent(_ id: String) {
    selectedAgentID = id
  }

  func cacheAttachmentImage(_ image: UIImage, key: String) {
    attachmentImages[key] = image
  }
}

extension AppModel {
  // MARK: Settings

  func applyConnection(_ candidate: APIClient) {
    connectionAttempt += 1
    savingConnection = false
    cancelStream()
    generation += 1
    pendingMutations.removeAll()
    mutationRevision += 1
    resetPendingMessages()
    deletedFiles.removeAll()
    attachmentImages = [:]
    agents = []
    capabilities = nil
    jobBoard.reset()
    heldActionBoard.reset()
    botRequestBoard.reset()
    resetCalls()
    botSecretBoard.reset()
    serverAccountBoard.reset()
    themeBoard.reset()
    connectedServices.reset()
    changeBoard.reset()
    activityBoard.reset()
    avatarBoard.reset()
    passkeyBoard.reset()
    unread.clear()
    botSkillBoard.reset()
    botDesktop = nil
    agentMemories = [:]
    sharedMemories = []
    sharedSkillBoard.reset()
    skillBulkBoard.reset()
    executions = []
    mcpServers = []
    providers = []
    models = []
    reasoningBoard.reset()
    agentDraft = nil
    memoryDraft = nil
    automationBoard.reset()
    skillDraft = nil
    snapshot = nil
    leaveGroup()
  composerDrafts.removeAll()
    if case .group = route { route = nil }
    groupChats = []
    groupDraft = nil
    messages = []
    client = candidate
    // Clearing the lists above marks them loaded; this connection's lists haven't arrived yet.
    botsLoaded = false
    groupsLoaded = false
    pinBoard.reset()
    updateChatAttention()
    Notifier.shared.connectionChanged()
    activeRequests = 0
    loading = false
    errorText = ""
    selectedAgentID = ""
  }

  func saveSettings() {
    guard !savingConnection, !accountBoard.isSigningOut else { return }
    let rawURL = serverURL.trimmingCharacters(in: .whitespaces).trimmingTrailingSlashes
    let token = token.trimmingCharacters(in: .whitespaces)
    guard let url = URL(string: rawURL), url.host() != nil, ["http", "https"].contains(url.scheme ?? "") else {
      errorText = "Enter a valid server URL."
      return
    }
    let needsSignIn = !isSignedIn || rawURL != client?.baseURL
    savingConnection = true
    errorText = ""
    let generation = generation
    connectionAttempt += 1
    let attempt = connectionAttempt
    Task {
      defer { if connectionAttempt == attempt { savingConnection = false } }
      do {
        guard self.generation == generation, connectionAttempt == attempt else { return }
        let token = needsSignIn
          ? try await (browserSignIn ?? nativeSignIn.signIn)(rawURL, "ng.crumbli.ios") : token
        guard self.generation == generation, connectionAttempt == attempt else { return }
        let candidate = APIClient(baseURL: rawURL, token: token, session: client?.session ?? .shared)
        _ = try await candidate.agents()
        // A replaced connection or sign-out must not resurrect this session.
        guard self.generation == generation, connectionAttempt == attempt else { return }
        try Keychain.write("server-token", value: token)
        try Keychain.write("server-url", value: rawURL)
        self.token = token
        accountBoard.finish()
        applyConnection(candidate)
        showNotice("Connected")
        refresh()
        followActivity()
      } catch is CancellationError {
        // Closing the browser leaves the installed connection untouched.
      } catch {
        guard self.generation == generation, connectionAttempt == attempt else { return }
        errorText = friendlyError(error)
      }
    }
  }

  func signOut() {
    guard let client, !accountBoard.isSigningOut else { return }
    connectionAttempt += 1
    let attempt = connectionAttempt
    nativeSignIn.cancel()
    savingConnection = false
    Task {
      let outcome = await accountBoard.signOut(client: client) {
        await self.chatAttention.disconnect(client)
        await Notifier.shared.releaseConnection()
      }
      guard connectionAttempt == attempt else { return }
      Keychain.delete("server-token")
      token = ""
      applyConnection(APIClient(baseURL: client.baseURL, token: ""))
      route = nil
      showNotice(outcome.notice)
    }
  }
}
