// Treebits — UIState

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

final class UIState: ObservableObject {
    /// Бажаний стан: панель відкрита чи ні
    @Published var expanded = false { didSet { if expanded != oldValue { expandedChanged() } } }
    /// Вікно має розмір «корпус + панель» (за ним стежить AppDelegate.applyFrame)
    @Published private(set) var windowOpen = false
    /// Вміст панелі видно (анімується окремо від вікна)
    @Published private(set) var panelShown = false
    private var transition = 0

    /// Відкриття: спершу вікно (нова ділянка прозора), потім панель виїжджає від корпусу.
    /// Закриття: спершу панель ховається, і лише після анімації вікно стискається.
    private func expandedChanged() {
        transition += 1
        let token = transition
        if expanded {
            windowOpen = true
            onChange?()
            DispatchQueue.main.async {
                guard token == self.transition else { return }
                withAnimation(.easeOut(duration: 0.18)) { self.panelShown = true }
            }
        } else {
            withAnimation(.easeIn(duration: 0.15)) { panelShown = false }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                guard token == self.transition, !self.expanded else { return }
                self.windowOpen = false
                self.showSettings = false
                self.onChange?()
            }
        }
    }
    @Published var showSettings = false { didSet { onChange?() } }
    /// Чиї сесії показує панель
    @Published var vendor: Vendor = .claude { didSet { if vendor != oldValue { onChange?() } } }
    /// Розкладка у вікні (зверху-зліва), рахує AppDelegate.applyFrame
    @Published var stackOrigin: CGPoint = .zero
    @Published var panelOrigin: CGPoint = .zero
    @Published var edge: DockEdge = .right
    /// Підключені монітори і вибраний (nil — основний, з рядком меню)
    @Published var screens: [ScreenChoice] = []
    @Published var screenID: String?
    /// Назва вибраного монітора, щоб показати її, поки він відключений
    var screenName: String?
    @Published var lamp: CGFloat = 34
    @Published var collapsedSubs: Set<String> = [] { didSet { onChange?() } }
    /// Де панель відносно корпусу — рахує AppDelegate.applyFrame
    @Published var panelLeft = false
    @Published var alignTop = true

    @Published var notificationsOn = UserDefaults.standard.object(forKey: "notificationsOn") as? Bool ?? true {
        didSet { UserDefaults.standard.set(notificationsOn, forKey: "notificationsOn") }
    }
    @Published var soundOn = UserDefaults.standard.object(forKey: "soundOn") as? Bool ?? true {
        didSet { UserDefaults.standard.set(soundOn, forKey: "soundOn") }
    }

    /// Вкладка панелі сесій; запам'ятовується між запусками
    @Published var tab = SessionGroup(rawValue: UserDefaults.standard.string(forKey: "sessionTab") ?? "") ?? .working {
        didSet { UserDefaults.standard.set(tab.rawValue, forKey: "sessionTab"); if tab != oldValue { onChange?() } }
    }
    private var seenAttention: Set<String> = []

    @Published var settingsTab = UserDefaults.standard.string(forKey: "settingsTab") ?? "look" {
        didSet { UserDefaults.standard.set(settingsTab, forKey: "settingsTab") }
    }
    @Published var quietOn = UserDefaults.standard.object(forKey: "quietOn") as? Bool ?? false {
        didSet { UserDefaults.standard.set(quietOn, forKey: "quietOn") }
    }
    @Published var quietStart = UserDefaults.standard.object(forKey: "quietStart") as? Int ?? 23 {
        didSet { UserDefaults.standard.set(quietStart, forKey: "quietStart") }
    }
    @Published var quietEnd = UserDefaults.standard.object(forKey: "quietEnd") as? Int ?? 8 {
        didSet { UserDefaults.standard.set(quietEnd, forKey: "quietEnd") }
    }
    @Published var autostart = LoginItem.isEnabled

    /// Стиль оформлення і тема стилю Treebits
    @Published var style = StyleKind(rawValue: UserDefaults.standard.string(forKey: "style") ?? "") ?? .native {
        didSet { UserDefaults.standard.set(style.rawValue, forKey: "style"); applyTheme() }
    }
    @Published var nativeMode = NativeMode(rawValue: UserDefaults.standard.string(forKey: "nativeMode") ?? "") ?? .system {
        didSet { UserDefaults.standard.set(nativeMode.rawValue, forKey: "nativeMode"); applyTheme() }
    }
    /// Змінюється разом з темою — RootView перебудовується повністю
    @Published private(set) var themeKey = ""
    var onTheme: (() -> Void)?
    func applyTheme() {
        Theme.current = Theme.make(style, nativeMode)
        themeKey = "\(style.rawValue)-\(Theme.current.dark)"
        onTheme?()
        onChange?()
    }

    /// Зараз тихі години? (проміжок може переходити через північ)
    var inQuietHours: Bool {
        guard quietOn else { return false }
        let h = Calendar.current.component(.hour, from: Date())
        return quietStart <= quietEnd ? (h >= quietStart && h < quietEnd) : (h >= quietStart || h < quietEnd)
    }

    func setAutostart(_ on: Bool) {
        LoginItem.set(on)
        autostart = LoginItem.isEnabled
    }

    /// Сесії агента, чию панель показано
    func mine(_ sessions: [Session]) -> [Session] { sessions.filter { $0.vendor == vendor } }

    /// Вкладка, яку панель показує зараз: вибрана, або перша непорожня, якщо вибрана спорожніла
    func currentTab(_ sessions: [Session]) -> SessionGroup { Tabs.effective(tab, mine(sessions)) }

    /// Сесії поточної вкладки
    func visible(_ sessions: [Session]) -> [Session] {
        let list = mine(sessions)
        return Tabs.sessions(Tabs.effective(tab, list), list)
    }

    /// Після кожного оновлення сесій: нова сесія, що потребує уваги, відкриває «Увагу»;
    /// спорожнілу вкладку змінює перша непорожня
    func sync(_ sessions: [Session]) {
        let attention = Set(sessions.filter { sessionGroup($0) == .attention }.map { $0.id })
        let fresh = attention.subtracting(seenAttention)
        seenAttention = attention
        if sessions.contains(where: { fresh.contains($0.id) && $0.vendor == vendor }) { tab = .attention }
        let t = currentTab(sessions)
        if t != tab { tab = t }
    }

    /// Клік по лічильнику: відкрити панель агента на цій вкладці; повторний клік — згорнути.
    /// Сірий лічильник рахує й сесії на паузі: якщо неактивних немає, відкривається «На паузі».
    func tapCounter(_ g: SessionGroup, vendor v: Vendor, sessions: [Session]) {
        let list = sessions.filter { $0.vendor == v }
        let target = g == .idle && Tabs.sessions(.idle, list).isEmpty && !Tabs.sessions(.paused, list).isEmpty ? .paused : g
        if vendor == v && expanded && !showSettings && Tabs.effective(tab, list) == target { expanded = false; return }
        vendor = v
        tab = target
        showSettings = false
        expanded = true
    }

    var onChange: (() -> Void)?
    /// Режим показу: завжди видно або лише коли кличе (ховається за край)
    @Published var displayMode = DisplayMode(rawValue: UserDefaults.standard.string(forKey: "displayMode") ?? "") ?? .top {
        didSet { UserDefaults.standard.set(displayMode.rawValue, forKey: "displayMode"); onModeChange?() }
    }
    var onModeChange: (() -> Void)?
    var onStripHover: (() -> Void)?
    /// Колір смужки на краю, поки корпус схований
    @Published var stripColor: Color = LightState.idle.color
    /// Рамка корпусу в кольорі стану, що його покликав (на кілька секунд)
    @Published var flashColor: Color? = nil
    /// Мова інтерфейсу: "system", "uk" або "en"; застосовується одразу
    @Published var lang = Lang.preference {
        didSet { Lang.preference = lang; onLangChange?() }
    }
    var onLangChange: (() -> Void)?
    var setEdge: ((DockEdge) -> Void)?
    var setScreen: ((String?) -> Void)?
    var setSize: ((CGFloat) -> Void)?

    /// Клік по матриці агента: розгорнути його сесії, перемкнутись на нього або згорнути
    func tapMatrix(_ v: Vendor) {
        if expanded && !showSettings && vendor == v { expanded = false }
        else { vendor = v; showSettings = false; expanded = true }
    }
    /// Клік по кнопці з ключем: відкрити налаштування або згорнути
    func tapSettings() {
        if expanded && showSettings { expanded = false }
        else { showSettings = true; expanded = true }
    }
}

final class WindowMover {
    static let shared = WindowMover()
    var onBegin: (() -> Void)?
    var onMove: ((CGFloat, CGFloat) -> Void)?
    var onEnd: (() -> Void)?
    private(set) var dragging = false
    private var startMouse: NSPoint = .zero

    func changed() {
        let m = NSEvent.mouseLocation
        if !dragging {
            dragging = true
            startMouse = m
            onBegin?()
        }
        onMove?(m.x - startMouse.x, m.y - startMouse.y)
    }

    func ended() {
        guard dragging else { return }
        dragging = false
        onEnd?()
    }
}

func windowDrag() -> some Gesture {
    DragGesture(minimumDistance: 4, coordinateSpace: .global)
        .onChanged { _ in WindowMover.shared.changed() }
        .onEnded { _ in WindowMover.shared.ended() }
}
