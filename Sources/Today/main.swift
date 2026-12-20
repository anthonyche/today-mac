import AppKit
import Carbon.HIToolbox
import ServiceManagement
import SwiftUI
import TodayCore

final class GlobalKey {
    private var key: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var current: Shortcut?
    var fire: (() -> Void)?

    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _,event,data in
            guard let data, let event else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let status = GetEventParameter(event,EventParamName(kEventParamDirectObject),EventParamType(typeEventHotKeyID),
                                           nil,MemoryLayout<EventHotKeyID>.size,nil,&id)
            guard status == noErr, id.signature == 0x54444159 else { return OSStatus(eventNotHandledErr) }
            Unmanaged<GlobalKey>.fromOpaque(data).takeUnretainedValue().fire?()
            return noErr
        },1,&spec,Unmanaged.passUnretained(self).toOpaque(),&handler)
    }

    func bind(_ shortcut: Shortcut) -> Bool {
        if shortcut == current { return true }
        guard handler != nil else { return false }
        let mods: Int
        switch shortcut {
        case .optionSpace: mods = optionKey
        case .controlOptionSpace, .controlOptionT: mods = controlKey | optionKey
        case .commandShiftSpace: mods = cmdKey | shiftKey
        }
        let code = shortcut == .controlOptionT ? kVK_ANSI_T : kVK_Space
        var next: EventHotKeyRef?
        let id = EventHotKeyID(signature:0x54444159,id:UInt32(Shortcut.allCases.firstIndex(of:shortcut)!+1))
        guard RegisterEventHotKey(UInt32(code),UInt32(mods),id,GetApplicationEventTarget(),0,&next) == noErr else { return false }
        if let key { UnregisterEventHotKey(key) }
        key = next
        current = shortcut
        return true
    }

    deinit {
        if let key { UnregisterEventHotKey(key) }
        if let handler { RemoveEventHandler(handler) }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let key = GlobalKey()
    private let status = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
    private let panel = FloatingPanel(contentRect:NSRect(origin:.zero,size:PanelLayout.standard),
                                      styleMask:[.borderless,.fullSizeContentView],backing:.buffered,defer:false)
    private let model: Model
    private var monitor: Any?
    private var previous: NSRunningApplication?
    private var switchingPolicy = false
    private var startedAtLogin = false

    private var loginEvent: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              event.eventID == AEEventID(kAEOpenApplication) else { return false }
        return event.paramDescriptor(forKeyword:AEKeyword(keyAEPropData))?.enumCodeValue
            == OSType(keyAELaunchedAsLogInItem)
            || event.paramDescriptor(forKeyword:AEKeyword(keyAELaunchedAsLogInItem)) != nil
    }

    override init() {
        let root = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
            .appendingPathComponent("Today",isDirectory:true)
        model = Model(book:Notebook(root),loginItem:SMAppService.mainApp,calendar:SystemCalendar())
        super.init()
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        startedAtLogin = loginEvent
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        startedAtLogin = startedAtLogin || loginEvent
        model.applyDock = { [weak self] in self?.setDockVisible($0) ?? false }
        if model.showInDock && !NSApp.setActivationPolicy(.regular) {
            model.setDock(false)
            model.flash("The Dock icon couldn’t be shown.")
        }
        let bar = NSMenu()
        let root = NSMenuItem()
        let file = NSMenu()
        file.addItem(withTitle:"Show Today",action:#selector(showFromMenu),keyEquivalent:"").target = self
        file.addItem(withTitle:"Preferences…",action:#selector(preferences),keyEquivalent:",").target = self
        file.addItem(.separator())
        file.addItem(withTitle:"Quit Today",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        root.submenu = file
        bar.addItem(root)
        let edit = NSMenuItem()
        let menu = NSMenu(title:"Edit")
        for (title,action,k) in [("Undo","undo:","z"),("Redo","redo:","Z"),("Cut","cut:","x"),
                                  ("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")] {
            menu.addItem(withTitle:title,action:Selector(action),keyEquivalent:k)
        }
        edit.submenu = menu
        bar.addItem(edit)
        NSApp.mainMenu = bar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.transient]
        panel.title = "Today"
        panel.delegate = self
        let surface = PanelSurface(frame:NSRect(origin:.zero,size:PanelLayout.standard))
        let host = NSHostingView(rootView:Panel(m:model))
        host.sizingOptions = []
        host.frame = surface.bounds
        host.autoresizingMask = [.width,.height]
        surface.addSubview(host)
        surface.onResize = { [weak self] size in self?.model.rememberSize(size) }
        panel.contentView = surface
        model.resize = { [weak self] change in self?.resize(change) }
        status.button?.image = NSImage(systemSymbolName:"sunrise.fill",accessibilityDescription:"Today")
        status.button?.image?.isTemplate = true
        status.button?.target = self
        status.button?.action = #selector(statusClick)
        status.button?.sendAction(on:[.leftMouseUp,.rightMouseUp])
        key.fire = { [weak self] in self?.toggle() }
        model.register = { [weak self] in self?.key.bind($0) ?? false }
        model.hide = { [weak self] in self?.dismiss() }
        model.hotkeyError = !key.bind(model.shortcut)
        if model.hotkeyError { model.mode = .settings }
        monitor = NSEvent.addLocalMonitorForEvents(matching:.keyDown) { [weak self] e in
            guard let self, self.panel.isKeyWindow else { return e }
            return self.model.key(e) ? nil : e
        }
        NotificationCenter.default.addObserver(self,selector:#selector(refresh),name:.NSCalendarDayChanged,object:nil)
        NotificationCenter.default.addObserver(self,selector:#selector(refresh),name:.NSSystemTimeZoneDidChange,object:nil)
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(refresh),name:NSWorkspace.didWakeNotification,object:nil)
        // Re-evaluate open deadlines on minute boundaries even when the
        // floating panel stays visible across a cutoff or a time-zone change.
        let tick = Timer(fire:Date(timeIntervalSince1970:(Date().timeIntervalSince1970/60).rounded(.down)*60+60),
                         interval:60,repeats:true) { [weak self] _ in
            guard let self, self.panel.isVisible else { return }
            self.model.objectWillChange.send()
        }
        RunLoop.main.add(tick,forMode:.common)
        if !startedAtLogin || model.hotkeyError { show() }
    }

    private func setDockVisible(_ visible: Bool) -> Bool {
        // AppKit can briefly deactivate the app when changing activation policy.
        // Keep the same panel, status item and shortcut registration throughout.
        let keepPanel = panel.isVisible && panel.isKeyWindow
        switchingPolicy = keepPanel
        guard NSApp.setActivationPolicy(visible ? .regular : .accessory) else {
            switchingPolicy = false
            return false
        }
        if keepPanel {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.switchingPolicy = false
                guard self.panel.isVisible else { return }
                NSApp.activate(ignoringOtherApps:true)
                self.panel.makeKeyAndOrderFront(nil)
            }
        }
        return true
    }

    @objc func refresh() { model.refresh(); model.objectWillChange.send() }
    @objc func showFromMenu() { show() }

    @objc func statusClick() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            let menu = NSMenu()
            menu.addItem(withTitle:"Preferences…",action:#selector(preferences),keyEquivalent:",").target = self
            menu.addItem(withTitle:"Open Markdown folder",action:#selector(openFolder),keyEquivalent:"").target = self
            menu.addItem(.separator())
            menu.addItem(withTitle:"Quit Today",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
            status.menu = menu
            status.button?.performClick(nil)
            status.menu = nil
        } else { toggle() }
    }

    @objc func preferences() {
        guard model.mode != .editor && model.mode != .deadline else {
            show()
            model.flash("Save or cancel the edit first.")
            return
        }
        model.mode = .settings
        model.focus = nil
        show()
    }
    @objc func openFolder() { model.openFolder() }

    func toggle() {
        guard NSApp.modalWindow == nil else { return }
        if panel.isVisible { dismiss() } else { show() }
    }

    func show() {
        if !NSApp.isActive { previous = NSWorkspace.shared.frontmostApplication }
        model.refresh()
        if model.mode == .list && model.input.isEmpty && model.stepParent == nil && model.offer == nil {
            model.go(model.today)
            model.focus = .add
        }
        let display = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        panel.place(model.panelSize,on:display)
        NSApp.activate(ignoringOtherApps:true)
        panel.makeKeyAndOrderFront(nil)
    }

    private func resize(_ change: Model.Resize) {
        if change == .reset {
            model.rememberSize(PanelLayout.standard)
            panel.place(PanelLayout.standard,on:panel.screen)
            return
        }
        let sign: CGFloat = change == .larger ? 1 : -1
        let size = panel.frame.size
        panel.place(CGSize(width:size.width + sign*64,height:size.height + sign*48),on:panel.screen)
        if panel.frame.size != size { model.rememberSize(panel.frame.size) }
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        if panel.isVisible { panel.place(model.panelSize,on:panel.screen) }
    }

    func dismiss() {
        // A global toggle can arrive while the user is typing in another app.
        // Never activate an older app over their current work.
        let restore = NSApp.isActive && panel.isKeyWindow ? previous : nil
        previous = nil
        panel.orderOut(nil)
        if let restore, !restore.isTerminated { restore.activate(options:[]) }
    }

    func applicationDidResignActive(_ notification: Notification) {
        guard !switchingPolicy, !model.calendarBusy, NSApp.modalWindow == nil else { return }
        previous = nil
        if !model.keepOpen { panel.orderOut(nil) }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if model.mode == .settings { model.refreshLogin() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication,hasVisibleWindows flag: Bool) -> Bool {
        if !flag { show() }
        return true
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
#if DEBUG
if CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "--demo" {
    try MainActor.assumeIsolated { try Demo.render(into:URL(fileURLWithPath: CommandLine.arguments[2],isDirectory:true)) }
    exit(0)
}
#endif
let delegate = AppDelegate()
app.delegate = delegate
app.run()
