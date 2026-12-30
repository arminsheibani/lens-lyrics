import AppKit
import CoreImage
import CryptoKit
import ServiceManagement

// Reads what the Spotify desktop app is playing and sends an encrypted update,
// only when something changes, to the Lens Lyrics page on the glasses.

struct Playback: Codable, Equatable {
    var at: Double = 0        // when `pos` was true, in ms since 1970
    var pos: Double = 0       // seconds into the song
    var playing = false
    var id = ""
    var t = ""                // title
    var a = ""                // artist
    var al = ""               // album
    var d: Double = 0         // length in seconds

    var positionNow: Double { pos + (playing ? (nowMs() - at) / 1000 : 0) }
}

func nowMs() -> Double { (Date().timeIntervalSince1970 * 1000).rounded() }

// MARK: - Relay

final class Relay {
    let code: String
    private let topic: String
    private let key: SymmetricKey
    private var waiting: Playback?
    private var busy = false
    private var lastSent = Date.distantPast
    var onStatus: ((String?) -> Void)?

    init() {
        let saved = UserDefaults.standard.string(forKey: "code") ?? ""
        if saved.count == 16 { code = saved } else {
            let letters = Array("abcdefghjkmnpqrstvwxyz23456789")   // no lookalikes
            code = String((0..<16).map { _ in letters.randomElement()! })
            UserDefaults.standard.set(code, forKey: "code")
        }
        let hash = SHA256.hash(data: Data("lens-lyrics/topic/\(code)".utf8))
        topic = "ll" + hash.prefix(20).map { String(format: "%02x", $0) }.joined()
        key = SymmetricKey(data: SHA256.hash(data: Data("lens-lyrics/key/\(code)".utf8)))
    }

    func send(_ playback: Playback) {
        waiting = playback
        pump()
    }

    private func request(_ playback: Playback) -> URLRequest? {
        guard let json = try? JSONEncoder().encode(playback),
              let sealed = try? AES.GCM.seal(json, using: key).combined else { return nil }
        var request = URLRequest(url: URL(string: "https://ntfy.sh/\(topic)")!, timeoutInterval: 10)
        request.httpMethod = "POST"
        request.httpBody = Data(sealed.base64EncodedString().utf8)
        return request
    }

    // One request at a time, at most one a second, always the newest state.
    private func pump() {
        guard !busy, let playback = waiting else { return }
        let wait = 1 - Date().timeIntervalSince(lastSent)
        if wait > 0 {
            busy = true
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { self.busy = false; self.pump() }
            return
        }
        waiting = nil
        guard let request = request(playback) else { return }
        busy = true
        lastSent = Date()
        URLSession.shared.dataTask(with: request) { _, response, _ in
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            DispatchQueue.main.async {
                let ok = status == 200
                self.onStatus?(ok ? nil : status == 429 ? "Daily update limit reached" : "Can’t reach the glasses link")
                if !ok, self.waiting == nil { self.waiting = playback }
                DispatchQueue.main.asyncAfter(deadline: .now() + (ok ? 0 : status == 429 ? 300 : 5)) {
                    self.busy = false
                    self.pump()
                }
            }
        }.resume()
    }

    func sendStoppedAndWait() {
        guard let request = request(Playback(at: nowMs())) else { return }
        let done = DispatchSemaphore(value: 0)
        URLSession.shared.dataTask(with: request) { _, _, _ in done.signal() }.resume()
        _ = done.wait(timeout: .now() + 2)
    }
}

// MARK: - Spotify

final class SpotifyWatcher {
    // Tests send their own events, so they never touch what's really playing.
    private let testing = ProcessInfo.processInfo.environment["LENS_LYRICS_TEST"] != nil
    private(set) var current = Playback()
    private(set) var needsPermission = false
    private var suspectedSeek = false
    var onChange: ((Playback) -> Void)?

    private let script = NSAppleScript(source: """
        tell application id "com.spotify.client"
            set s to player state as string
            if s is "stopped" then return {s}
            set t to current track
            return {s, player position, duration of t, id of t, name of t, artist of t, album of t}
        end tell
        """)

