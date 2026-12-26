import AppKit

let width = 1272, height = 1696
let fm = FileManager.default
let args = CommandLine.arguments
guard args.count == 4 else {
    let alert = NSAlert()
    alert.messageText = "Start Ink UI from your project"
    alert.informativeText = "Open an Inku project and choose Run Simulator, or use inku run."
    alert.runModal()
    exit(1)
}
let arm = args[3] == "--arm"
let project = ProcessInfo.processInfo.environment["INK_PROJECT"].map { URL(fileURLWithPath: $0) }
let entry = URL(fileURLWithPath: args[2]).standardizedFileURL

final class Paper: NSView {
    var image: CGImage?
    var damage = CGRect.zero
    var highlight = false
    var tap: ((Int, Int) -> Void)?

    var page: CGRect {
        let scale = min(bounds.width / CGFloat(width), bounds.height / CGFloat(height))
        let size = CGSize(width: CGFloat(width) * scale, height: CGFloat(height) * scale)
        return CGRect(x: (bounds.width-size.width)/2, y: (bounds.height-size.height)/2,
                      width: size.width, height: size.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        bounds.fill()
        guard let image, let context = NSGraphicsContext.current?.cgContext else { return }
        context.interpolationQuality = .high
        context.draw(image, in: page)
        if highlight {
            let scale = page.width / CGFloat(width)
            let box = CGRect(x: page.minX + damage.minX * scale,
                             y: page.maxY - damage.maxY * scale,
                             width: damage.width * scale, height: damage.height * scale)
            context.setStrokeColor(NSColor.systemOrange.cgColor)
            context.setLineWidth(2)
            context.stroke(box.insetBy(dx: 1, dy: 1))
        }
    }

    override func mouseUp(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        let r = page
        guard r.contains(p) else { return }
        tap?(Int((p.x-r.minX) / r.width * CGFloat(width)),
             min(height-1, Int((r.maxY-p.y) / r.height * CGFloat(height))))
    }
}

final class Simulator: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 570, height: 760),
                          styleMask: [.titled,.closable,.resizable,.miniaturizable],
                          backing: .buffered, defer: false)
    let paper = Paper()
    let status = NSTextField(labelWithString: "Starting…")
    let profile = NSPopUpButton()
    let latency = NSPopUpButton()
    let ghost = NSPopUpButton()
    let clean = NSPopUpButton()
    let flash = NSButton(checkboxWithTitle: "Flash", target: nil, action: nil)

    func panelControls() -> NSStackView {
        func configure(_ popup: NSPopUpButton, _ titles: [String], _ selected: Int, _ help: String) {
            popup.addItems(withTitles: titles)
            popup.selectItem(at: selected)
            popup.toolTip = help
            popup.setAccessibilityLabel(help)
            popup.controlSize = .small
            popup.target = self
            popup.action = #selector(savePanel)
        }
        configure(profile, ["Auto","Fast","A2","DU","DU4","GL16","GC16"],
                  ProcessInfo.processInfo.environment["INK_FAST"] == "1" ? 1 : 0, "Waveform")
        configure(latency, ["0","60","120","180","250","500"].map { $0 + " ms" }, 2, "Base latency")
        configure(ghost, ["0","4","8","15","25"].map { $0 + "% ghost" }, 2, "Residual contrast")
        configure(clean, ["No cycle","Clean ×3","Clean ×6","Clean ×10","Clean ×20"], 0, "Updates per cleaning cycle")
        flash.state = .on
        flash.controlSize = .small
        flash.target = self
        flash.action = #selector(savePanel)
        flash.toolTip = "Show inversion and white phases during cleaning"
        let row = NSStackView(views: [profile, latency, ghost, clean, flash])
        row.spacing = 7
        return row
    }

    @objc func savePanel() {
        let fast = profile.titleOfSelectedItem == "Fast"
        for control in [latency, ghost, clean, flash] as [NSControl] { control.isEnabled = !fast }
        guard let session, let wave = profile.titleOfSelectedItem else { return }
        let delay = [0,60,120,180,250,500][latency.indexOfSelectedItem]
        let residue = [0,4,8,15,25][ghost.indexOfSelectedItem]
        let cycle = [0,3,6,10,20][clean.indexOfSelectedItem]
        let line = "\(wave) \(delay) \(residue) \(cycle) \(flash.state == .on ? 1 : 0)"
        do {
            try line.write(to: session.appendingPathComponent("panel"), atomically: true, encoding: .utf8)
        } catch {
            status.stringValue = "Panel settings failed"
            print(error)
        }
    }

    var child: Process?
    var input: FileHandle?
    var observer: DispatchSourceFileSystemObject?
    var session: URL?
    var stamps = [String: Date]()
    var timer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        let app = menu.addItem(withTitle: "Ink UI", action: nil, keyEquivalent: "")
        app.submenu = NSMenu()
        app.submenu?.addItem(withTitle: "Restart", action: #selector(restart), keyEquivalent: "r").target = self
        app.submenu?.addItem(withTitle: "Quit Ink UI", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        NSApp.mainMenu = menu
        let fallback = ProcessInfo.processInfo.environment["INK_KERNEL"] == "debian"
        let kernel = fallback ? "Debian ARM" : "Kindle kernel 5.15.41 · virt"
        let guest = ProcessInfo.processInfo.environment["INK_APP"] == "koreader" ? "KOReader" : "Counter"
        window.title = arm ? "Ink UI — " + kernel + " · " + guest : "Ink UI  —  " + entry.lastPathComponent
        window.delegate = self
        window.contentMinSize = NSSize(width: arm ? 500 : 430, height: 400)
        let restartButton = NSButton(title: "Restart", target: self, action: #selector(restart))
        let damage = NSButton(checkboxWithTitle: "Show refresh", target: self, action: #selector(toggle(_:)))
        status.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        status.textColor = .secondaryLabelColor
        status.lineBreakMode = .byTruncatingTail
        let bar = NSStackView(views: [restartButton,damage,status])
        bar.spacing = 12
        let tools = NSStackView(views: arm ? [bar, panelControls()] : [bar])
        tools.orientation = .vertical
        tools.alignment = .leading
        tools.spacing = 6
        let root = window.contentView!
        for view in [tools,paper] {
            view.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(view)
        }
        NSLayoutConstraint.activate([
            tools.topAnchor.constraint(equalTo: root.topAnchor, constant: 9),
            tools.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12),
            tools.trailingAnchor.constraint(lessThanOrEqualTo: root.trailingAnchor, constant: -8),
            paper.topAnchor.constraint(equalTo: tools.bottomAnchor, constant: 9),
            paper.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            paper.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            paper.bottomAnchor.constraint(equalTo: root.bottomAnchor)
        ])
        paper.tap = { [weak self] x,y in
            try? self?.input?.write(contentsOf: Data("\(x) \(y)\n".utf8))
        }
        if let screen = NSScreen.main {
            let h = min(820, screen.visibleFrame.height-90)
            window.setContentSize(NSSize(width: max(430,(h-44)*0.75), height: h))
        }
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        restart()
        if arm { return }
        stamps = sources()
        timer = Timer.scheduledTimer(withTimeInterval: 0.65, repeats: true) { [weak self] _ in
            guard let self else { return }
            let now = self.sources()
            if now != self.stamps {
                self.stamps = now
                self.restart()
            }
        }
    }

    func sources() -> [String: Date] {
        var result = [String: Date]()
        var folders = [URL(fileURLWithPath:"packages/ink_ui/lib"), entry.deletingLastPathComponent()]
        if let project { folders.append(project.appendingPathComponent("lib")) }
        for folder in folders {
            guard let files = fm.enumerator(at: folder, includingPropertiesForKeys: [.contentModificationDateKey],
                                             options: [.skipsHiddenFiles]) else { continue }
            for case let url as URL in files {
                if url.lastPathComponent == "build" { files.skipDescendants(); continue }
                if url.pathExtension == "dart" {
                    result[url.path] = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
                }
            }
        }
        return result
    }

    @objc func toggle(_ sender: NSButton) {
        paper.highlight = sender.state == .on
        paper.needsDisplay = true
    }

    func stop() {
        observer?.cancel()
        observer = nil
        try? input?.close()
        input = nil
        if let child, child.isRunning { child.terminate() }
        child = nil
        if let session { try? fm.removeItem(at: session) }
        session = nil
    }

    @objc func restart() {
        stop()
        paper.image = nil
        paper.needsDisplay = true
        status.stringValue = arm ? "Booting ARM Linux…" : "Starting…"
        let dir = fm.temporaryDirectory.appendingPathComponent("ink-" + UUID().uuidString)
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            session = dir
            if arm { savePanel() }
            let fd = open(dir.path, O_EVTONLY)
            guard fd >= 0 else { throw POSIXError(.EIO) }
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: .main)
            source.setCancelHandler { close(fd) }
            source.setEventHandler { [weak self] in
                guard self?.session == dir else { return }
                self?.load(dir.appendingPathComponent("frame"))
            }
            observer = source
            source.resume()
            let proc = Process(), pipe = Pipe()
            if !arm, let project { proc.currentDirectoryURL = project }
            proc.executableURL = URL(fileURLWithPath: args[1])
            proc.arguments = arm ? ["tooling/emulator/host.py"] : ["-DINK_BRIDGE=" + args[3], entry.path]
            proc.environment = ProcessInfo.processInfo.environment.merging(["INK_SESSION":dir.path]) { _,v in v }
            proc.standardInput = pipe
            proc.terminationHandler = { [weak self] finished in
                DispatchQueue.main.async {
                    guard let self, self.child === finished else { return }
                    self.stop()
                    self.paper.image = nil
                    self.paper.needsDisplay = true
                    self.status.stringValue = finished.terminationStatus == 0 ? "Closed · ⌘R to restart" : "Error · see terminal"
                }
            }
            try proc.run()
            input = pipe.fileHandleForWriting
            child = proc
        } catch {
            stop()
            status.stringValue = "Launch failed · see terminal"
            print(error)
        }
    }

    func load(_ url: URL) {
        guard let bytes = try? Data(contentsOf: url), let end = bytes.firstIndex(of: 10),
              bytes.count == end+1+width*height else { return }
        let fields = String(decoding: bytes[..<end], as: UTF8.self).split(separator:" ")
        let values = fields.prefix(4).compactMap { Int($0) }
        guard values.count == 4,
              let provider = CGDataProvider(data: bytes.suffix(width*height) as CFData),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8,
                     bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [],
                     provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return }
        paper.image = image
        paper.damage = CGRect(x: values[0], y: values[1], width: values[2], height: values[3])
        paper.needsDisplay = true
        if arm && fields.count == 6 {
            status.stringValue = "\(fields[4]) · \(fields[5]) ms · \(values[2]) × \(values[3])"
            return
        }
        status.stringValue = "1272 × 1696   ·   Refresh \(values[2]) × \(values[3])"
    }

    func windowWillClose(_ notification: Notification) { NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) { timer?.invalidate(); stop() }
}

let app = NSApplication.shared
let simulator = Simulator()
app.delegate = simulator
app.setActivationPolicy(.regular)
app.run()
