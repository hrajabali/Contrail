import Cocoa
import ServiceManagement

// MARK: - Settings
// v2 keys so old (weaker/shorter) saved values don't carry over.

enum Settings {
    static let d = UserDefaults.standard
    static var enabled: Bool {
        get { d.object(forKey: "enabled") as? Bool ?? true }
        set { d.set(newValue, forKey: "enabled") }
    }
    static var length: Int {
        get { d.object(forKey: "length.v2") as? Int ?? 24 }
        set { d.set(newValue, forKey: "length.v2") }
    }
    static var opacity: Double {
        get { d.object(forKey: "opacity.v2") as? Double ?? 0.85 }
        set { d.set(newValue, forKey: "opacity.v2") }
    }
}

// MARK: - Trail drawing

/// The cursor shape a ghost is drawn with: whatever the system cursor looked like
/// when that point was sampled (arrow, I-beam, pointing hand, resize, ...).
struct CursorShape {
    let image: NSImage
    let hotSpot: NSPoint
    static let arrow = CursorShape(image: NSCursor.arrow.image, hotSpot: NSCursor.arrow.hotSpot)
}

struct TrailPoint: Equatable {
    var location: NSPoint               // global coordinates
    var shape: CursorShape
    static func == (a: TrailPoint, b: TrailPoint) -> Bool { a.location == b.location }
}

/// One transparent, click-through overlay per screen. Points arrive in global
/// screen coordinates; each view converts them to its own space and draws the
/// ghosts that fall on it (a ghost straddling two screens is drawn half on each).
final class TrailView: NSView {
    var points: [TrailPoint] = []
    var screenOrigin = NSPoint.zero
    var maxAlpha: CGFloat = 0.85

    override func draw(_ dirtyRect: NSRect) {
        guard let head = points.last?.location else { return }   // newest point is the real cursor
        let ghosts = points.dropLast()
        let n = CGFloat(points.count)
        for (i, g) in ghosts.enumerated() {
            // A ghost sitting exactly under the real cursor adds nothing, and if the
            // cursor has changed shape since (e.g. arrow -> I-beam) it would peek out.
            if g.location == head { continue }
            // Ease the fade so the tail stays visible instead of vanishing early.
            let t = CGFloat(i + 1) / n
            let a = maxAlpha * (0.15 + 0.85 * t * t.squareRoot())
            let img = g.shape.image, hot = g.shape.hotSpot
            let p = NSPoint(x: g.location.x - screenOrigin.x, y: g.location.y - screenOrigin.y)
            let r = NSRect(x: p.x - hot.x, y: p.y + hot.y - img.size.height,
                           width: img.size.width, height: img.size.height)
            guard r.intersects(dirtyRect) else { continue }
            img.draw(in: r, from: .zero, operation: .sourceOver, fraction: a)
        }
    }
}

final class TrailController {
    private var overlays: [(window: NSWindow, view: TrailView)] = []
    private var points: [TrailPoint] = []
    private var shape = CursorShape.arrow
    private var timer: Timer?
    private var running = false

    var length = Settings.length
    var opacity = Settings.opacity {
        didSet { overlays.forEach { $0.view.maxAlpha = CGFloat(opacity); $0.view.needsDisplay = true } }
    }

