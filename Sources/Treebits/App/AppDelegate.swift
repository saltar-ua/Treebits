// Treebits — AppDelegate

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = Store()
    let ui = UIState()
    var panel: FloatingPanel!
    var hosting: NSHostingView<RootView>!
    var statusItem: NSStatusItem!
    var lastIconKey = ""
    var notifier: Notifier?
    var hotKey: HotKey?
    var autoHide: AutoHide?
    /// Рамка вікна, яку рахує applyFrame (куди виїжджати з-за краю)
    var targetFrame = NSRect.zero

    /// Положення центру згорнутого віджета вздовж краю: 0…1
    var along: CGFloat = 0.5
    private var dragStartAlong: CGFloat = 0.5

    func applicationDidFinishLaunching(_ notification: Notification) {
        let d = UserDefaults.standard
        ui.edge = DockEdge(rawValue: d.string(forKey: "edge") ?? "") ?? .right
        ui.screenID = d.string(forKey: "screen")
        ui.screenName = d.string(forKey: "screenName")
        ui.screens = Screens.choices
        ui.setScreen = { [weak self] id in self?.applyScreen(id) }
        if d.object(forKey: "along") != nil { along = CGFloat(d.double(forKey: "along")) }
        if d.object(forKey: "lamp") != nil { Geo.lamp = CGFloat(d.double(forKey: "lamp")) }
        ui.lamp = Geo.lamp
        ui.setEdge = { [weak self] e in self?.applyEdge(e) }
        Lang.share()
        ui.onLangChange = { [weak self] in
            guard let self = self else { return }
            Lang.share()
            self.setupMainMenu()
            self.statusItem.menu = self.makeMenu(withQuit: true)
            self.updateStatusIcon()
        }
        ui.setSize = { [weak self] v in self?.applySize(Double(v)) }
        notifier = Notifier(store: store, ui: ui)
        if d.object(forKey: "autostartInit") == nil {             // перший запуск: автозапуск увімкнено
            d.set(true, forKey: "autostartInit")
            ui.setAutostart(true)
        } else {
            ui.autostart = LoginItem.isEnabled
        }
        hotKey = HotKey { [weak self] in self?.hotKeyPressed() }

        ui.onTheme = { [weak self] in
            self?.panel?.appearance = NSAppearance(named: Theme.current.dark ? .darkAqua : .aqua)
        }
        ui.applyTheme()
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("AppleInterfaceThemeChangedNotification"),
                                                            object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                guard let self = self, self.ui.style == .native, self.ui.nativeMode == .system else { return }
                self.ui.applyTheme()
            }
        }
        hosting = NSHostingView(rootView: RootView(store: store, ui: ui))
        if #available(macOS 13.0, *) { hosting.sizingOptions = [] }

        panel = FloatingPanel(contentRect: NSRect(x: 0, y: 0, width: 40, height: 100),
                              styleMask: [.borderless, .nonactivatingPanel],
                              backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isMovableByWindowBackground = false
        panel.isMovable = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.contentView = hosting
        panel.appearance = NSAppearance(named: Theme.current.dark ? .darkAqua : .aqua)

        let mover = WindowMover.shared
        mover.onBegin = { [weak self] in
            guard let self = self else { return }
            self.dragStartAlong = self.along
        }
        mover.onMove = { [weak self] dx, dy in self?.drag(dx: dx, dy: dy) }
        mover.onEnd = { [weak self] in self?.endDrag() }

        ui.onChange = { [weak self] in self?.applyFrame() }
        store.onChange = { [weak self] in
            guard let self = self else { return }
            self.notifier?.check(self.store.sessions)
            self.ui.sync(self.store.sessions)
            self.applyFrame()
            self.autoHide?.evaluate()
            self.updateStatusIcon()
            self.updateDockBadge()
        }

        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)

        setupMainMenu()
        setupStatusItem()
        autoHide = AutoHide(app: self)
        ui.onModeChange = { [weak self] in self?.autoHide?.evaluate(); self?.applyFrame() }
        applyFrame()
        panel.orderFrontRegardless()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Клік по іконці в Dock — показати й розгорнути
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        panel.orderFrontRegardless()
        ui.expanded = true
        return false
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        makeMenu(withQuit: false)
    }

    /// Монітор підключили, відключили чи змінили роздільність: оновлюємо список і місце корпусу.
    /// Якщо вибраний монітор відключено — корпус на основному, доки той не повернеться.
    @objc func screensChanged() {
        ui.screens = Screens.choices
        rebuildMenus()
        applyFrame()
    }

    // MARK: позиція

    /// Монітор, біля краю якого стоїть корпус: вибраний, а якщо його відключено — основний.
    /// Не залежить від того, де зараз вікно: поки корпус схований за край, воно формально поза екраном.
    var targetScreen: NSScreen? {
        Screens.screen(id: ui.screenID) ?? NSScreen.screens.first ?? NSScreen.main
    }
    var visibleFrame: NSRect {
        targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    }

    func clampAlong(_ a: CGFloat) -> CGFloat {
        let vis = visibleFrame
        let cs = Geo.stack(store.vendors.count)
        let len = ui.edge.vertical ? vis.height : vis.width
        let half = (ui.edge.vertical ? cs.height : cs.width) / 2 + Geo.margin
        guard len > 2 * half else { return 0.5 }
        return min(max(a, half / len), 1 - half / len)
    }

    func drag(dx: CGFloat, dy: CGFloat) {
        let vis = visibleFrame
        let delta = ui.edge.vertical ? dy / max(vis.height, 1) : dx / max(vis.width, 1)
        along = clampAlong(dragStartAlong + delta)
        applyFrame()
    }

    func savePosition() {
        UserDefaults.standard.set(Double(along), forKey: "along")
    }

    /// Корпус відпустили над іншим монітором — переносимо туди, на той самий край, на висоту курсора
    func endDrag() {
        if let s = Screens.underMouse, let id = Screens.id(s), id != targetScreen.flatMap(Screens.id) {
            let p = NSEvent.mouseLocation, vis = s.visibleFrame
            along = ui.edge.vertical ? (p.y - vis.minY) / max(vis.height, 1) : (p.x - vis.minX) / max(vis.width, 1)
            applyScreen(id)
        }
        savePosition()
    }

    /// nil — основний монітор (з рядком меню)
    func applyScreen(_ id: String?) {
        let d = UserDefaults.standard
        ui.screenID = id
        ui.screenName = Screens.screen(id: id)?.localizedName
        d.set(id, forKey: "screen")
        d.set(ui.screenName, forKey: "screenName")
        along = clampAlong(along)
        savePosition()
        rebuildMenus()
        applyFrame()
    }

    func rebuildMenus() {
        setupMainMenu()
        statusItem?.menu = makeMenu(withQuit: true)
    }

    func applyFrame() {
        guard let panel = panel else { return }
        let vis = visibleFrame
        let edge = ui.edge
        let m = Geo.margin
        let vendors = store.vendors
        if !vendors.contains(ui.vendor) { ui.vendor = .claude }
        along = clampAlong(along)

        // 1. Стовпчик корпусів: його місце залежить лише від краю й положення, не від панелі
        let ss = Geo.stack(vendors.count)
        var stack = NSRect(origin: .zero, size: ss)
        switch edge {
        case .left, .right:
            stack.origin.x = edge == .left ? vis.minX + m : vis.maxX - m - ss.width
            stack.origin.y = vis.minY + along * vis.height - ss.height / 2
        case .top, .bottom:
            stack.origin.x = vis.minX + along * vis.width - ss.width / 2
            stack.origin.y = edge == .top ? vis.maxY - m - ss.height : vis.minY + m
        }
        stack.origin.x = min(max(stack.origin.x, vis.minX + m), vis.maxX - m - ss.width).rounded()
        stack.origin.y = min(max(stack.origin.y, vis.minY + m), max(vis.minY + m, vis.maxY - m - ss.height)).rounded()

        // 2. Панель — збоку, на рівні вибраного корпусу (налаштування — на рівні ключа)
        var win = stack
        var panelLeft = ui.panelLeft
        var alignTop = ui.alignTop
        var pr = NSRect.zero
        if ui.windowOpen {
            let ps = Geo.panelSize(ui.visible(store.sessions), collapsed: ui.collapsedSubs, settings: ui.showSettings)
            let idx = ui.showSettings ? nil : vendors.firstIndex(of: ui.vendor)
            // налаштування не належать жодному агенту — верх панелі на рівні верху стовпчика (шапки);
            // панель агента — на рівні верху його корпусу, під шапкою
            let anchorTop = idx.map { stack.maxY - Geo.stackHeadH - CGFloat($0) * Geo.unitH } ?? stack.maxY
            let anchorBottom = idx == nil ? stack.minY : anchorTop - Geo.unitH   // біля нижнього краю — низ стовпчика
            switch edge {
            case .left, .right:
                panelLeft = edge == .right
                // верх панелі — на рівні верху корпусу, і панель росте вниз; вгору зсувається,
                // лише коли знизу не вистачає екрана (нижче, при обмеженні py)
                alignTop = true
            case .top, .bottom:
                panelLeft = along >= 0.5
                alignTop = edge == .top
            }
            var py = alignTop ? anchorTop - ps.height : anchorBottom
            py = min(max(py, vis.minY + m), max(vis.minY + m, vis.maxY - m - ps.height)).rounded()
            let px = panelLeft ? stack.minX - ps.width : stack.maxX
            pr = NSRect(x: px, y: py, width: ps.width, height: ps.height)
            win = stack.union(pr)
        }
        // зсуви по вертикалі від того кута, до якого притиснуто вміст (зазвичай 0 для стовпчика)
        func dy(_ r: NSRect) -> CGFloat { alignTop ? win.maxY - r.maxY : -(r.minY - win.minY) }
        if ui.panelLeft != panelLeft { ui.panelLeft = panelLeft }
        if ui.alignTop != alignTop { ui.alignTop = alignTop }
        let so = CGPoint(x: 0, y: dy(stack))
        if ui.stackOrigin != so { ui.stackOrigin = so }
        if ui.windowOpen {
            let po = CGPoint(x: 0, y: dy(pr))
            if ui.panelOrigin != po { ui.panelOrigin = po }
        }
        updateOutsideClickMonitor()

        let frame = win.integral
        targetFrame = frame
        autoHide?.placeStrip(stack: stack.integral)
        if let ah = autoHide, ah.hidden || ah.animating { return }
        if frame != panel.frame {
            panel.setFrame(frame, display: true)
            panel.invalidateShadow()
        }
    }

    /// Поки панель відкрита, клік в іншому застосунку чи на робочому столі згортає її
    private var outsideMonitor: Any?
    func updateOutsideClickMonitor() {
        if ui.expanded && outsideMonitor == nil {
            outsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                DispatchQueue.main.async { self?.ui.expanded = false }
            }
        } else if !ui.expanded, let m = outsideMonitor {
            NSEvent.removeMonitor(m)
            outsideMonitor = nil
        }
    }

    // MARK: меню

    func makeMenu(withQuit: Bool) -> NSMenu {
        let menu = NSMenu()
        let version = NSMenuItem(title: "Treebits \(appVersion)", action: nil, keyEquivalent: "")
        version.isEnabled = false
        menu.addItem(version)
        menu.addItem(.separator())
        let toggle = NSMenuItem(title: L("Показати / сховати Treebits"), action: #selector(togglePanel), keyEquivalent: "")
        toggle.target = self
        menu.addItem(toggle)
        let expand = NSMenuItem(title: L("Розгорнути список сесій"), action: #selector(expandPanel), keyEquivalent: "")
        expand.target = self
        menu.addItem(expand)
        menu.addItem(.separator())

        let edgeItem = NSMenuItem(title: L("Прикріпити до краю"), action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for e in DockEdge.allCases {
            let it = NSMenuItem(title: e.title, action: #selector(setEdge(_:)), keyEquivalent: "")
            it.target = self
            it.representedObject = e.rawValue
            it.state = (e == ui.edge) ? .on : .off
            sub.addItem(it)
        }
        edgeItem.submenu = sub
        menu.addItem(edgeItem)

        // вибір монітора — лише коли є з чого вибирати (або вибраний зараз відключений)
        if ui.screens.count > 1 || ui.screenID != nil {
            let screenItem = NSMenuItem(title: L("Монітор"), action: nil, keyEquivalent: "")
            let screens = NSMenu()
            let main = NSMenuItem(title: L("Основний (з рядком меню)"), action: #selector(setScreen(_:)), keyEquivalent: "")
            main.target = self
            main.state = ui.screenID == nil ? .on : .off
            screens.addItem(main)
            screens.addItem(.separator())
            for c in ui.screens {
                let it = NSMenuItem(title: c.name, action: #selector(setScreen(_:)), keyEquivalent: "")
                it.target = self
                it.representedObject = c.id
                it.state = c.id == ui.screenID ? .on : .off
                screens.addItem(it)
            }
            screenItem.submenu = screens
            menu.addItem(screenItem)
        }

        let sizeItem = NSMenuItem(title: L("Розмір віджета"), action: nil, keyEquivalent: "")
        let sizes = NSMenu()
        for (title, value) in [(L("Малий"), 24.0), (L("Середній"), 34.0), (L("Великий"), 46.0)] {
            let it = NSMenuItem(title: title, action: #selector(setLampSize(_:)), keyEquivalent: "")
            it.target = self
            it.representedObject = value
            it.state = abs(Double(Geo.lamp) - value) < 0.5 ? .on : .off
            sizes.addItem(it)
        }
        sizeItem.submenu = sizes
        menu.addItem(sizeItem)

        if withQuit {
            menu.addItem(.separator())
            menu.addItem(NSMenuItem(title: L("Вийти з Treebits"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        }
        return menu
    }

    func setupMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        main.addItem(appItem)
        appItem.submenu = makeMenu(withQuit: true)
        NSApp.mainMenu = main
    }

    func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.menu = makeMenu(withQuit: true)
        updateStatusIcon()
    }

    @objc func setEdge(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let e = DockEdge(rawValue: raw) else { return }
        applyEdge(e)
    }

    @objc func setScreen(_ sender: NSMenuItem) {
        applyScreen(sender.representedObject as? String)
    }

    func applyEdge(_ e: DockEdge) {
        ui.edge = e
        UserDefaults.standard.set(e.rawValue, forKey: "edge")
        along = clampAlong(along)
        savePosition()
        setupMainMenu()
        statusItem.menu = makeMenu(withQuit: true)
        applyFrame()
    }

    @objc func setLampSize(_ sender: NSMenuItem) {
        guard let v = sender.representedObject as? Double else { return }
        applySize(v)
    }

    func applySize(_ v: Double) {
        Geo.lamp = CGFloat(v)
        ui.lamp = CGFloat(v)
        UserDefaults.standard.set(v, forKey: "lamp")
        along = clampAlong(along)
        setupMainMenu()
        statusItem.menu = makeMenu(withQuit: true)
        applyFrame()
    }

    @objc func togglePanel() {
        if ui.displayMode == .important, let ah = autoHide {
            if ah.hidden { ah.reveal(flash: nil) } else { ah.conceal() }
            return
        }
        if panel.isVisible { panel.orderOut(nil) } else { applyFrame(); panel.orderFrontRegardless() }
    }

    /// ⌘⇧K: показати вікно, якщо сховане, і розгорнути / згорнути панель
    func hotKeyPressed() {
        if ui.displayMode == .important, let ah = autoHide, ah.hidden { ah.reveal(flash: nil); ui.expanded = true; return }
        if !panel.isVisible { applyFrame(); panel.orderFrontRegardless(); ui.expanded = true; return }
        ui.expanded.toggle()
    }

    @objc func expandPanel() {
        if !panel.isVisible { panel.orderFrontRegardless() }
        ui.expanded = true
    }

    /// Бейдж на іконці в Dock — скільки сесій чекають на тебе (червоні + жовті + зелені)
    func updateDockBadge() {
        let waiting = store.count(.blocked) + store.count(.info) + store.count(.done)
        let label: String? = waiting > 0 ? "\(waiting)" : nil
        if NSApp.dockTile.badgeLabel != label { NSApp.dockTile.badgeLabel = label }
    }

    func updateStatusIcon() {
        guard let button = statusItem?.button else { return }
        func pick(_ states: [LightState]) -> LightState? { states.first { store.count($0) > 0 } }
        let top = pick([.done, .working])
        let mid = pick([.blocked, .info])
        let low: LightState? = (store.count(.idle) > 0 || store.sessions.isEmpty) ? .idle : nil
        let dots = [top, mid, low]
        let key = dots.map { $0?.rawValue ?? "-" }.joined(separator: ",")
        if key == lastIconKey { return }
        lastIconKey = key

        let d: CGFloat = 5.5, gap: CGFloat = 2.5
        let w = d * 3 + gap * 2 + 2, h: CGFloat = 16
        let img = NSImage(size: NSSize(width: w, height: h), flipped: false) { _ in
            for (i, st) in dots.enumerated() {
                let rect = NSRect(x: 1 + CGFloat(i) * (d + gap), y: (h - d) / 2, width: d, height: d)
                let path = NSBezierPath(ovalIn: rect)
                if let st = st {
                    st.nsColor.setFill(); path.fill()
                } else {
                    NSColor.secondaryLabelColor.withAlphaComponent(0.55).setStroke()
                    path.lineWidth = 1; path.stroke()
                }
            }
            return true
        }
        img.isTemplate = false
        button.image = img
        button.toolTip = "Treebits"
    }
}
