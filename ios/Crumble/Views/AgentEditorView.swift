import apfelkern
import BotAvatar
import SwiftUI

struct AgentEditorView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @Binding var draft: AgentDraft
  @State var showingDesktop = false

  var body: some View {
    @Bindable var model = model
    NavigationStack {
      editorForm
        // Here and not on the list row, which unloads once the cover hides it and would end the cover.
        .fullScreenCover(isPresented: $showingDesktop) { BotDesktopView(agentID: draft.agentID) }
      .formStyle(.grouped)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(role: .cancel) {
            model.errorText = ""
            model.agentDraft = nil
            dismiss()
          }
        }
        ToolbarItem(placement: .confirmationAction) {
          if draft.botRequest != nil {
            Button("Approve") { model.saveAgentEditor() }.disabled(saveDisabled)
          } else {
            Button(role: .confirm) { model.saveAgentEditor() }.disabled(saveDisabled)
          }
        }
      }
      .navigationTitle(navigationTitle)
      .navigationBarTitleDisplayMode(.inline)
    }
    .botSecretSheets(active: true)
    .skillSheet(active: true)
    .task(id: draft.agentID) {
      if !draft.isNew {
        model.loadBotSecrets(agentID: draft.agentID)
        model.loadBotSkills(agentID: draft.agentID)
      }
    }
    .confirmationDialog("Delete agent?", isPresented: $model.confirmingDelete) {
      Button("Delete", role: .destructive) { model.deleteSelected() }
    } message: {
      Text("The agent, its chat, memories and automations will be removed.")
    }
  }
}

extension AgentEditorView {
  private var navigationTitle: String {
    if draft.botRequest != nil { return "Edit Bot Proposal" }
    return draft.isNew ? "New Agent" : "Edit Agent"
  }

  private var saveDisabled: Bool {
    guard let request = draft.botRequest else { return model.loading }
    return model.loading || !draft.canApprove || model.botRequestBoard.decision(for: request.id).sending
  }

  private var editorForm: some View {
    Form {
      desktopPreviewSection
      avatarSection
      SheetError()
      if let request = draft.botRequest { BotRequestEditorStatus(request: request) }
      Section {
        TextField("Agent name", text: $draft.name, prompt: Text("Agent name"))
          .accessibilityLabel("Agent name")
        TextField("Description", text: $draft.description, prompt: Text("What it helps with"))
      }
      modelSection
      inferenceSection
      Section {
        TextEditor(text: $draft.instructions)
          .font(.body)
          .frame(minHeight: 90)
      } header: {
        Text("Instructions")
      } footer: {
        Text("How the agent should behave in every chat.").foregroundStyle(.secondary)
      }
      if model.offersDesktop(for: draft) {
        Section("Bot desktop") { desktopModelFields }
      }
      Section("Web search") { webSearchProviderPicker }
      integrationsSection
      if !draft.isNew {
        BotSecretsSection(kind: .credential, agentID: draft.agentID)
        BotSecretsSection(kind: .login, agentID: draft.agentID)
      }
      if !draft.isNew {
        BotSkillsSection(title: "Skills", agentID: draft.agentID, agentName: draft.name)
      }
      if !draft.isNew {
        Section {
          Button("Duplicate Agent") { model.duplicateSelected() }
          Button("Delete Agent…", role: .destructive) { model.confirmingDelete = true }
        }
      }
    }
  }

  private var integrationsSection: some View {
    Section("Integrations") {
      let servers = model.usableServers(for: draft.agentID)
      if servers.isEmpty {
        Text("Add an MCP server under Integrations to use its tools here.").foregroundStyle(
          .secondary)
      }
      ForEach(servers) { server in
        Toggle(isOn: membership(\.mcpServers, server.id)) {
          Text(server.name)
          if server.agentId != nil { Text("Only this agent") }
        }
        .disabled(!server.enabled)
      }
    }
  }

  private var avatarSection: some View {
    Section {
      VStack(spacing: 8) {
        BotAvatarPicker(value: $draft.avatar)
        Text(draft.name.trimmingCharacters(in: .whitespaces).nilIfEmpty ?? "New Agent").font(
          .title2.bold())
      }
      .frame(maxWidth: .infinity)
    }
  }