    func start() {
        // Spotify announces play, pause and track changes itself. No permission needed.
        DistributedNotificationCenter.default().addObserver(
            forName: .init("com.spotify.client.PlaybackStateChanged" + (testing ? ".test" : "")), object: nil, queue: .main
        ) { [weak self] note in self?.received(note.userInfo ?? [:]) }

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if app?.bundleIdentifier == "com.spotify.client" { self?.set(Playback(at: nowMs())) }
        }
        if testing { return }
        // It doesn't announce a jump within a song, so check the position too.
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.poll() }
        poll()
    }

    private func received(_ info: [AnyHashable: Any]) {
        func number(_ k: String) -> Double { (info[k] as? NSNumber)?.doubleValue ?? 0 }
        func text(_ k: String) -> String { info[k] as? String ?? "" }
        let state = text("Player State")
        guard state != "Stopped", !text("Track ID").isEmpty else { return set(Playback(at: nowMs())) }
        set(Playback(at: nowMs(), pos: number("Playback Position"), playing: state == "Playing",
                     id: text("Track ID"), t: text("Name"), a: text("Artist"), al: text("Album"),
                     d: number("Duration") / 1000))
    }

    private func poll() {
        // Asking a closed app would launch it.
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: "com.spotify.client").isEmpty else { return }
        var error: NSDictionary?
        guard let r = script?.executeAndReturnError(&error), error == nil else {
            needsPermission = (error?[NSAppleScript.errorNumber] as? Int) == -1743
            return
        }
        needsPermission = false
        guard r.numberOfItems >= 7 else {
            if !current.id.isEmpty { set(Playback(at: nowMs())) }
            return
        }
        func text(_ i: Int) -> String { r.atIndex(i)?.stringValue ?? "" }
        let seen = Playback(at: nowMs(), pos: r.atIndex(2)?.doubleValue ?? 0, playing: text(1) == "playing",
                            id: text(4), t: text(5), a: text(6), al: text(7), d: (r.atIndex(3)?.doubleValue ?? 0) / 1000)

        if seen.id != current.id || seen.playing != current.playing { return set(seen) }
        // Spotify's position can wobble, so a jump has to show up twice before it counts.
        let jumped = abs(seen.pos - current.positionNow) > 1.2
        if jumped && suspectedSeek { set(seen) } else { suspectedSeek = jumped }
    }

    private func set(_ playback: Playback) {
        suspectedSeek = false
        if playback.id.isEmpty && current.id.isEmpty { return }
        current = playback
        onChange?(playback)
    }
}

