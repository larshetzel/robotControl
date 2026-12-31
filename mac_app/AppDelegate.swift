import AVFoundation
import Cocoa
import Network
import WebKit

private enum Station: String, CaseIterable {
    case fr3Dual = "fr3_dual"
    case myCobot = "mycobot_320"
    case so101 = "so101"

    var title: String {
        switch self {
        case .fr3Dual: return "FR3 Dual-Arm"
        case .myCobot: return "myCobot 320 Pi"
        case .so101: return "SO-101"
        }
    }

    var port: Int {
        switch self {
        case .fr3Dual, .myCobot: return 8010
        case .so101: return 8000
        }
    }

    var isFairino: Bool {
        self != .so101
    }

    var fairinoStationKey: String? {
        switch self {
        case .fr3Dual: return "fairino_dual"
        case .myCobot: return "mycobot_320"
        case .so101: return nil
        }
    }
}

private enum BackendID {
    case fairino
    case lerobot

    var port: Int {
        switch self {
        case .fairino: return 8010
        case .lerobot: return 8000
        }
    }

    var readyToken: String {
        switch self {
        case .fairino: return "FAIRINO_READY="
        case .lerobot: return "SO101_READY="
        }
    }

    var folderName: String {
        switch self {
        case .fairino: return "fairinoControl"
        case .lerobot: return "lerobot"
        }
    }
}

private final class StationButton: NSButton {
    let station: Station
    let dot = NSView()
    private let label = NSTextField(labelWithString: "")
    private var isSelectedStation = false

    init(station: Station, target: AnyObject?, action: Selector?) {
        self.station = station
        super.init(frame: .zero)
        self.target = target
        self.action = action
        self.title = ""
        isBordered = false
        wantsLayer = true
        layer?.cornerRadius = 3
        layer?.borderWidth = 1
        translatesAutoresizingMaskIntoConstraints = false

        dot.wantsLayer = true
        dot.layer?.cornerRadius = 3.5
        dot.layer?.backgroundColor = NSColor(white: 0.35, alpha: 1.0).cgColor
        dot.translatesAutoresizingMaskIntoConstraints = false
        addSubview(dot)

        label.stringValue = station.title
        label.font = .systemFont(ofSize: 11.5, weight: .medium)
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 26),
            dot.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 9),
            dot.centerYAnchor.constraint(equalTo: centerYAnchor),
            dot.widthAnchor.constraint(equalToConstant: 7),
            dot.heightAnchor.constraint(equalToConstant: 7),
            label.leadingAnchor.constraint(equalTo: dot.trailingAnchor, constant: 6),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        updateAppearance()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setSelected(_ selected: Bool) {
        isSelectedStation = selected
        updateAppearance()
    }

    func setDotColor(_ color: NSColor) {
        dot.layer?.backgroundColor = color.cgColor
    }

    private func updateAppearance() {
        if isSelectedStation {
            layer?.backgroundColor = NSColor(white: 0.94, alpha: 1.0).cgColor
            layer?.borderColor = NSColor(white: 0.94, alpha: 1.0).cgColor
            label.font = .systemFont(ofSize: 11.5, weight: .semibold)
            label.textColor = .black
        } else {
            layer?.backgroundColor = NSColor(white: 0.08, alpha: 1.0).cgColor
            layer?.borderColor = NSColor(white: 0.20, alpha: 1.0).cgColor
            label.font = .systemFont(ofSize: 11.5, weight: .medium)
            label.textColor = NSColor(white: 0.78, alpha: 1.0)
        }
    }
}

private final class ToolbarLinkButton: NSButton {
    init(title: String, target: AnyObject?, action: Selector?) {
        super.init(frame: .zero)
        self.title = title
        self.target = target
        self.action = action
        isBordered = false
        wantsLayer = true
        layer?.cornerRadius = 3
        layer?.borderWidth = 1
        layer?.borderColor = NSColor(white: 0.20, alpha: 1.0).cgColor
        layer?.backgroundColor = NSColor(white: 0.06, alpha: 1.0).cgColor
        translatesAutoresizingMaskIntoConstraints = false
        attributedTitle = NSAttributedString(
            string: title,
            attributes: [
                .font: NSFont.systemFont(ofSize: 11, weight: .medium),
                .foregroundColor: NSColor(white: 0.80, alpha: 1.0),
            ]
        )
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 24),
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: NSSize {
        let base = super.intrinsicContentSize
        return NSSize(width: base.width + 16, height: 24)
    }
}

