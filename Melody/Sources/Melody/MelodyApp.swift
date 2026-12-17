import SwiftUI
import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Các menu hệ thống bị ẩn (tiếng Anh / tiếng Việt)
    private static let hiddenMenus: Set<String> = [
        "Edit", "Sửa", "View", "Xem", "Window", "Cửa sổ", "Cửa Sổ", "Format", "Định dạng",
        "Help", "Trợ giúp", "Trợ Giúp"
    ]

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Tắt tính năng tab cửa sổ
        NSWindow.allowsAutomaticWindowTabbing = false
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
        UserDefaults.standard.set(false, forKey: "NSFullScreenMenuItemEverywhere")
        pruneMenus()
        // SwiftUI có thể dựng lại menu, nên kiểm tra lại mỗi khi app cập nhật
        NotificationCenter.default.addObserver(forName: NSApplication.didUpdateNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            guard let s = self else { return }
            MainActor.assumeIsolated {
                s.pruneMenus()
                s.fixAboutPanel()
                WindowMode.disableZoomButton()
            }
        }
        // Khi SwiftUI thêm mục vào menu (lúc mới mở app), sửa ngay để lần đầu mở menu đã đúng chữ
        NotificationCenter.default.addObserver(forName: NSMenu.didAddItemNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.async {
                guard let s = self else { return }
                MainActor.assumeIsolated { s.pruneMenus() }
            }
        }
        DispatchQueue.main.async { [weak self] in self?.pruneMenus() }
        WindowMode.placeAtLaunch()
    }

    func pruneMenus() {
        guard let main = NSApp.mainMenu else { return }

        // Menu "Melody": chỉ giữ Giới Thiệu và Thoát
        if let appMenu = main.items.first?.submenu {
            let keep: Set<String> = ["orderFrontStandardAboutPanel:", "showAbout:", "terminate:"]
            for item in appMenu.items.reversed() {
                let sel: String = item.action.map { NSStringFromSelector($0) } ?? ""
                if !keep.contains(sel) && !item.isSeparatorItem {
                    appMenu.removeItem(item)
                }
            }
            // Gộp các dòng kẻ thừa, chỉ để 1 dòng giữa 2 mục
            var lastWasSeparator = true
            for item in appMenu.items {
                if item.isSeparatorItem {
                    if lastWasSeparator { appMenu.removeItem(item) } else { lastWasSeparator = true }
                } else {
                    lastWasSeparator = false
                }
            }
            if let last = appMenu.items.last, last.isSeparatorItem { appMenu.removeItem(last) }
            // Đổi "Giới thiệu về Melody" thành "Về Melody"
            // và cho mục này mở cửa sổ Giới Thiệu qua showAbout để chữ đúng ngay lần đầu
            for item in appMenu.items where item.action == #selector(NSApplication.orderFrontStandardAboutPanel(_:))
                                            || item.action == #selector(AppDelegate.showAbout(_:)) {
                if item.title != "Về Melody" { item.title = "Về Melody" }
                if item.action != #selector(AppDelegate.showAbout(_:)) {
                    item.action = #selector(AppDelegate.showAbout(_:))
                    item.target = self
                }
            }
        }
        for item in main.items.reversed() {
            let title: String = item.submenu?.title ?? item.title
            if Self.hiddenMenus.contains(title) || Self.hiddenMenus.contains(item.title) {
                main.removeItem(item)
            }
        }
        titleCaseMenu(main)
    }

    /// Viết hoa chữ cái đầu của mỗi từ (theo CLAUDE.md), giữ nguyên các chữ còn lại
    static func titleCased(_ text: String) -> String {
        var result = ""
        var atWordStart = true
        for ch in text {
            if ch.isWhitespace || ch == "/" || ch == "(" {
                atWordStart = true
                result.append(ch)
            } else if atWordStart {
                result += String(ch).uppercased()
                atWordStart = false
            } else {
                result.append(ch)
            }
        }
        return result
    }

    /// Áp dụng viết hoa chữ đầu cho mọi mục menu hệ thống (Tệp, Đóng, Thoát…)
    func titleCaseMenu(_ menu: NSMenu) {
        let menuTitle = Self.titleCased(menu.title)
        if menu.title != menuTitle { menu.title = menuTitle }
        for item in menu.items where !item.isSeparatorItem {
            let t = Self.titleCased(item.title)
            if item.title != t { item.title = t }
            if let sub = item.submenu { titleCaseMenu(sub) }
        }
    }

    /// Mở cửa sổ "Về …" rồi sửa chữ ngay, không đợi lần cập nhật sau
    @objc func showAbout(_ sender: Any?) {
        NSApp.orderFrontStandardAboutPanel(nil)
        fixAboutPanel()
        DispatchQueue.main.async { [weak self] in self?.fixAboutPanel() }
    }

    /// Cửa sổ "Về Melody": macOS ghi "Phiên bản 1.0 (HVN)", đổi thành "Phiên Bản 1.0 (HVN)"
    func fixAboutPanel() {
        for window in NSApp.windows where window is NSPanel && window.isVisible {
            guard let root = window.contentView else { continue }
            fixVersionLabels(in: root)
        }
    }

    private func fixVersionLabels(in view: NSView) {
        if let field = view as? NSTextField, field.stringValue.hasPrefix("Phiên bản") {
            let fixed = Self.titleCased(field.stringValue)
            if field.stringValue != fixed { field.stringValue = fixed }
        }
        for sub in view.subviews { fixVersionLabels(in: sub) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@main
struct MelodyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    // Không dùng @StateObject ở đây: nếu App theo dõi model thì menu bị dựng lại liên tục
    private let model = PlayerModel.shared

    init() {
        // Luôn hiển thị menu hệ thống bằng tiếng Việt
        UserDefaults.standard.set(["vi"], forKey: "AppleLanguages")
        // Mỗi lần mở app luôn bắt đầu bằng giao diện Full
        UserDefaults.standard.set(false, forKey: WindowMode.key)
    }

    var body: some Scene {
        Window("Melody", id: "main") {
            RootView()
                .environmentObject(model)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 980, height: 560)
        .windowResizability(.contentSize)
        .commands {
            // Menu Melody: chỉ giữ Giới Thiệu và Thoát
            CommandGroup(replacing: .appSettings) { }
            CommandGroup(replacing: .systemServices) { }
            CommandGroup(replacing: .appVisibility) { }
        }
        .commands {
            // Bỏ nội dung menu Sửa, Xem, Cửa sổ
            CommandGroup(replacing: .undoRedo) { }
            CommandGroup(replacing: .pasteboard) { }
            CommandGroup(replacing: .textEditing) { }
            CommandGroup(replacing: .textFormatting) { }
            CommandGroup(replacing: .toolbar) { }
            CommandGroup(replacing: .help) { }
            CommandGroup(replacing: .sidebar) { }
            CommandGroup(replacing: .windowSize) { }
            CommandGroup(replacing: .windowArrangement) { }
            CommandGroup(replacing: .windowList) { }
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Thêm Nhạc…") { model.openPanel() }
                    .keyboardShortcut("o")
                Button("Thêm Nhạc Từ Google Drive…") { model.openGoogleDrive() }
                    .keyboardShortcut("o", modifiers: [.command, .shift])
            }
            CommandMenu("Điều Khiển") {
                Button("Phát / Tạm Dừng") { model.togglePlay() }
                    .keyboardShortcut("p")
                Button("Bài Tiếp Theo") { model.next() }
                    .keyboardShortcut(.rightArrow)
                Button("Bài Trước") { model.previous() }
                    .keyboardShortcut(.leftArrow)
                Divider()
                Button("Tăng Âm Lượng") { model.volume = min(1, model.volume + 0.1) }
                    .keyboardShortcut(.upArrow)
                Button("Giảm Âm Lượng") { model.volume = max(0, model.volume - 0.1) }
                    .keyboardShortcut(.downArrow)
                Divider()
                Button("Trộn Bài") { model.shuffle.toggle() }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
                Button("Chế Độ Lặp") { model.cycleRepeat() }
                    .keyboardShortcut("r", modifiers: [.command, .shift])
                Divider()
                Button("Đổi Giao Diện Full / Mini") { WindowMode.toggle() }
                    .keyboardShortcut("m", modifiers: [.command, .shift])
            }
        }
    }
}
