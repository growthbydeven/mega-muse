import SwiftUI
import WebKit
import AppKit

// Muse Bridge — one window, two Muse accounts, a shared hub between them.
// Honest design: Muse accounts have no API to message each other, so this app
// is the bridge Dev drives: two separate signed-in sessions side by side,
// one-click relay with a log, a task board, and a shared folder both
// accounts can be pointed at (best inside Google Drive, connected to both).

let brandBlue = Color(red: 0.0, green: 0.514, blue: 0.980)   // #0083FA
let brandNavy = Color(red: 0.0, green: 0.125, blue: 0.239)   // #00203D

enum SharedFolder {
    static var url: URL {
        if let saved = UserDefaults.standard.string(forKey: "sharedFolderPath"), !saved.isEmpty {
            return URL(fileURLWithPath: saved)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Documents/Muse Bridge Shared")
    }
    static func set(_ url: URL) {
        UserDefaults.standard.set(url.path, forKey: "sharedFolderPath")
    }
}

// MARK: - One signed-in Muse session

final class WebStore: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    let webView: WKWebView
    let label: String
    @Published var currentURL: String = "https://muse.ai"
    @Published var isLoading: Bool = false
    @Published var lastLoaded: String = ""
    @Published var zoom: Double = 0.85

    init(label: String, storeIdentifier: UUID) {
        self.label = label
        let config = WKWebViewConfiguration()
        // Separate persistent data store per pane = separate cookies/login.
        // This is what lets two different Muse accounts stay signed in at once.
        config.websiteDataStore = WKWebsiteDataStore(forIdentifier: storeIdentifier)
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        self.webView = WKWebView(frame: .zero, configuration: config)
        super.init()
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        let savedZoom = UserDefaults.standard.double(forKey: "zoom-\(label)")
        zoom = savedZoom > 0 ? savedZoom : 0.85
        webView.magnification = CGFloat(zoom)
        goHome()
    }

    func goHome() {
        if let url = URL(string: "https://muse.ai") {
            webView.load(URLRequest(url: url))
        }
    }
    func reload() { webView.reload() }
    func setZoom(_ value: Double) {
        zoom = min(1.5, max(0.5, value))
        webView.magnification = CGFloat(zoom)
        UserDefaults.standard.set(zoom, forKey: "zoom-\(label)")
    }
    func zoomIn() { setZoom(zoom + 0.1) }
    func zoomOut() { setZoom(zoom - 0.1) }
    func back() { if webView.canGoBack { webView.goBack() } }
    func openExternal() {
        if let url = webView.url { NSWorkspace.shared.open(url) }
    }

    // Try to drop relayed text straight into the chat box. If the page
    // refuses, the text is already on the clipboard for Cmd+V.
    func insertIntoChatBox(_ text: String, completion: @escaping (Bool) -> Void) {
        guard let data = try? JSONSerialization.data(withJSONObject: [text]),
              let json = String(data: data, encoding: .utf8) else {
            completion(false); return
        }
        let script = """
        (function(){
          var t = \(json)[0];
          var el = document.querySelector('textarea') ||
                   document.querySelector('[contenteditable="true"]') ||
                   document.querySelector('div[role="textbox"]');
          if (!el) return false;
          el.focus();
          var ok = document.execCommand('insertText', false, t);
          if (!ok && el.tagName === 'TEXTAREA') {
            el.value = (el.value ? el.value + '\\n' : '') + t;
            el.dispatchEvent(new Event('input', {bubbles:true}));
            ok = true;
          }
          return ok;
        })()
        """
        webView.evaluateJavaScript(script) { result, _ in
            completion((result as? Bool) ?? false)
        }
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        isLoading = true
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoading = false
        let url = webView.url?.absoluteString ?? ""
        currentURL = url
        let stamp = ISO8601DateFormatter().string(from: Date())
        lastLoaded = stamp
        // Small status file so the shared folder shows both panes are alive.
        let folder = SharedFolder.url
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent(".status-\(label).txt")
        let title = webView.title ?? ""
        try? "pane=\(label)\ntitle=\(title)\nurl=\(url)\nloaded=\(stamp)\n".write(to: file, atomically: true, encoding: .utf8)
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        isLoading = false
    }
    // Sign-in popups get a real popup window sharing this pane's session,
    // so the login page can talk back to the page that opened it.
    private var popupWindow: NSWindow?
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        let popup = WKWebView(frame: NSRect(x: 0, y: 0, width: 560, height: 720), configuration: configuration)
        popup.navigationDelegate = self
        popup.uiDelegate = self
        let window = NSWindow(contentRect: popup.frame,
                              styleMask: [.titled, .closable, .resizable],
                              backing: .buffered, defer: false)
        window.title = "Sign in — Agent \(label)"
        window.contentView = popup
        window.center()
        window.makeKeyAndOrderFront(nil)
        popupWindow = window
        return popup
    }
    func webViewDidClose(_ webView: WKWebView) {
        popupWindow?.close()
        popupWindow = nil
        self.webView.reload()
    }
}

