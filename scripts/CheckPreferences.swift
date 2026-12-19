import Foundation
import ServiceManagement
import TodayCore

// Exercise the settings without adding a login item or changing anyone's Dock.
private final class FakeLoginItem: LoginItem {
    enum Failure: Error { case unavailable }
    var status: SMAppService.Status = .notRegistered
    var nextStatus: SMAppService.Status = .enabled
    var fail = false
    var changes = 0
    func register() throws {
        if fail { throw Failure.unavailable }
        changes += 1
        status = nextStatus
    }
    func unregister() throws {
        if fail { throw Failure.unavailable }
        changes += 1
        status = .notRegistered
    }
}

@main
struct CheckPreferences {
    static func main() {
        let suite = "Today.Tests." + UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        let login = FakeLoginItem()
        let model = Model(book:nil,defaults:defaults,loginItem:login)
        precondition(!model.showInDock && model.shortcut == .optionSpace)
        var policy = false
        model.applyDock = { policy = $0; return true }
        model.setDock(true)
        precondition(policy && Model(book:nil,defaults:defaults).showInDock)
        model.applyDock = { _ in false }
        model.setDock(false)
        precondition(model.showInDock && defaults.bool(forKey:"showInDock"))
        model.applyDock = { policy = $0; return true }
        model.setDock(false)
        precondition(!policy && !Model(book:nil,defaults:defaults).showInDock)
        precondition(model.shortcut == .optionSpace)
        print("PASS  Dock defaults, persistence and failed policy changes")

        model.refreshLogin()
        precondition(model.loginStatus == .notRegistered && login.changes == 0)
        model.setLogin(true)
        model.setLogin(true)
        precondition(model.loginStatus == .enabled && login.changes == 1)
        model.setLogin(false)
        precondition(model.loginStatus == .notRegistered && login.changes == 2)
        login.nextStatus = .requiresApproval
        model.setLogin(true)
        precondition(model.loginStatus == .requiresApproval)
        login.status = .enabled
        model.refreshLogin()
        precondition(model.loginStatus == .enabled && login.changes == 3)
        print("PASS  Login registration, approval and external changes")

        login.fail = true
        model.setLogin(false)
        precondition(model.loginStatus == .enabled && !model.loginIssue.isEmpty)
        login.status = .notRegistered
        model.setLogin(true)
        precondition(model.loginStatus == .notRegistered && !model.loginIssue.isEmpty)
        login.fail = false
        login.nextStatus = .enabled
        model.setLogin(true)
        precondition(model.loginStatus == .enabled && model.loginIssue.isEmpty)
        print("PASS  Login error recovery")
    }
}