@main
final class AppDelegate: NSObject, NSApplicationDelegate, WKUIDelegate, WKNavigationDelegate, WKScriptMessageHandler {
    private var window: NSWindow!
    private var splitView: NSSplitView!
    private var fairinoWebView: WKWebView!
    private var lerobotWebView: WKWebView!
    private var stationButtons: [Station: StationButton] = [:]
    private var splitButton: ToolbarLinkButton!
    private var statusLabel: NSTextField!

    private var fairinoProcess: Process?
    private var lerobotProcess: Process?
    private var fairinoOutput = ""
    private var lerobotOutput = ""
    private var fairinoLoaded = false
    private var lerobotLoaded = false
    private var fairinoExternal = false
    private var lerobotExternal = false
    private var pendingFairinoStation: String?

    private var activeStation: Station = .fr3Dual
    private var isSplitMode = false
    private var healthTimer: Timer?
    private var cameraAuth = "unknown"
    private var bonjourService: NetService?
    private var pathMonitor: NWPathMonitor?
    private var lastNetworkKey = ""

    private let activeStationKey = "robotControl.activeStation"
    private let splitModeKey = "robotControl.splitMode"

    static func main() {
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        application.setActivationPolicy(.regular)
        application.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let saved = UserDefaults.standard.string(forKey: activeStationKey),
           let station = Station(rawValue: saved) {
            activeStation = station
        }
        isSplitMode = UserDefaults.standard.bool(forKey: splitModeKey)
        installMenu()
        createWindow()
        updateStationUI()
        requestCameraAndStartBackends()
        publishBonjourService()
        startNetworkMonitor()
        startHealthTimer()
        NSApp.activate(ignoringOtherApps: true)
    }