struct WebPaneView: NSViewRepresentable {
    let store: WebStore
    func makeNSView(context: Context) -> WKWebView { store.webView }
    func updateNSView(_ nsView: WKWebView, context: Context) {}
}

// MARK: - Tasks + shared folder state

struct BridgeTask: Codable, Identifiable {
    var id: String = UUID().uuidString
    var title: String
    var assignee: String   // "A" or "B"
    var status: String     // Todo / Doing / Done
    var created: String = ISO8601DateFormatter().string(from: Date())
}

final class AgentPane: ObservableObject, Identifiable {
    let id: String
    let label: String
    let store: WebStore
    @Published var name: String {
        didSet { UserDefaults.standard.set(name, forKey: "agentName-\(label)") }
    }
    init(label: String, uuid: String, defaultName: String) {
        self.id = label
        self.label = label
        self.store = WebStore(label: label, storeIdentifier: UUID(uuidString: uuid)!)
        let saved = UserDefaults.standard.string(forKey: "agentName-\(label)")
            ?? UserDefaults.standard.string(forKey: label == "A" ? "agentAName" : label == "B" ? "agentBName" : "")
        self.name = (saved?.isEmpty == false) ? saved! : defaultName
    }
    static func make(_ label: String) -> AgentPane {
        switch label {
        case "A": return AgentPane(label: "A", uuid: "A3333333-3333-4333-8333-333333333333", defaultName: "Super Dela")
        case "B": return AgentPane(label: "B", uuid: "B4444444-4444-4444-8444-444444444444", defaultName: "Zeta")
        case "C": return AgentPane(label: "C", uuid: "C5555555-5555-4555-8555-555555555555", defaultName: "Agent C")
        default: return AgentPane(label: "D", uuid: "D6666666-6666-4666-8666-666666666666", defaultName: "Agent D")
        }
    }
}

