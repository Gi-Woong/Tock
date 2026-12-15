import AppKit
import Combine

final class AppDelegate: NSObject, NSApplicationDelegate {
    let controller = AppController()
    private var langWatch: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = makeMainMenu()
        controller.start()
        langWatch = Prefs.shared.$appLang.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in
            NSApp.mainMenu = self?.makeMainMenu()
        }
    }

    /// Dock 이나 Finder 에서 다시 열면 설정 창을 연다(메뉴 막대 아이콘을 꺼 둔 경우 대비).
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        controller.openSettings(tab: 0)
        return true
    }

    private func makeMainMenu() -> NSMenu {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: L("설정…"), action: #selector(AppController.openSettingsMenu), keyEquivalent: ",").target = controller
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L("Tock 종료"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)
        main.addItem(EditMenu.item())
        let winItem = NSMenuItem()
        let winMenu = NSMenu(title: L("윈도우"))
        winMenu.addItem(withTitle: L("닫기"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        winItem.submenu = winMenu
        main.addItem(winItem)
        return main
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