    private func startNetworkMonitor() {
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let key = "\(path.status)-\(path.availableInterfaces.map(\.name).joined(separator: ","))"
            DispatchQueue.main.async {
                guard let self, key != self.lastNetworkKey else { return }
                self.lastNetworkKey = key
                if path.status == .satisfied {
                    self.publishBonjourService()
                }
            }
        }
        monitor.start(queue: DispatchQueue(label: "com.larshetzellabs.robotcontrol.net"))
        pathMonitor = monitor
    }

    private func publishBonjourService() {
        bonjourService?.stop()
        let name = Host.current().localizedName ?? "robotControl Mac"
        let service = NetService(domain: "local.", type: "_robotcontrol._tcp.", name: name, port: Int32(BackendID.fairino.port))
        let txt = NetService.data(fromTXTRecord: [
            "fairino": "\(BackendID.fairino.port)".data(using: .utf8)!,
            "lerobot": "\(BackendID.lerobot.port)".data(using: .utf8)!,
        ])
        service.setTXTRecord(txt)
        service.publish()
        bonjourService = service
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationWillTerminate(_ notification: Notification) {
        healthTimer?.invalidate()
        pathMonitor?.cancel()
        bonjourService?.stop()
        stopBackend(fairinoProcess, port: BackendID.fairino.port, external: fairinoExternal)
        stopBackend(lerobotProcess, port: BackendID.lerobot.port, external: lerobotExternal)
    }

    // MARK: - Window & UI

    private func createWindow() {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1460, height: 960),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "robotControl — LarsHetzelLabs"
        window.backgroundColor = .black
        window.minSize = NSSize(width: 1024, height: 700)
        window.center()

        let root = NSView()
        root.wantsLayer = true
        root.layer?.backgroundColor = NSColor.black.cgColor
        window.contentView = root

        let topBar = buildTopBar()
        root.addSubview(topBar)

        let divider = NSView()
        divider.wantsLayer = true
        divider.layer?.backgroundColor = NSColor(white: 0.14, alpha: 1.0).cgColor
        divider.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(divider)

        splitView = NSSplitView()
        splitView.isVertical = true
        splitView.dividerStyle = .thin
        splitView.wantsLayer = true
        splitView.layer?.backgroundColor = NSColor.black.cgColor
        splitView.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(splitView)

        fairinoWebView = makeWebView()
        lerobotWebView = makeWebView()
        splitView.addArrangedSubview(fairinoWebView)
        splitView.addArrangedSubview(lerobotWebView)

        NSLayoutConstraint.activate([
            topBar.topAnchor.constraint(equalTo: root.topAnchor),
            topBar.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            topBar.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            topBar.heightAnchor.constraint(equalToConstant: 44),

            divider.topAnchor.constraint(equalTo: topBar.bottomAnchor),
            divider.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            divider.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            divider.heightAnchor.constraint(equalToConstant: 1),

            splitView.topAnchor.constraint(equalTo: divider.bottomAnchor),
            splitView.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            splitView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            splitView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
        ])

        fairinoWebView.loadHTMLString(
            placeholderHTML(title: "FR3 DUAL-ARM / MYCOBOT 320 PI", detail: "Starting backend on port 8010 …"),
            baseURL: nil
        )
        lerobotWebView.loadHTMLString(
            placeholderHTML(title: "SO-101", detail: "Starting backend on port 8000 …"),
            baseURL: nil
        )

        window.makeKeyAndOrderFront(nil)
    }

    private func buildTopBar() -> NSView {
        let bar = NSView()
        bar.wantsLayer = true
        bar.layer?.backgroundColor = NSColor(red: 0.02, green: 0.02, blue: 0.02, alpha: 1.0).cgColor
        bar.translatesAutoresizingMaskIntoConstraints = false

        let brand = NSTextField(labelWithString: "")
        brand.attributedStringValue = NSAttributedString(
            string: "LARSHETZELLABS",
            attributes: [
                .font: NSFont.systemFont(ofSize: 13, weight: .heavy),
                .foregroundColor: NSColor.white,
                .kern: 0.52,
            ]
        )
        brand.translatesAutoresizingMaskIntoConstraints = false

        let leftStack = NSStackView(views: [brand])
        leftStack.orientation = .horizontal
        leftStack.spacing = 8
        leftStack.alignment = .centerY
        leftStack.translatesAutoresizingMaskIntoConstraints = false

        var stationViews: [NSView] = []
        for station in Station.allCases {
            let button = StationButton(station: station, target: self, action: #selector(stationButtonClicked(_:)))
            stationButtons[station] = button
            stationViews.append(button)
        }
        let stationStack = NSStackView(views: stationViews)
        stationStack.orientation = .horizontal
        stationStack.spacing = 5
        stationStack.alignment = .centerY
        stationStack.translatesAutoresizingMaskIntoConstraints = false

        splitButton = ToolbarLinkButton(title: "Split", target: self, action: #selector(toggleSplitMode))
        stationStack.addArrangedSubview(splitButton)

        statusLabel = NSTextField(labelWithString: "Starting …")
        statusLabel.font = .monospacedSystemFont(ofSize: 10.5, weight: .regular)
        statusLabel.textColor = NSColor(white: 0.50, alpha: 1.0)
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        let showBtn = ToolbarLinkButton(title: "Show", target: self, action: #selector(openShow))
        let kinBtn = ToolbarLinkButton(title: "Kinematics", target: self, action: #selector(openKinematics))
        let questBtn = ToolbarLinkButton(title: "Quest", target: self, action: #selector(openQuest))

        let stopBtn = NSButton(title: "STOP ALL", target: self, action: #selector(stopAllMotion))
        stopBtn.isBordered = false
        stopBtn.wantsLayer = true
        stopBtn.layer?.backgroundColor = NSColor(red: 0.78, green: 0.16, blue: 0.16, alpha: 1.0).cgColor
        stopBtn.layer?.cornerRadius = 3
        stopBtn.translatesAutoresizingMaskIntoConstraints = false
        stopBtn.attributedTitle = NSAttributedString(
            string: "STOP ALL",
            attributes: [
                .font: NSFont.systemFont(ofSize: 11, weight: .bold),
                .foregroundColor: NSColor.white,
            ]
        )
        NSLayoutConstraint.activate([
            stopBtn.widthAnchor.constraint(equalToConstant: 82),
            stopBtn.heightAnchor.constraint(equalToConstant: 26),
        ])

        let rightStack = NSStackView(views: [statusLabel, showBtn, kinBtn, questBtn, stopBtn])
        rightStack.orientation = .horizontal
        rightStack.spacing = 6
        rightStack.alignment = .centerY
        rightStack.translatesAutoresizingMaskIntoConstraints = false

        bar.addSubview(leftStack)
        bar.addSubview(stationStack)
        bar.addSubview(rightStack)

        NSLayoutConstraint.activate([
            leftStack.leadingAnchor.constraint(equalTo: bar.leadingAnchor, constant: 14),
            leftStack.centerYAnchor.constraint(equalTo: bar.centerYAnchor),

            stationStack.centerXAnchor.constraint(equalTo: bar.centerXAnchor),
            stationStack.centerYAnchor.constraint(equalTo: bar.centerYAnchor),

            rightStack.trailingAnchor.constraint(equalTo: bar.trailingAnchor, constant: -14),
            rightStack.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
        ])

        return bar
    }

    private func makeWebView() -> WKWebView {
        let controller = WKUserContentController()
        controller.add(self, name: "robotControl")
        let spaceScript = WKUserScript(
            source: """
            (function() {
              function injectCleanHeaderStyle() {
                if (document.getElementById('rc-clean-header')) return;
                var style = document.createElement('style');
                style.id = 'rc-clean-header';
                style.textContent = 'header .brand, header > h1, header > .subtitle { display: none !important; }';
                (document.head || document.documentElement).appendChild(style);
              }
              injectCleanHeaderStyle();
              document.addEventListener('DOMContentLoaded', injectCleanHeaderStyle);
            })();
            window.addEventListener('keydown', function(e) {
              if (e.code === 'Space' && !e.repeat) {
                var tag = (document.activeElement && document.activeElement.tagName) || '';
                if (tag !== 'INPUT' && tag !== 'TEXTAREA' && tag !== 'SELECT') {
                  try { window.webkit.messageHandlers.robotControl.postMessage('stopAll'); } catch (_) {}
                }
              }
            }, true);
            """,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        )
        controller.addUserScript(spaceScript)

        let config = WKWebViewConfiguration()
        config.userContentController = controller
        config.preferences.setValue(true, forKey: "developerExtrasEnabled")

        let view = WKWebView(frame: .zero, configuration: config)
        view.uiDelegate = self
        view.navigationDelegate = self
        view.setValue(false, forKey: "drawsBackground")
        return view
    }

    private func placeholderHTML(title: String, detail: String) -> String {
        """
        <html><body style="margin:0;background:#000000;color:#888888;font:12px ui-monospace,Menlo,monospace;padding:36px;">
          <div style="color:#ffffff;font-weight:700;letter-spacing:0.06em;margin-bottom:8px;">\(title)</div>
          <div>\(detail)</div>
        </body></html>
        """
    }

    private func installMenu() {
        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About robotControl", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit robotControl", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        let controlItem = NSMenuItem()
        mainMenu.addItem(controlItem)
        let controlMenu = NSMenu(title: "Control")
        let stop = controlMenu.addItem(withTitle: "Stop All Motion", action: #selector(stopAllMotion), keyEquivalent: ".")
        stop.keyEquivalentModifierMask = [.command]
        controlMenu.addItem(.separator())
        controlMenu.addItem(withTitle: "FR3 Dual-Arm", action: #selector(selectFR3), keyEquivalent: "1")
        controlMenu.addItem(withTitle: "myCobot 320 Pi", action: #selector(selectMyCobot), keyEquivalent: "2")
        controlMenu.addItem(withTitle: "SO-101", action: #selector(selectSO101), keyEquivalent: "3")
        controlMenu.addItem(withTitle: "Toggle Split View", action: #selector(toggleSplitMode), keyEquivalent: "4")
        controlMenu.addItem(.separator())
        controlMenu.addItem(withTitle: "Reload Active View", action: #selector(reloadActive), keyEquivalent: "r")
        controlMenu.addItem(.separator())
        controlMenu.addItem(withTitle: "Open Show View in Browser", action: #selector(openShow), keyEquivalent: "")
        controlMenu.addItem(withTitle: "Open Kinematics in Browser", action: #selector(openKinematics), keyEquivalent: "")
        controlMenu.addItem(withTitle: "Open Meta Quest Page", action: #selector(openQuest), keyEquivalent: "")
        controlItem.submenu = controlMenu
        NSApp.mainMenu = mainMenu
    }

    // MARK: - Station Switching

    @objc private func stationButtonClicked(_ sender: StationButton) {
        switchTo(sender.station)
    }

    @objc private func selectFR3() { switchTo(.fr3Dual) }
    @objc private func selectMyCobot() { switchTo(.myCobot) }
    @objc private func selectSO101() { switchTo(.so101) }

    @objc private func toggleSplitMode() {
        isSplitMode.toggle()
        UserDefaults.standard.set(isSplitMode, forKey: splitModeKey)
        updateStationUI()
    }

    private func switchTo(_ station: Station) {
        activeStation = station
        UserDefaults.standard.set(station.rawValue, forKey: activeStationKey)
        if isSplitMode {
            isSplitMode = false
            UserDefaults.standard.set(false, forKey: splitModeKey)
        }
        updateStationUI()

        if let key = station.fairinoStationKey {
            if fairinoLoaded {
                fairinoWebView.evaluateJavaScript(
                    "if (typeof selectStation === 'function') { selectStation('\(key)'); }",
                    completionHandler: nil
                )
            } else {
                pendingFairinoStation = key
            }
        }
    }

    private func updateStationUI() {
        for (station, button) in stationButtons {
            button.setSelected(!isSplitMode && station == activeStation)
        }
        if isSplitMode {
            splitButton?.layer?.backgroundColor = NSColor(white: 0.94, alpha: 1.0).cgColor
            splitButton?.layer?.borderColor = NSColor(white: 0.94, alpha: 1.0).cgColor
            splitButton?.attributedTitle = NSAttributedString(
                string: "Split",
                attributes: [
                    .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
                    .foregroundColor: NSColor.black,
                ]
            )
            fairinoWebView?.isHidden = false
            lerobotWebView?.isHidden = false
            DispatchQueue.main.async { [weak self] in
                guard let self, let sv = self.splitView, sv.bounds.width > 0 else { return }
                sv.setPosition(sv.bounds.width * 0.5, ofDividerAt: 0)
            }
            window?.title = "robotControl — Split View (FR3/myCobot | SO-101)"
        } else {
            splitButton?.layer?.backgroundColor = NSColor(white: 0.06, alpha: 1.0).cgColor
            splitButton?.layer?.borderColor = NSColor(white: 0.20, alpha: 1.0).cgColor
            splitButton?.attributedTitle = NSAttributedString(
                string: "Split",
                attributes: [
                    .font: NSFont.systemFont(ofSize: 11, weight: .medium),
                    .foregroundColor: NSColor(white: 0.80, alpha: 1.0),
                ]
            )
            fairinoWebView?.isHidden = !activeStation.isFairino
            lerobotWebView?.isHidden = activeStation.isFairino
            window?.title = "robotControl — \(activeStation.title)"
        }
    }

    // MARK: - Backends

    private func backendDirectory(for id: BackendID) -> URL? {
        let fm = FileManager.default
        let devURL = fm.homeDirectoryForCurrentUser.appendingPathComponent("Developer/\(id.folderName)")
        if fm.fileExists(atPath: devURL.appendingPathComponent("gui.py").path) {
            return devURL
        }
        let bundled = Bundle.main.resourceURL?.appendingPathComponent("backends/\(id.folderName)")
        if let bundled, fm.fileExists(atPath: bundled.appendingPathComponent("gui.py").path) {
            return bundled
        }
        return nil
    }

    private func pythonExecutable(for id: BackendID) -> URL? {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let candidates = [
            backendDirectory(for: id)?.appendingPathComponent(".env/bin/python"),
            home.appendingPathComponent("Developer/fairinoControl/.env/bin/python"),
            home.appendingPathComponent("Developer/lerobot/.env/bin/python"),
            URL(fileURLWithPath: "/usr/bin/python3"),
        ]
        for case let candidate? in candidates {
            if fm.isExecutableFile(atPath: candidate.path) {
                return candidate
            }
        }
        return nil
    }

    private func requestCameraAndStartBackends() {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        switch status {
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    self?.cameraAuth = granted ? "authorized" : "denied"
                    self?.startAllBackends()
                }
            }
        case .authorized:
            cameraAuth = "authorized"
            startAllBackends()
        case .denied:
            cameraAuth = "denied"
            startAllBackends()
        case .restricted:
            cameraAuth = "restricted"
            startAllBackends()
        @unknown default:
            cameraAuth = "unknown"
            startAllBackends()
        }
    }

    private func startAllBackends() {
        startBackend(.fairino)
        startBackend(.lerobot)
    }

    private func startBackend(_ id: BackendID) {
        checkBackendAlive(port: id.port) { [weak self] alive in
            guard let self else { return }
            if alive {
                if id == .fairino {
                    self.fairinoExternal = true
                } else {
                    self.lerobotExternal = true
                }
                self.loadBackendURL(id, urlString: "http://127.0.0.1:\(id.port)")
                return
            }
            self.spawnBackend(id)
        }
    }

    private func spawnBackend(_ id: BackendID) {
        guard let dir = backendDirectory(for: id) else {
            showBackendError(id, "Could not find \(id.folderName)/gui.py in ~/Developer.")
            return
        }
        guard let python = pythonExecutable(for: id) else {
            showBackendError(id, "Could not find a Python interpreter (.env/bin/python).")
            return
        }

        let pipe = Pipe()
        let process = Process()
        process.executableURL = python
        process.arguments = [dir.appendingPathComponent("gui.py").path, "--host", "0.0.0.0", "--port", "\(id.port)"]
        process.currentDirectoryURL = dir
        process.environment = ProcessInfo.processInfo.environment.merging([
            "PYTHONUNBUFFERED": "1",
            "SO101_CAMERA_AUTH": cameraAuth,
        ]) { _, new in new }
        process.standardOutput = pipe
        process.standardError = pipe

        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            DispatchQueue.main.async {
                self?.appendOutput(id, text)
            }
        }

        process.terminationHandler = { [weak self] proc in
            DispatchQueue.main.async {
                guard let self else { return }
                let loaded = (id == .fairino) ? self.fairinoLoaded : self.lerobotLoaded
                if !loaded && proc.terminationStatus != 0 {
                    let tail = ((id == .fairino) ? self.fairinoOutput : self.lerobotOutput).suffix(1200)
                    self.showBackendError(id, "Backend exited (code \(proc.terminationStatus)).\n\(tail)")
                }
            }
        }

        do {
            try process.run()
            if id == .fairino {
                fairinoProcess = process
            } else {
                lerobotProcess = process
            }
        } catch {
            showBackendError(id, "Failed to launch backend: \(error.localizedDescription)")
        }
    }

    private func appendOutput(_ id: BackendID, _ text: String) {
        if id == .fairino {
            fairinoOutput += text
            guard !fairinoLoaded, let range = fairinoOutput.range(of: id.readyToken) else { return }
            let urlLine = fairinoOutput[range.upperBound...].split(whereSeparator: \.isNewline).first.map(String.init)
            loadBackendURL(.fairino, urlString: urlLine?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "http://127.0.0.1:\(id.port)")
        } else {
            lerobotOutput += text
            guard !lerobotLoaded, let range = lerobotOutput.range(of: id.readyToken) else { return }
            let urlLine = lerobotOutput[range.upperBound...].split(whereSeparator: \.isNewline).first.map(String.init)
            loadBackendURL(.lerobot, urlString: urlLine?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "http://127.0.0.1:\(id.port)")
        }
    }

    private func loadBackendURL(_ id: BackendID, urlString: String) {
        let normalized = urlString.replacingOccurrences(of: "://0.0.0.0", with: "://127.0.0.1")
        guard let url = URL(string: normalized) else { return }
        if id == .fairino {
            fairinoLoaded = true
            fairinoWebView.load(URLRequest(url: url))
            if activeStation.isFairino, let key = activeStation.fairinoStationKey {
                pendingFairinoStation = key
            }
        } else {
            lerobotLoaded = true
            lerobotWebView.load(URLRequest(url: url))
        }
        refreshHealthStatus()
    }

    private func showBackendError(_ id: BackendID, _ message: String) {
        let escaped = message
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\n", with: "<br>")
        let html = placeholderHTML(title: "\(id.folderName.uppercased()) ERROR", detail: escaped)
        if id == .fairino {
            fairinoWebView.loadHTMLString(html, baseURL: nil)
        } else {
            lerobotWebView.loadHTMLString(html, baseURL: nil)
        }
        refreshHealthStatus()
    }

    private func stopBackend(_ process: Process?, port: Int, external: Bool) {
        guard !external, let process, process.isRunning else { return }
        if let url = URL(string: "http://127.0.0.1:\(port)/shutdown") {
            var request = URLRequest(url: url, timeoutInterval: 0.8)
            request.httpMethod = "POST"
            let sem = DispatchSemaphore(value: 0)
            URLSession.shared.dataTask(with: request) { _, _, _ in sem.signal() }.resume()
            _ = sem.wait(timeout: .now() + 0.9)
        }
        if process.isRunning {
            process.terminate()
        }
    }

    // MARK: - Health Polling

    private func startHealthTimer() {
        healthTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.refreshHealthStatus()
        }
        refreshHealthStatus()
    }

    private func checkBackendAlive(port: Int, completion: @escaping (Bool) -> Void) {
        guard let url = URL(string: "http://127.0.0.1:\(port)/state") else {
            completion(false)
            return
        }
        var request = URLRequest(url: url, timeoutInterval: 1.0)
        request.httpMethod = "GET"
        URLSession.shared.dataTask(with: request) { _, response, error in
            let ok = error == nil && (response as? HTTPURLResponse)?.statusCode == 200
            DispatchQueue.main.async {
                completion(ok)
            }
        }.resume()
    }

    private func refreshHealthStatus() {
        let onlineColor = NSColor(red: 0.24, green: 0.78, blue: 0.45, alpha: 1.0)
        let pendingColor = NSColor(red: 0.85, green: 0.65, blue: 0.20, alpha: 1.0)
        let offlineColor = NSColor(white: 0.35, alpha: 1.0)

        checkBackendAlive(port: BackendID.fairino.port) { [weak self] fAlive in
            guard let self else { return }
            let fColor = fAlive ? onlineColor : (self.fairinoProcess?.isRunning == true ? pendingColor : offlineColor)
            self.stationButtons[.fr3Dual]?.setDotColor(fColor)
            self.stationButtons[.myCobot]?.setDotColor(fColor)

            self.checkBackendAlive(port: BackendID.lerobot.port) { [weak self] lAlive in
                guard let self else { return }
                let lColor = lAlive ? onlineColor : (self.lerobotProcess?.isRunning == true ? pendingColor : offlineColor)
                self.stationButtons[.so101]?.setDotColor(lColor)

                let count = (fAlive ? 1 : 0) + (lAlive ? 1 : 0)
                if count == 2 {
                    self.statusLabel.stringValue = "2/2 READY"
                    self.statusLabel.textColor = onlineColor
                } else {
                    self.statusLabel.stringValue = "\(count)/2 READY"
                    self.statusLabel.textColor = pendingColor
                }
            }
        }
    }

    // MARK: - Actions

    @objc private func stopAllMotion() {
        for port in [BackendID.fairino.port, BackendID.lerobot.port] {
            guard let url = URL(string: "http://127.0.0.1:\(port)/stop") else { continue }
            var request = URLRequest(url: url, timeoutInterval: 1.5)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = "{}".data(using: .utf8)
            URLSession.shared.dataTask(with: request).resume()
        }
    }

    @objc private func reloadActive() {
        if activeStation.isFairino {
            fairinoWebView.reload()
        } else {
            lerobotWebView.reload()
        }
    }

    @objc private func openShow() {
        openInBrowser(path: "/show")
    }

    @objc private func openKinematics() {
        openInBrowser(path: "/kinematics")
    }

    @objc private func openQuest() {
        openInBrowser(path: "/quest")
    }

    private func openInBrowser(path: String) {
        if let url = URL(string: "http://127.0.0.1:\(activeStation.port)\(path)") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - WKScriptMessageHandler & Delegates

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.name == "robotControl", let body = message.body as? String, body == "stopAll" {
            stopAllMotion()
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if webView === fairinoWebView, let key = pendingFairinoStation {
            pendingFairinoStation = nil
            webView.evaluateJavaScript(
                "if (typeof selectStation === 'function') { selectStation('\(key)'); }",
                completionHandler: nil
            )
        }
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let alert = NSAlert()
        alert.messageText = message
        alert.addButton(withTitle: "OK")
        if let window {
            alert.beginSheetModal(for: window) { _ in completionHandler() }
        } else {
            alert.runModal()
            completionHandler()
        }
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let alert = NSAlert()
        alert.messageText = message
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")
        if let window {
            alert.beginSheetModal(for: window) { response in completionHandler(response == .alertFirstButtonReturn) }
        } else {
            completionHandler(alert.runModal() == .alertFirstButtonReturn)
        }
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url {
            NSWorkspace.shared.open(url)
        }
        return nil
    }
}