    func start() {
        guard !running else { return }
        running = true
        buildOverlays()
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)   // keep running while menus are open
        timer = t
    }

    func stop() {
        running = false
        timer?.invalidate(); timer = nil
        tearDown()
        points.removeAll()
    }

    /// Called whenever displays change (DisplayLink screens attach/detach often,
    /// and can appear a moment after wake), or when Spaces/full-screen change.
    func rebuild() {
        guard running else { return }
        buildOverlays()
    }

    private func tearDown() {
        overlays.forEach { $0.window.orderOut(nil) }
        overlays.removeAll()
    }

    private func buildOverlays() {
        tearDown()
        for screen in NSScreen.screens {
            let frame = screen.frame
            let w = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered,
                             defer: false, screen: screen)
            w.setFrame(frame, display: false)
            w.isOpaque = false
            w.backgroundColor = .clear
            w.hasShadow = false
            w.ignoresMouseEvents = true
            w.isReleasedWhenClosed = false
            w.animationBehavior = .none
            // DisplayLink screens are virtual displays whose pixels are captured and
            // sent over USB. A window excluded from capture would never reach them.
            w.sharingType = .readOnly
            w.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.cursorWindow)) - 1)
            w.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]

            let v = TrailView(frame: NSRect(origin: .zero, size: frame.size))
            v.screenOrigin = frame.origin
            v.maxAlpha = CGFloat(opacity)
            v.points = points
            w.contentView = v
            w.orderFrontRegardless()
            overlays.append((w, v))
        }
    }

    /// The cursor currently shown on screen, whichever app set it. Needs no
    /// permissions. Reuses the previous shape when nothing changed so the trail
    /// shares one image instead of holding a copy per ghost.
    private func sampleShape() -> CursorShape {
        guard let c = NSCursor.currentSystem else { return shape }
        let img = c.image
        if c.hotSpot == shape.hotSpot, img.size == shape.image.size { return shape }
        shape = CursorShape(image: img, hotSpot: c.hotSpot)
        return shape
    }

    private func tick() {
        let p = NSEvent.mouseLocation
        if points.count >= length, points.allSatisfy({ $0.location == p }) { return }  // idle
        // Only ask the window server for the cursor while the pointer is actually moving.
        let moved = points.last?.location != p
        let s = moved || points.isEmpty ? sampleShape() : (points.last?.shape ?? shape)
        let before = boundingRect(points)
        points.append(TrailPoint(location: p, shape: s))
        if points.count > length { points.removeFirst(points.count - length) }
        let dirty = before.union(boundingRect(points))

        for o in overlays {
            o.view.points = points
            let local = dirty.offsetBy(dx: -o.view.screenOrigin.x, dy: -o.view.screenOrigin.y)
            let clipped = local.intersection(o.view.bounds)
            if !clipped.isEmpty { o.view.setNeedsDisplay(clipped) }
        }
    }

    private func boundingRect(_ pts: [TrailPoint]) -> NSRect {
        guard let f = pts.first?.location else { return .null }
        var minX = f.x, maxX = f.x, minY = f.y, maxY = f.y
        var pad: CGFloat = 64
        for tp in pts {
            let p = tp.location
            minX = min(minX, p.x); maxX = max(maxX, p.x); minY = min(minY, p.y); maxY = max(maxY, p.y)
            // Large cursors (Accessibility > Pointer size) need a bigger margin.
            let sz = tp.shape.image.size
            pad = max(pad, sz.width + 8, sz.height + 8)
        }
        return NSRect(x: minX - pad, y: minY - pad, width: maxX - minX + 2 * pad, height: maxY - minY + 2 * pad)
    }
}