final class AppState: ObservableObject {
    static let shared = AppState()
    @Published var tasks: [BridgeTask] = []
    @Published var logText: String = ""
    @Published var statusMessage: String = "Ready." {
        didSet {
            statusWork?.cancel()
            guard statusMessage != "Ready." else { return }
            let work = DispatchWorkItem { [weak self] in self?.statusMessage = "Ready." }
            statusWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0, execute: work)
        }
    }
    private var statusWork: DispatchWorkItem?
    @Published var folderPath: String = SharedFolder.url.path
    @Published var tab: String = "Relay"
    @Published var relayText: String = ""
    @Published var newTask: String = ""
    @Published var newTaskAssignee: String = "A"
    @Published var showSidebar: Bool = false
    @Published var agents: [AgentPane] = []

    func addAgent() {
        let labels = ["A", "B", "C", "D"]
        guard agents.count < labels.count else { return }
        let next = labels[agents.count]
        withAnimation(.spring(response: 0.4, dampingFraction: 1.0)) {
            agents.append(AgentPane.make(next))
        }
        UserDefaults.standard.set(agents.count, forKey: "agentCount")
        statusMessage = "Agent \(next) added. Sign in on that pane."
    }
    func removeAgent(_ agent: AgentPane) {
        guard agents.count > 1 else { return }
        withAnimation(.spring(response: 0.4, dampingFraction: 1.0)) {
            agents.removeAll { $0.id == agent.id }
        }
        UserDefaults.standard.set(agents.count, forKey: "agentCount")
        statusMessage = "\(agent.name) removed. Its login is kept if you add it back."
    }

    init() {
        let count = min(4, max(2, UserDefaults.standard.integer(forKey: "agentCount") == 0 ? 2 : UserDefaults.standard.integer(forKey: "agentCount")))
        agents = ["A", "B", "C", "D"].prefix(count).map { AgentPane.make($0) }
        ensureSharedFolder()
        loadTasks()
        refreshLog()
    }

    func ensureSharedFolder() {
        let folder = SharedFolder.url
        folderPath = folder.path
        let fm = FileManager.default
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let templates: [(String, String)] = [
            ("README.md", """
            # Muse Bridge — Shared Folder

            This folder is the shared hub between Dev's two Muse accounts.

            Best setup: keep this folder inside Google Drive, and connect the
            same Google Drive to BOTH Muse accounts. Then both agents can read
            and write these same files. A folder only on this Mac is visible to
            Dev and this app, not to the cloud agents.

            Files:
            - SHARED-MEMORY.md — facts both agents should know
            - MESSAGE-QUEUE.md — messages waiting for the other agent
            - TASK-BOARD.md — who is doing what (kept in sync by the app)
            - relay-log.md — every relayed message, so nothing is lost
            """),
            ("SHARED-MEMORY.md", "# Shared Memory\n\nFacts both agents should know. Add one line per fact.\n\n"),
            ("MESSAGE-QUEUE.md", "# Message Queue\n\nMessages waiting for the other agent. Clear each one when handled.\n\n"),
            ("TASK-BOARD.md", "# Task Board\n\nNo tasks yet.\n"),
            ("relay-log.md", "# Relay Log\n\n"),
        ]
        for (name, body) in templates {
            let file = folder.appendingPathComponent(name)
            if !fm.fileExists(atPath: file.path) {
                try? body.write(to: file, atomically: true, encoding: .utf8)
            }
        }
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.message = "Choose the shared folder. Best: a folder inside Google Drive, connected to both Muse accounts."
        if panel.runModal() == .OK, let url = panel.url {
            SharedFolder.set(url)
            ensureSharedFolder()
            loadTasks()
            refreshLog()
            statusMessage = "Shared folder set: \(url.path)"
        }
    }

    func openFolder() {
        ensureSharedFolder()
        NSWorkspace.shared.open(SharedFolder.url)
    }

    // Tasks
    private var tasksFile: URL { SharedFolder.url.appendingPathComponent("tasks.json") }

    func loadTasks() {
        if let data = try? Data(contentsOf: tasksFile),
           let decoded = try? JSONDecoder().decode([BridgeTask].self, from: data) {
            tasks = decoded
        } else {
            tasks = []
        }
    }

    func saveTasks() {
        ensureSharedFolder()
        if let data = try? JSONEncoder().encode(tasks) {
            try? data.write(to: tasksFile)
        }
        var md = "# Task Board\n\n"
        if tasks.isEmpty { md += "No tasks yet.\n" }
        for t in tasks {
            md += "- [\(t.status == "Done" ? "x" : " ")] (\(t.assignee)) \(t.title) — \(t.status)\n"
        }
        try? md.write(to: SharedFolder.url.appendingPathComponent("TASK-BOARD.md"),
                      atomically: true, encoding: .utf8)
    }

    func addTask(title: String, assignee: String) {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        tasks.insert(BridgeTask(title: clean, assignee: assignee, status: "Todo"), at: 0)
        saveTasks()
        appendLog(direction: "Task → Agent \(assignee)", text: clean)
    }

    func cycleStatus(_ task: BridgeTask) {
        guard let i = tasks.firstIndex(where: { $0.id == task.id }) else { return }
        switch tasks[i].status {
        case "Todo": tasks[i].status = "Doing"
        case "Doing": tasks[i].status = "Done"
        default: tasks[i].status = "Todo"
        }
        saveTasks()
    }

    func deleteTask(_ task: BridgeTask) {
        tasks.removeAll { $0.id == task.id }
        saveTasks()
    }

    // Relay log
    func appendLog(direction: String, text: String) {
        ensureSharedFolder()
        let file = SharedFolder.url.appendingPathComponent("relay-log.md")
        let stamp = DateFormatter.localizedString(from: Date(), dateStyle: .medium, timeStyle: .short)
        let entry = "\n## \(stamp) — \(direction)\n\n\(text)\n"
        if let handle = try? FileHandle(forWritingTo: file) {
            handle.seekToEndOfFile()
            if let data = entry.data(using: .utf8) { handle.write(data) }
            try? handle.close()
        } else {
            try? ("# Relay Log\n" + entry).write(to: file, atomically: true, encoding: .utf8)
        }
        refreshLog()
    }

    func refreshLog() {
        let file = SharedFolder.url.appendingPathComponent("relay-log.md")
        logText = (try? String(contentsOf: file, encoding: .utf8)) ?? "No relay log yet."
    }

    func copyToClipboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    func setupPrompt(agent: String, other: String) -> String {
        """
        You are Agent \(agent) in my Muse Bridge setup. I run two Muse accounts side by side in one app: you (Agent \(agent)) and Agent \(other) on the other account. Muse accounts cannot message each other directly, so we share one hub folder called "Muse Bridge Shared" in my Google Drive, connected to both accounts.

        Please remember this setup:
        1. Before starting work I assign you, check the shared folder: SHARED-MEMORY.md for facts, MESSAGE-QUEUE.md for messages from Agent \(other), and TASK-BOARD.md for your tasks.
        2. When you finish something Agent \(other) needs, add a short note to MESSAGE-QUEUE.md and any lasting fact to SHARED-MEMORY.md.
        3. Keep TASK-BOARD.md updated for your tasks: Todo, Doing, Done.
        4. If the shared folder is not connected yet, tell me plainly and ask me to connect Google Drive to this account.
        5. Never invent what the other agent said. Only trust the shared files and what I paste to you.
        """
    }
}