  private var modelSection: some View {
    Section {
      if model.providerChoices.isEmpty {
        TextField(
          "Provider name",
          text: Binding(get: { draft.provider }, set: { model.changeEditorProvider($0) })
        )
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
      } else {
        Picker(
          "Provider",
          selection: Binding(get: { draft.provider }, set: { model.changeEditorProvider($0) })
        ) {
          ForEach(model.providerChoices, id: \.self) { Text($0).tag($0) }
        }
      }
      HStack {
        TextField("Model ID", text: $draft.model, prompt: Text("Model ID"))
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
        if !model.models.isEmpty {
          Menu {
            ForEach(model.models, id: \.id) { summary in
              Button(summary.id) { draft.model = summary.id }
            }
          } label: {
            Image(systemName: "list.bullet")
          }
          .accessibilityLabel("Choose a model")
        }
      }
    } header: {
      Text("Model")
    } footer: {
      Text(model.modelHint).foregroundStyle(.secondary)
    }
  }

  private var inferenceSection: some View {
    Section {
      ReasoningField(
        preview: model.reasoningBoard.preview(provider: draft.provider, model: draft.model, level: draft.thinking),
        thinking: $draft.thinking)
      LabeledContent("Temperature") {
        TextField("Optional, 0–2", text: $draft.temperature)
          .labelsHidden()
          .multilineTextAlignment(.trailing)
          .keyboardType(.decimalPad)
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
          .accessibilityLabel("Temperature, optional, from 0 to 2")
      }
      LabeledContent("Max output tokens") {
        TextField("Optional", text: $draft.maxOutput)
          .labelsHidden()
          .multilineTextAlignment(.trailing)
          .keyboardType(.numberPad)
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
          .accessibilityLabel("Maximum output tokens, optional")
      }
    } header: {
      Text("Inference")
    } footer: {
      Text(
        """
        Reasoning controls how much deliberation the model uses. Temperature must be between 0 and 2; \
        max output tokens must be a positive integer.
        """
      )
      .foregroundStyle(.secondary)
    }
    .task(id: [draft.provider, draft.model, draft.thinking]) {
      guard let client = model.client else { return }
      await model.reasoningBoard.load(
        provider: draft.provider, model: draft.model, level: draft.thinking, client: client)
    }
  }

  @ViewBuilder private var desktopPreviewSection: some View {
    let saved = model.agents.first { $0.id == draft.agentID }
    if let client = model.client, saved?.tools?.contains(DesktopJob.toolName) == true {
      Section("Desktop") {
        BotDesktopPreviewCard(
          preview: BotDesktopPreview(agentID: draft.agentID, client: client),
          open: { showingDesktop = true }
        )
        .listRowInsets(EdgeInsets())
      }
    }
  }

  @ViewBuilder private var desktopModelFields: some View {
    if model.providerChoices.isEmpty {
      TextField("Desktop job provider", text: $draft.desktopProvider, prompt: Text("Same as the agent"))
    } else {
      Picker("Desktop job provider", selection: $draft.desktopProvider) {
        Text("Same as the agent").tag("")
        ForEach(model.providerChoices, id: \.self) { Text($0).tag($0) }
      }
    }
    if !draft.desktopProvider.isEmpty {
      DesktopModelField(provider: draft.desktopProvider, client: model.client, model: $draft.desktopModel)
    }
  }

  private var webSearchProviderPicker: some View {
    Picker(selection: $draft.webSearchProvider) {
      Text("Account default").tag(WebSearchProvider?.none)
      ForEach(WebSearchProvider.allCases) { Text($0.name).tag(WebSearchProvider?.some($0)) }
    } label: {
      Text("Web search provider")
      Text("Manage the default and Exa key in Settings → Web search on the web.")
    }
  }

  private func membership(_ set: WritableKeyPath<AgentDraft, Set<String>>, _ id: String) -> Binding<
    Bool
  > {
    Binding(
      get: { draft[keyPath: set].contains(id) },
      set: { enabled in
        if enabled { draft[keyPath: set].insert(id) } else { draft[keyPath: set].remove(id) }
      }
    )
  }
}