// MARK: - Menu bar app

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let trail = TrailController()
    var statusItem: NSStatusItem!
    let menu = NSMenu()

    func applicationDidFinishLaunching(_ n: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.menu = menu
        menu.delegate = self
        statusItem.button?.toolTip = "Contrail"
        updateIcon()
        if Settings.enabled { trail.start() }

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main) { [weak self] _ in self?.scheduleRebuild() }
        let ws = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.activeSpaceDidChangeNotification] {
            ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.scheduleRebuild() }
        }
        CGDisplayRegisterReconfigurationCallback({ _, flags, ctx in
            guard !flags.contains(.beginConfigurationFlag), let ctx else { return }
            let me = Unmanaged<AppDelegate>.fromOpaque(ctx).takeUnretainedValue()
            DispatchQueue.main.async { me.scheduleRebuild() }
        }, Unmanaged.passUnretained(self).toOpaque())
    }

    /// Coalesce bursts of display events, then rebuild once more shortly after:
    /// DisplayLink screens often settle their final frame a second or two late.
    private var rebuildWork: DispatchWorkItem?
    func scheduleRebuild() {
        rebuildWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.trail.rebuild() }
        rebuildWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            if self?.rebuildWork === work { self?.trail.rebuild() }
        }
    }

    func updateIcon() {
        let name = Settings.enabled ? "cursorarrow.motionlines" : "cursorarrow"
        let img = NSImage(systemSymbolName: name, accessibilityDescription: "Contrail")
        img?.isTemplate = true
        statusItem.button?.image = img
    }

    // Rebuild the menu each time it opens so checkmarks are current.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let status = NSMenuItem(title: Settings.enabled ? "Contrail: Cruising" : "Contrail: Grounded", action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        menu.addItem(.separator())

        let toggle = NSMenuItem(title: "Contrails On", action: #selector(toggleEnabled), keyEquivalent: "")
        toggle.state = Settings.enabled ? .on : .off
        menu.addItem(toggle)
        menu.addItem(.separator())

        menu.addItem(submenu("Flight Length", options: [("Short Haul", 12), ("Medium Haul", 24), ("Long Haul", 36), ("Ultra Long Haul", 50)],
                             current: Settings.length, action: #selector(setLength(_:))))
        menu.addItem(submenu("Vapor Density", options: [("Light", 65), ("Normal", 85), ("Dense", 100)],
                             current: Int(Settings.opacity * 100), action: #selector(setOpacity(_:))))
        menu.addItem(.separator())

        let login = NSMenuItem(title: "Launch at Login", action: #selector(toggleLogin), keyEquivalent: "")
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "About Contrail", action: #selector(showAbout), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Quit Contrail", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        for item in menu.items where item.action != #selector(NSApplication.terminate(_:)) { item.target = self }
    }

    @objc func showAbout() {
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        let base: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: para,
        ]
        let credits = NSMutableAttributedString(string: "Leave a contrail wherever your cursor flies.\nA lazy, Windows-style mouse trail for macOS.\n\nCreated by ", attributes: base)
        var bold = base
        bold[.font] = NSFont.boldSystemFont(ofSize: NSFont.smallSystemFontSize)
        credits.append(NSAttributedString(string: "Hussein Rajabali", attributes: bold))
        credits.append(NSAttributedString(string: "\n\nOpen source under the ", attributes: base))
        var link = base
        link[.link] = URL(string: "https://opensource.org/license/mit")!
        credits.append(NSAttributedString(string: "MIT License", attributes: link))
        credits.append(NSAttributedString(string: ".", attributes: base))

        NSApp.activate(ignoringOtherApps: true)   // menu-bar apps must activate to bring the panel forward
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: "Contrail",
            .credits: credits,
        ])
    }

    private func submenu(_ title: String, options: [(String, Int)], current: Int, action: Selector) -> NSMenuItem {
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for (label, value) in options {
            let i = NSMenuItem(title: label, action: action, keyEquivalent: "")
            i.tag = value
            i.target = self
            i.state = value == current ? .on : .off
            sub.addItem(i)
        }
        parent.submenu = sub
        return parent
    }

    @objc func toggleEnabled() {
        Settings.enabled.toggle()
        Settings.enabled ? trail.start() : trail.stop()
        updateIcon()
    }

    @objc func setLength(_ sender: NSMenuItem) {
        Settings.length = sender.tag
        trail.length = sender.tag
    }

    @objc func setOpacity(_ sender: NSMenuItem) {
        Settings.opacity = Double(sender.tag) / 100
        trail.opacity = Settings.opacity
    }

    @objc func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn't change Launch at Login"
            alert.informativeText = "\(error.localizedDescription)\n\nMove Contrail.app to /Applications and try again."
            alert.runModal()
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