// MARK: - UI

// Minimal glass: native Liquid Glass where available, soft material otherwise.
struct GlassBar: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.glassEffect(.regular, in: Rectangle())
        } else {
            content.background(.ultraThinMaterial)
        }
    }
}
struct GlassShape: ViewModifier {
    let radius: CGFloat
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.glassEffect(.regular, in: RoundedRectangle(cornerRadius: radius))
        } else {
            content.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: radius))
        }
    }
}
extension View {
    func glassBar() -> some View { modifier(GlassBar()) }
    func glassCard(_ radius: CGFloat = 20) -> some View { modifier(GlassShape(radius: radius)) }
    func glassPrimary() -> AnyView {
        if #available(macOS 26.0, *) {
            return AnyView(self.buttonStyle(.glassProminent).tint(brandBlue))
        } else {
            return AnyView(self.buttonStyle(.borderedProminent).tint(brandBlue))
        }
    }
}


struct PaneHeader: View {
    let title: String
    @Binding var name: String
    @ObservedObject var store: WebStore
    var onRemove: (() -> Void)? = nil
    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(store.isLoading ? Color.orange : brandBlue).frame(width: 9, height: 9)
                .opacity(store.isLoading ? 0.45 : 1)
                .animation(store.isLoading ? .easeInOut(duration: 0.7).repeatForever(autoreverses: true) : .default, value: store.isLoading)
            Text(title).font(.subheadline.weight(.semibold)).foregroundColor(.secondary)
            TextField("Name this agent", text: $name)
                .textFieldStyle(.plain).font(.subheadline.weight(.medium)).frame(width: 140)
            Spacer()
            Button { store.back() } label: { Image(systemName: "chevron.left") }
                .help("Back").accessibilityLabel("Back")
            Button { store.reload() } label: { Image(systemName: "arrow.clockwise") }
                .help("Reload").accessibilityLabel("Reload")
            Button { store.goHome() } label: { Image(systemName: "house") }
                .help("Muse home").accessibilityLabel("Muse home")
            Button { store.openExternal() } label: { Image(systemName: "arrow.up.right") }
                .help("Open in browser").accessibilityLabel("Open in browser")
            if let onRemove {
                Button { onRemove() } label: { Image(systemName: "xmark") }
                    .help("Remove agent").accessibilityLabel("Remove agent")
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
    }
}

