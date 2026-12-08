import apfelkern
import AppKit
import BotAvatar
import Foundation
import Observation

/// The window's state and the actions that change it. Network work runs in tasks that report back
/// on the main actor; results from a replaced connection or a previous agent are dropped.
@MainActor @Observable
final class AppModel {
    var serverURL = "http://127.0.0.1:7337"
    var token = ""
    private(set) var client: APIClient?
    private(set) var generation = 0

    var agents: [Agent] = []
    /// Whether this connection's bot list has loaded, so pin changes can't drop pins for bots not yet seen.
    var agentsLoaded = false
    var route: Route? {
        didSet { if route != oldValue { updateChatAttention() } }
    }
    var workspaceRoute: Route?
    /// The page the Settings window should show next.
    var settingsTarget: SettingsTarget?
    var commandPaletteOpen = false
    var selectedAgentID = ""
    var selectionVersion = 0

    var snapshot: ChatSnapshot?
    var groupChats: [GroupChat] = [] {
        // The server's list replaces the whole list while no change is pending; optimistic edits happen
        // only while one is.
        didSet { if pendingMutations.isEmpty { groupChatsLoaded = true } }
    }
    /// Whether this connection's group list has loaded, for the same reason as `agentsLoaded`.
    var groupChatsLoaded = false
    /// The open group chat; empty while a bot chat or nothing is open.
    var selectedGroupID = ""
    /// The open group's chat and members' activity, without its messages, which live in `messages`.
    var groupSnapshot: GroupChatSnapshot?
    var groupDraft: GroupDraft?
    var groupStreamTask: Task<Void, Never>?
    var composerDrafts = ComposerDrafts()
    var groupArrivals = 0
    var runningAgentIDs: Set<String> = []
    @ObservationIgnored var backgroundChats: [String: (id: UUID, task: Task<Void, Never>)] = [:]
    var messages: [Message] = []
    /// Each bot's chat as last seen, shown at once when the owner comes back while the server catches up.
    var chatCache: [String: CachedChat] = [:]
    /// While the sidebar has focus, a chat it opens leaves focus there so the arrow keys keep moving.
    var sidebarFocused = false
    /// Raised to put the cursor in the open chat's composer.
    var composerFocusRequest = 0

    func focusComposer() { composerFocusRequest += 1 }
    var hasMore = false
    var oldestEntryID = ""
    var loadingOlder = false
    var expanded: Set<String> = []
    /// Nil until the server answers; the editor offers only what the server can run.
    var capabilities: ServerCapabilities?
    /// The selected bot's jobs, refreshed when the chat shows job activity.
    let jobBoard = JobBoard()
    let heldActionBoard = HeldActionBoard()
    let botRequestBoard = BotRequestBoard()
    let callRequestBoard = CallRequestBoard()
    var openCall: OpenCall?
    @ObservationIgnored var callOpenings = 0
    @ObservationIgnored var callPollInterval = Duration.seconds(2)
    let botSecretBoard = BotSecretBoard()
    let serverAccountBoard = ServerAccountBoard()
    let accountBoard = AccountBoard()
    let themeBoard = ThemeBoard()
    /// The account's pinned conversations, shown above the sidebar's sections.
    let pinBoard = PinBoard()
    let connectedServices = ConnectedServices()
    let changeBoard = ChangeBoard()
    let automationBoard = AutomationBoard()
    let activityBoard = ActivityBoard()
    let avatarBoard = AvatarBoard()
    let reasoningBoard = ReasoningBoard()
    let passkeyBoard = PasskeyBoard()
    var unread = UnreadCounts() {
        didSet { NSApp?.dockTile.badgeLabel = unread.badgeLabel }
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
    var attachmentImages: [String: NSImage] = [:]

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
    /// Set when the activity stream may have missed events; its next event reloads the bot list.
    @ObservationIgnored var activityNeedsReconcile = false
    @ObservationIgnored private var started = false
    @ObservationIgnored private let connectionMonitor = ConnectionMonitor()
    @ObservationIgnored var notifier = Notifier.shared
    /// Which chat the main window shows, for the server's push suppression, and which replies the owner saw.
    let chatAttention = ChatAttention()
    /// The main window is the active window of the active app.
    @ObservationIgnored var attentionActive = false {
        didSet { if attentionActive != oldValue { updateChatAttention() } }
    }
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

    init(environment: [String: String] = ProcessInfo.processInfo.environment, loadKeychain: Bool = true) {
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

    /// Runs once per launch; reopening the main window must not reload the chat or restart streams.
    func start() {
        guard !started else { return }
        started = true
        notifier.start(model: self)
        connectionMonitor.start { [weak self] in self?.reconnectStreams() }
        refresh()
        followActivity()
    }

    func botState(_ agent: Agent) -> BotState {
        if runningAgentIDs.contains(agent.id) { return .working }
        return agent.enabled ? .idle : .sleeping
    }
}

extension AppModel {
    // MARK: Requests

    func request(_ work: @escaping @MainActor (APIClient) async throws -> (@MainActor () -> Void)?) {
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
}

extension AppModel {
    // MARK: Settings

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
                    ? try await (browserSignIn ?? nativeSignIn.signIn)(rawURL, AppIdentity.bundleID) : token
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
            let outcome = await accountBoard.signOut(client: client) { await self.chatAttention.disconnect(client) }
            guard connectionAttempt == attempt else { return }
            Keychain.delete("server-token")
            token = ""
            applyConnection(APIClient(baseURL: client.baseURL, token: ""))
            route = nil
            showNotice(outcome.notice)
        }
    }

    func applyConnection(_ candidate: APIClient) {
        connectionAttempt += 1
        savingConnection = false
        cancelStream(preservingWork: false)
        resetRunningBots()
        generation += 1
        pendingMutations.removeAll()
        mutationRevision += 1
        resetPendingMessages()
        deletedFiles.removeAll()
        attachmentImages = [:]
        agents = []
        agentMemories = [:]
        sharedMemories = []
        sharedSkillBoard.reset()
        skillBulkBoard.reset()
        executions = []
        mcpServers = []
        providers = []
        models = []
        reasoningBoard.reset()
        capabilities = nil
        jobBoard.reset()
        heldActionBoard.reset()
        botRequestBoard.reset()
        callRequestBoard.reset()
        openCall = nil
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
        agentDraft = nil
        memoryDraft = nil
        automationBoard.reset()
        skillDraft = nil
        snapshot = nil
        leaveGroup()
    composerDrafts.removeAll()
        groupChats = []
        // After `groupChats = []`, whose reset would otherwise count as the list loading.
        groupChatsLoaded = false
        agentsLoaded = false
        pinBoard.reset()
        groupDraft = nil
        messages = []
        chatCache = [:]
        client = candidate
        updateChatAttention()
        activeRequests = 0
        loading = false
        errorText = ""
        selectedAgentID = ""
    }
}
