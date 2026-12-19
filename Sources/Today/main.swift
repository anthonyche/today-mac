import AppKit
import Carbon.HIToolbox
import SwiftUI
import TodayCore

final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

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
    private let panel = FloatingPanel(contentRect:NSRect(x:0,y:0,width:Panel.width,height:Panel.height),
                                      styleMask:[.borderless,.fullSizeContentView],backing:.buffered,defer:false)
    private let model: Model
    private var monitor: Any?
    private var previous: NSRunningApplication?

    override init() {
        let root = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
            .appendingPathComponent("Today",isDirectory:true)
        model = Model(book:Notebook(root))
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let bar = NSMenu()
        let root = NSMenuItem()
        let file = NSMenu()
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
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.transient]
        panel.title = "Today"
        panel.delegate = self
        panel.contentView = NSHostingView(rootView:Panel(m:model))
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
        show()
    }

    @objc func refresh() { model.refresh() }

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

    @objc func preferences() { model.mode = .settings; model.focus = nil; show() }
    @objc func openFolder() { model.openFolder() }

    func toggle() {
        guard NSApp.modalWindow == nil else { return }
        if panel.isVisible && panel.isKeyWindow { dismiss() } else { show() }
    }

    func show() {
        if !NSApp.isActive { previous = NSWorkspace.shared.frontmostApplication }
        model.refresh()
        if model.mode == .list && model.input.isEmpty {
            model.go(model.today)
            model.focus = .add
        }
        if let screen = NSScreen.screens.first(where:{ $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main {
            let f = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x:f.midX - Panel.width/2,y:f.midY - Panel.height/2))
        }
        NSApp.activate(ignoringOtherApps:true)
        panel.makeKeyAndOrderFront(nil)
    }

    func dismiss() {
        panel.orderOut(nil)
        if let previous, !previous.isTerminated { previous.activate(options:[]) }
        self.previous = nil
    }

    func applicationDidResignActive(_ notification: Notification) {
        if NSApp.modalWindow == nil { panel.orderOut(nil) }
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