struct ContentView: View {
    @StateObject private var state = AppState.shared
    private var agentAName: String { state.agents.first?.name ?? "Agent A" }
    private var agentBName: String { state.agents.count > 1 ? state.agents[1].name : "Agent B" }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(nsColor: .windowBackgroundColor),
                                    brandBlue.opacity(0.07),
                                    Color(nsColor: .windowBackgroundColor)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()

            VStack(spacing: 8) {
                toolbar
                GeometryReader { geo in
                    let columns = columnCount(width: geo.size.width)
                    let rows = Int(ceil(Double(state.agents.count) / Double(columns)))
                    let cardHeight = (geo.size.height - CGFloat(rows - 1) * 12) / CGFloat(rows)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: columns), spacing: 12) {
                        ForEach(state.agents) { agent in
                            paneCard(agent: agent)
                                .frame(height: cardHeight)
                                .transition(.scale(scale: 0.96).combined(with: .opacity))
                        }
                    }
                    .animation(.spring(response: 0.4, dampingFraction: 1.0), value: state.agents.count)
                }
                composer
            }
            .padding(.horizontal, 12)
            .padding(.top, 6)
            .padding(.bottom, 12)
            .ignoresSafeArea(.container, edges: .top)

            if state.showSidebar {
                HStack {
                    Spacer()
                    sidebar
                        .frame(width: 340)
                        .padding(.vertical, 14)
                        .glassCard(24)
                        .shadow(color: .black.opacity(0.14), radius: 24, y: 8)
                        .padding(.trailing, 14)
                        .padding(.vertical, 54)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
        }
        .frame(minWidth: 1100, minHeight: 700)
        .animation(.spring(response: 0.38, dampingFraction: 1.0), value: state.showSidebar)
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            Color.clear.frame(width: 64, height: 1)
            Spacer()
            HStack(spacing: 8) {
                Circle().fill(brandBlue).frame(width: 9, height: 9)
                Text("Muse Bridge").font(.subheadline.weight(.semibold))
                Text(state.agents.map(\.name).joined(separator: "  ·  "))
                    .font(.subheadline).foregroundColor(.secondary)
            }
            .padding(.horizontal, 14).padding(.vertical, 6)
            .glassCard(999)
            Spacer()
            HStack(spacing: 4) {
                if state.agents.count < 4 {
                    Button { state.addAgent() } label: { Image(systemName: "plus") }
                        .help("Add agent").accessibilityLabel("Add agent")
                }
                Button { state.openFolder() } label: { Image(systemName: "folder") }
                    .help("Open shared folder").accessibilityLabel("Open shared folder")
                Button {
                    withAnimation(.spring(response: 0.38, dampingFraction: 1.0)) { state.showSidebar.toggle() }
                } label: { Image(systemName: "sidebar.right") }
                .help("Panel (Cmd+Shift+H)")
                .keyboardShortcut("h", modifiers: [.command, .shift])
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .glassCard(999)
        }
    }

    private func columnCount(width: CGFloat) -> Int {
        switch state.agents.count {
        case 1: return 1
        case 2: return width > 760 ? 2 : 1
        case 3: return 3
        default: return width > 1100 ? 2 : 1
        }
    }

    private func paneCard(agent: AgentPane) -> some View {
        VStack(spacing: 0) {
            PaneHeader(title: agent.label,
                       name: Binding(get: { agent.name }, set: { agent.name = $0 }),
                       store: agent.store,
                       onRemove: state.agents.count > 1 ? { state.removeAgent(agent) } : nil)
            WebPaneView(store: agent.store)
        }
        .background(Color(nsColor: .textBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.primary.opacity(0.08), lineWidth: 1))
        .shadow(color: .black.opacity(0.10), radius: 18, y: 6)
    }

    private var composer: some View {
            HStack(spacing: 10) {
                Button {
                    state.relayText = NSPasteboard.general.string(forType: .string) ?? state.relayText
                } label: { Image(systemName: "doc.on.clipboard") }
                .help("Paste").accessibilityLabel("Paste")
                TextField("Relay a message or task…", text: $state.relayText)
                    .textFieldStyle(.plain).font(.body)
                ForEach(state.agents) { agent in
                    Button(agent.name) { relay(to: agent); state.relayText = "" }
                        .glassPrimary()
                }
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 16).padding(.vertical, 10)
            .frame(maxWidth: 860)
            .glassCard(999)
            .shadow(color: .black.opacity(0.12), radius: 20, y: 6)
            .overlay(alignment: .top) {
                if state.statusMessage != "Ready." {
                    Text(state.statusMessage)
                        .font(.footnote).foregroundColor(.secondary)
                        .padding(.horizontal, 14).padding(.vertical, 6)
                        .glassCard(999)
                        .offset(y: -42)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 1.0), value: state.statusMessage)
    }

    private var sidebar: some View {
        VStack(spacing: 10) {
            Picker("", selection: $state.tab) {
                Text("Relay").tag("Relay")
                Text("Tasks").tag("Tasks")
                Text("Setup").tag("Setup")
                Text("Log").tag("Log")
            }
            .pickerStyle(.segmented)
            .padding(.top, 10)
            .animation(.spring(response: 0.3, dampingFraction: 1.0), value: state.tab)

            Group {
                if state.tab == "Relay" { relayTab }
                else if state.tab == "Tasks" { tasksTab }
                else if state.tab == "Setup" { setupTab }
                else { logTab }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
    }

    private var relayTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Relay a message or task").font(.headline).foregroundColor(brandNavy)
            Text("Paste or type here, then send it to the other agent. It is copied, logged, and dropped into that agent's chat box when the page allows it. If not, click that chat box and press Cmd+V.")
                .font(.footnote).foregroundColor(.secondary)
            TextEditor(text: $state.relayText)
                .font(.body)
                .frame(minHeight: 180)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.secondary.opacity(0.35)))
            HStack {
                Button("Paste") {
                    state.relayText = NSPasteboard.general.string(forType: .string) ?? state.relayText
                }
                Button("Clear") { state.relayText = "" }
                Spacer()
            }
            ForEach(state.agents) { agent in
                Button("Relay to \(agent.name)") { relay(to: agent) }
                    .glassPrimary()
            }
        }
    }

    private func relay(to agent: AgentPane) {
        let text = state.relayText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            state.statusMessage = "Type or paste something first."
            return
        }
        let wrapped = "[Relay via Muse Bridge]\n\n\(text)"
        state.copyToClipboard(wrapped)
        state.appendLog(direction: "Dev → \(agent.name)", text: text)
        agent.store.insertIntoChatBox(wrapped) { ok in
            state.statusMessage = ok
                ? "Relayed to \(agent.name) and logged. Review it in the chat box, then press Enter there."
                : "Copied and logged. Click \(agent.name)'s chat box and press Cmd+V, then Enter."
        }
    }

    private var tasksTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Task board").font(.headline).foregroundColor(brandNavy)
            Text("Assign work to A or B. Saved in the shared folder as TASK-BOARD.md.")
                .font(.footnote).foregroundColor(.secondary)
            TextField("New task…", text: $state.newTask)
                .textFieldStyle(.roundedBorder)
                .onSubmit { addTask() }
            HStack {
                Picker("For", selection: $state.newTaskAssignee) {
                    Text(agentAName).tag("A")
                    Text(agentBName).tag("B")
                }
                .pickerStyle(.segmented)
                Button("Add task") { addTask() }
                    .glassPrimary()
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(state.tasks) { task in
                        HStack(alignment: .top, spacing: 8) {
                            Button(task.status) { state.cycleStatus(task) }
                                .buttonStyle(.bordered)
                                .tint(task.status == "Done" ? .green : brandBlue)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(task.title)
                                    .strikethrough(task.status == "Done")
                                Text(task.assignee == "A" ? agentAName : agentBName)
                                    .font(.caption).foregroundColor(.secondary)
                            }
                            Spacer()
                            Button { state.deleteTask(task) } label: { Image(systemName: "xmark") }
                                .buttonStyle(.borderless)
                        }
                        .padding(8)
                        .background(Color(nsColor: .controlBackgroundColor))
                        .cornerRadius(12)
                        .shadow(color: .black.opacity(0.06), radius: 4, y: 1)
                    }
                    if state.tasks.isEmpty {
                        Text("No tasks yet. Add the first one above.")
                            .font(.footnote).foregroundColor(.secondary)
                    }
                }
            }
        }
    }

    private func addTask() {
        state.addTask(title: state.newTask, assignee: state.newTaskAssignee)
        if !state.newTask.trimmingCharacters(in: .whitespaces).isEmpty {
            state.statusMessage = "Task added for Agent \(state.newTaskAssignee). Relay it from the Relay tab when ready."
        }
        state.newTask = ""
    }

    private var setupTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("One-time setup").font(.headline).foregroundColor(brandNavy)
                Text("1. Sign in on the left with Muse account 1, and on the right with account 2. Each side keeps its own login.\n\n2. For a truly shared hub, move the shared folder into Google Drive (button below), then connect that same Google Drive to BOTH Muse accounts.\n\n3. Copy each setup prompt below and paste it once into that agent's chat. That teaches both agents to check the shared files.\n\n4. Name your agents at the top of each pane, for example EA and Research.")
                    .font(.footnote)
                Button("Choose shared folder…") { state.chooseFolder() }
                Button("Open shared folder") { state.openFolder() }
                Divider()
                Button("Copy setup prompt for \(agentAName)") {
                    state.copyToClipboard(state.setupPrompt(agent: "A (\(agentAName))", other: "B (\(agentBName))"))
                    state.statusMessage = "Setup prompt copied. Paste it into \(agentAName)'s chat once."
                }
                .glassPrimary()
                Button("Copy setup prompt for \(agentBName)") {
                    state.copyToClipboard(state.setupPrompt(agent: "B (\(agentBName))", other: "A (\(agentAName))"))
                    state.statusMessage = "Setup prompt copied. Paste it into \(agentBName)'s chat once."
                }
                .glassPrimary()
                Divider()
                Text("Honest limits").font(.headline).foregroundColor(brandNavy)
                Text("Muse accounts cannot message each other directly — there is no API for that. This app is the bridge you drive: both accounts in one window, relay with a log, one task board, one shared folder. Nothing is sent anywhere without you pressing a button. If a sign-in page refuses the in-app browser, use “Open in browser” to sign in there, or sign in with an email code in the pane.")
                    .font(.footnote).foregroundColor(.secondary)
            }
            .padding(.bottom, 12)
        }
    }

    private var logTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Relay log").font(.headline).foregroundColor(brandNavy)
                Spacer()
                Button("Refresh") { state.refreshLog() }
            }
            ScrollView {
                Text(state.logText)
                    .font(.footnote)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
        }
    }
}

@main
struct MuseBridgeApp: App {
    var body: some Scene {
        WindowGroup("Muse Bridge") {
            ContentView()
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1440, height: 900)
        .commands {
            CommandMenu("Bridge") {
                Button("Relay") { AppState.shared.tab = "Relay" }
                    .keyboardShortcut("1", modifiers: .command)
                Button("Tasks") { AppState.shared.tab = "Tasks" }
                    .keyboardShortcut("2", modifiers: .command)
                Button("Setup") { AppState.shared.tab = "Setup" }
                    .keyboardShortcut("3", modifiers: .command)
                Button("Log") { AppState.shared.tab = "Log"; AppState.shared.refreshLog() }
                    .keyboardShortcut("4", modifiers: .command)
                Divider()
                Button("Open Shared Folder") { AppState.shared.openFolder() }
                    .keyboardShortcut("o", modifiers: [.command, .shift])
            }
        }
    }
}
