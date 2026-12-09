// Treebits — режим IMPORTANT: корпус ховається за край екрана й виїжджає, коли сесія кличе

import AppKit
import SwiftUI

/// Режим показу: "top" — завжди видно; "important" — лише коли кличе
enum DisplayMode: String { case top, important }

/// Тонка смужка на краю екрана, поки корпус схований
struct EdgeStrip: View {
    @ObservedObject var ui: UIState
    var body: some View {
        let c = ui.stripColor
        let vertical = ui.edge.vertical
        let outward: UnitPoint = ui.edge == .right ? .trailing : ui.edge == .left ? .leading : ui.edge == .top ? .top : .bottom
        let inward: UnitPoint = ui.edge == .right ? .leading : ui.edge == .left ? .trailing : ui.edge == .top ? .bottom : .top
        Rectangle()
            .fill(LinearGradient(colors: [c, c.opacity(0.45)], startPoint: outward, endPoint: inward))
            .overlay(Rectangle().fill(c.opacity(0.35)).blur(radius: 2))
            .clipShape(RoundedRectangle(cornerRadius: vertical ? 2 : 2, style: .continuous))
            .contentShape(Rectangle())
            .onHover { if $0 { ui.onStripHover?() } }
            .onTapGesture { ui.onStripHover?() }
    }
}

@MainActor
final class AutoHide {
    static let stripThickness: CGFloat = 5
    unowned let app: AppDelegate
    private(set) var hidden = false
    private(set) var animating = false
    private var importantKeys: Set<String> = []
    private var primed = false
    private var calmSince: Date?
    private var timer: Timer?
    let strip: NSPanel

    init(app: AppDelegate) {
        self.app = app
        strip = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 5, height: 40), styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        strip.isFloatingPanel = true
        strip.level = .floating
        strip.backgroundColor = .clear
        strip.isOpaque = false
        strip.hasShadow = false
        strip.hidesOnDeactivate = false
        strip.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        strip.contentView = NSHostingView(rootView: EdgeStrip(ui: app.ui))
        app.ui.onStripHover = { [weak self] in self?.reveal(flash: nil) }
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.evaluate() }
        }
    }

    var store: Store { app.store }
    var ui: UIState { app.ui }

    /// Найважливіший стан для кольору смужки: червоний > жовтий > зелений > фіолетовий > синій > сірий
    func topState() -> LightState {
        for st in [LightState.blocked, .info, .done, .cloud, .working] where store.count(st) > 0 { return st }
        return .idle
    }

    /// Викликається на кожну зміну сесій і двічі на секунду
    func evaluate() {
        guard ui.displayMode == .important else {
            // ALWAYS ON TOP: нічого з режиму IMPORTANT — ні смужки, ні рамки, ні ховання
            if hidden { reveal(flash: nil) }
            if strip.isVisible { strip.orderOut(nil) }
            if ui.flashColor != nil { flashWork?.cancel(); ui.flashColor = nil }
            primed = false
            calmSince = nil
            return
        }
        let col = topState().color
        if ui.stripColor != col { ui.stripColor = col }
        let imp = store.sessions.filter { [.blocked, .info, .done].contains($0.display) }
        let keys = Set(imp.map { "\($0.id):\($0.display.rawValue)" })
        let fresh = keys.subtracting(importantKeys)
        importantKeys = keys
        if !primed { primed = true }
        else if !fresh.isEmpty {
            let rank: [LightState] = [.blocked, .info, .done]
            let st = rank.first { s in imp.contains { $0.display == s && fresh.contains("\($0.id):\(s.rawValue)") } } ?? .done
            calmSince = nil
            reveal(flash: st.color)
            return
        }
        let mouseIn = app.panel.frame.insetBy(dx: -4, dy: -4).contains(NSEvent.mouseLocation)
        let calm = imp.isEmpty && !mouseIn && !ui.windowOpen && !ui.expanded
        if !hidden && !animating && calm {
            if let t = calmSince { if Date().timeIntervalSince(t) >= 3 { conceal() } } else { calmSince = Date() }
        } else {
            calmSince = nil
        }
    }

    /// Рамка, що повністю за краєм екрана
    func offscreen(_ r: NSRect) -> NSRect {
        let vis = app.visibleFrame
        switch ui.edge {
        case .right: return r.offsetBy(dx: vis.maxX - r.minX + 2, dy: 0)
        case .left: return r.offsetBy(dx: vis.minX - r.maxX - 2, dy: 0)
        case .top: return r.offsetBy(dx: 0, dy: vis.maxY - r.minY + 2)
        case .bottom: return r.offsetBy(dx: 0, dy: vis.minY - r.maxY - 2)
        }
    }

    /// Положення смужки: на краю, навпроти корпусу
    func placeStrip(stack: NSRect) {
        let vis = app.visibleFrame, t = AutoHide.stripThickness
        let r: NSRect
        switch ui.edge {
        case .right: r = NSRect(x: vis.maxX - t, y: stack.minY, width: t, height: stack.height)
        case .left: r = NSRect(x: vis.minX, y: stack.minY, width: t, height: stack.height)
        case .top: r = NSRect(x: stack.minX, y: vis.maxY - t, width: stack.width, height: t)
        case .bottom: r = NSRect(x: stack.minX, y: vis.minY, width: stack.width, height: t)
        }
        if strip.frame != r.integral { strip.setFrame(r.integral, display: true) }
        if hidden && ui.displayMode == .important { if !strip.isVisible { strip.orderFrontRegardless() } }
        else if strip.isVisible { strip.orderOut(nil) }
    }

    func reveal(flash: Color?) {
        if let c = flash, ui.displayMode == .important { self.flash(c) }
        guard hidden else { return }
        hidden = false
        calmSince = nil
        strip.orderOut(nil)
        let target = app.targetFrame
        app.panel.setFrame(offscreen(target), display: false)
        app.panel.alphaValue = 0
        app.panel.orderFrontRegardless()
        animating = true
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.28
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            app.panel.animator().setFrame(target, display: true)
            app.panel.animator().alphaValue = 1
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                self?.animating = false
                self?.app.applyFrame()
            }
        })
    }

    func conceal() {
        guard !hidden, !animating else { return }
        hidden = true
        animating = true
        let from = app.panel.frame
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.28
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            app.panel.animator().setFrame(offscreen(from), display: true)
            app.panel.animator().alphaValue = 0      // за краєм може бути інший монітор — там вікна не видно
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self = self else { return }
                self.animating = false
                if self.hidden { self.app.panel.orderOut(nil) }
                self.app.panel.alphaValue = 1
                self.app.applyFrame()
            }
        })
    }

    var flashWork: DispatchWorkItem?
    func flash(_ c: Color) {
        ui.flashColor = c
        flashWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.ui.flashColor = nil }
        flashWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: w)
    }
}