// MARK: - Menu bar

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let relay = Relay()
    private let spotify = SpotifyWatcher()
    private var item: NSStatusItem!
    private var window: NSWindow?
    private var problem: String?

    // Where this person's own copy of the glasses page lives.
    private var address: String? {
        ProcessInfo.processInfo.environment["LENS_LYRICS_URL"] ?? UserDefaults.standard.string(forKey: "address")
    }
    private var pageURL: String { (address ?? "") + "#" + relay.code }

    func applicationDidFinishLaunching(_ note: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "quote.bubble", accessibilityDescription: "Lens Lyrics")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu

        // Without an Edit menu, Command-V does nothing in the address box.
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let main = NSMenu()
        main.addItem(NSMenuItem())
        let editItem = NSMenuItem()
        editItem.submenu = edit
        main.addItem(editItem)
        NSApp.mainMenu = main

        relay.onStatus = { [weak self] in self?.problem = $0 }
        spotify.onChange = { [weak self] in self?.relay.send($0) }
        spotify.start()

        if address == nil || ProcessInfo.processInfo.environment["LENS_LYRICS_TEST"] == "window" { showWindow() }
    }

    func applicationWillTerminate(_ note: Notification) {
        if !spotify.current.id.isEmpty { relay.sendStoppedAndWait() }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let song = spotify.current
        menu.addItem(withTitle: song.id.isEmpty ? "Nothing playing in Spotify" : "\(song.t) – \(song.a)", action: nil, keyEquivalent: "")
        if let problem { menu.addItem(withTitle: problem, action: nil, keyEquivalent: "") }
        if spotify.needsPermission { add(menu, "Allow Access to Spotify…", #selector(openPermissions)) }
        menu.addItem(.separator())
        if address == nil {
            add(menu, "Set Up…", #selector(showWindow))
        } else {
            add(menu, "Link Glasses…", #selector(showWindow))
            add(menu, "Preview on This Mac", #selector(preview))
        }
        menu.addItem(.separator())
        add(menu, "Open at Login", #selector(toggleLogin)).state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(withTitle: "Quit Lens Lyrics", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector) -> NSMenuItem {
        let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        entry.target = self
        return entry
    }

    @objc private func preview() { URL(string: pageURL).map { _ = NSWorkspace.shared.open($0) } }

    @objc private func openPermissions() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
        } catch { NSAlert(error: error).runModal() }
    }

    @objc private func copyLink() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(pageURL, forType: .string)
    }

    @objc private func showWindow() {
        if window == nil {
            let w = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.title = "Lens Lyrics"
            w.isReleasedWhenClosed = false
            window = w
        }
        fillWindow(address == nil ? setupView() : linkView())
        window?.center()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    private func fillWindow(_ view: NSView) {
        window?.contentView = view
        window?.setContentSize(view.fittingSize)
        if field.isDescendant(of: view) {
            window?.initialFirstResponder = field
            window?.makeFirstResponder(field)
        }
    }

    private func column(_ views: [NSView]) -> NSView {
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        let box = NSView()
        box.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: box.topAnchor, constant: 28),
            stack.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -28),
            stack.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 40),
            stack.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -40),
        ])
        return box
    }

    private func heading(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 22, weight: .bold)
        return label
    }

    private func note(_ text: String) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.alignment = .center
        label.textColor = .secondaryLabelColor
        label.widthAnchor.constraint(equalToConstant: 320).isActive = true
        return label
    }

    // MARK: Step 1, whose page

    private let field = NSTextField()
    private var fieldNote: NSTextField?

    private func setupView() -> NSView {
        field.placeholderString = "your-name"
        field.stringValue = UserDefaults.standard.string(forKey: "typed") ?? ""
        field.font = .systemFont(ofSize: 14)
        field.widthAnchor.constraint(equalToConstant: 320).isActive = true
        field.setAccessibilityLabel("GitHub username")
        let help = note("This finds your copy of Lens Lyrics.\nNo password needed.")
        fieldNote = help
        let go = NSButton(title: "Continue", target: self, action: #selector(findPage))
        go.keyEquivalent = "\r"
        let join = NSButton(title: "", target: self, action: #selector(openSignUp))
        join.isBordered = false
        let words = NSMutableAttributedString(string: "No account yet? ", attributes: [.foregroundColor: NSColor.secondaryLabelColor])
        words.append(NSAttributedString(string: "Create one free", attributes: [.foregroundColor: NSColor.linkColor]))
        words.addAttribute(.font, value: NSFont.systemFont(ofSize: 13), range: NSRange(location: 0, length: words.length))
        join.attributedTitle = words
        return column([gitHubLogo(), heading("Your GitHub username"), field, help, go, join])
    }

    // GitHub's own mark, unaltered: white on dark windows, black on light ones.
    private func gitHubLogo() -> NSView {
        func mark(_ name: String) -> NSImage? { Bundle.main.url(forResource: "GitHub_Invertocat_\(name)", withExtension: "svg").flatMap { NSImage(contentsOf: $0) } }
        let black = mark("Black"), white = mark("White")
        let image = NSImage(size: NSSize(width: 52, height: 52), flipped: false) { rect in
            let dark = NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            guard let art = dark ? white : black else { return false }
            let scale = min(rect.width / art.size.width, rect.height / art.size.height)
            let size = NSSize(width: art.size.width * scale, height: art.size.height * scale)
            art.draw(in: NSRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2, width: size.width, height: size.height))
            return true
        }
        let button = NSButton(image: image, target: self, action: #selector(openSignUp))
        button.isBordered = false
        button.toolTip = "Open GitHub"
        button.setAccessibilityLabel("Open GitHub to create an account")
        return button
    }

    @objc private func openSignUp() { NSWorkspace.shared.open(URL(string: "https://github.com/signup")!) }

    private func say(_ text: String) {
        fieldNote?.stringValue = text
        if let view = window?.contentView { window?.setContentSize(view.fittingSize) }
    }

    @objc private func findPage() {
        let typed = field.stringValue
        say("Looking for your page…")
        PageAddress.find(typed) { result in
            switch result {
            case .success(let address):
                UserDefaults.standard.set(address, forKey: "address")
                UserDefaults.standard.set(typed, forKey: "typed")
                self.showWindow()
            case .failure(.notAName):
                self.say("That doesn’t look like a GitHub username. It has only letters, numbers and hyphens.")
            case .failure(.offline):
                self.say("Couldn’t connect. Check your internet and try again.")
            case .failure(.notFound(let address)):
                self.say("There’s no Lens Lyrics page at \(address) yet.\n\nA new page can take a few minutes. If you gave your copy another name, paste its full address here instead.")
            }
        }
    }

    @objc private func changeAddress() { fillWindow(setupView()) }

    // MARK: Step 2, the glasses

    private func linkView() -> NSView {
        var safe = CharacterSet.alphanumerics
        safe.insert(charactersIn: "-._~")
        let target = pageURL.addingPercentEncoding(withAllowedCharacters: safe) ?? ""
        let filter = CIFilter(name: "CIQRCodeGenerator")!
        filter.setValue(Data("fb-viewapp://web_app_deep_link?appName=Lens%20Lyrics&appUrl=\(target)".utf8), forKey: "inputMessage")
        let rep = NSCIImageRep(ciImage: filter.outputImage!.transformed(by: .init(scaleX: 8, y: 8)))
        let image = NSImage(size: rep.size)
        image.addRepresentation(rep)
        let qr = NSImageView(image: image)
        qr.imageScaling = .scaleProportionallyUpOrDown
        qr.setAccessibilityLabel("QR code that adds Lens Lyrics to your glasses")
        qr.widthAnchor.constraint(equalToConstant: 300).isActive = true
        qr.heightAnchor.constraint(equalToConstant: 300).isActive = true

        let groups = stride(from: 0, to: 16, by: 4).map { i in String(relay.code.dropFirst(i).prefix(4)) }
        let code = NSTextField(labelWithString: groups.joined(separator: " "))
        code.font = .monospacedSystemFont(ofSize: 15, weight: .medium)
        code.isSelectable = true
        let copy = NSButton(title: "Copy Link", target: self, action: #selector(copyLink))
        copy.keyEquivalent = "\r"
        let change = NSButton(title: "Change GitHub Username…", target: self, action: #selector(changeAddress))
        change.isBordered = false
        change.contentTintColor = .secondaryLabelColor
        return column([
            heading("Link your glasses"), qr, code,
            note("Look at this code with your glasses on and confirm.\n\nOr copy the link and add it as a shortcut in the Meta AI app. Keep it private: anyone with it can see what you’re playing."),
            copy, change,
        ])
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
