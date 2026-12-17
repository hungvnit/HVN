import SwiftUI
import AppKit

/// Chuyển giữa giao diện Full và Mini trong cùng một cửa sổ.
/// Cả hai dùng chung PlayerModel nên nhạc không bị ngắt khi chuyển.
@MainActor
enum WindowMode {
    static let key = "miniMode"
    private static let fullWidthKey = "fullWidth"
    static let miniWidth: CGFloat = 600
    static let fullMinWidth: CGFloat = 900

    private static var switching = false

    /// Mờ dần → đổi giao diện, đổi cỡ và đặt ra giữa lúc cửa sổ đang ẩn → hiện dần.
    /// Nếu đổi ngay trước mắt thì thấy giật: SwiftUI đổi cỡ trước, rồi cửa sổ mới nhảy về giữa.
    static func toggle() {
        guard !switching else { return }
        let defaults = UserDefaults.standard
        let toMini = !defaults.bool(forKey: key)
        guard let window = mainWindow else {
            defaults.set(toMini, forKey: key)
            return
        }
        if toMini { defaults.set(Double(window.frame.width), forKey: fullWidthKey) }
        switching = true
        fade(window, to: 0, duration: 0.12)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            window.alphaValue = 0
            defaults.set(toMini, forKey: key)
            place(window, width: toMini ? miniWidth : savedFullWidth)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                fade(window, to: 1, duration: 0.18)
                switching = false
            }
        }
    }

    private static func fade(_ window: NSWindow, to alpha: CGFloat, duration: Double) {
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = duration
            ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            window.animator().alphaValue = alpha
        }
    }

    /// Lúc mở app: cửa sổ Full nằm giữa màn hình, kể cả khi lần trước tắt lúc đang ở Mini
    static func placeAtLaunch() {
        DispatchQueue.main.async {
            guard let window = mainWindow else { return }
            place(window, width: savedFullWidth)
        }
    }

    /// Tắt nút phóng to (nút xanh góc trên trái). SwiftUI có thể bật lại khi dựng cửa sổ
    /// hoặc đổi giao diện, nên được gọi lại mỗi khi app cập nhật.
    static func disableZoomButton() {
        guard let button = mainWindow?.standardWindowButton(.zoomButton), button.isEnabled else { return }
        button.isEnabled = false
    }

    private static var mainWindow: NSWindow? {
        NSApp.windows.first { $0.identifier?.rawValue == "main" }
    }

    private static var savedFullWidth: CGFloat {
        let saved = CGFloat(UserDefaults.standard.double(forKey: fullWidthKey))
        return saved > 0 ? max(fullMinWidth, saved) : 980
    }

    /// Đặt bề ngang và đưa cửa sổ ra giữa màn hình.
    /// Làm thêm một lần sau 0,1 giây vì chiều cao do nội dung quyết định, SwiftUI dựng xong mới biết.
    private static func place(_ window: NSWindow, width: CGFloat) {
        for delay in [0.0, 0.1] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                guard let screen = window.screen ?? NSScreen.main else { return }
                var f = window.frame
                f.size.width = width
                f.origin = CGPoint(x: (screen.frame.midX - f.width / 2).rounded(),
                                   y: (screen.frame.midY - f.height / 2).rounded())
                if window.frame != f { window.setFrame(f, display: true) }
            }
        }
    }
}

struct RootView: View {
    @AppStorage(WindowMode.key) private var mini = false

    var body: some View {
        if mini {
            MiniContentView()
        } else {
            ContentView()
                .frame(minWidth: WindowMode.fullMinWidth)
        }
    }
}

/// Nút tròn ở góc phải đầu danh sách, có trong cả hai giao diện
struct ModeSwitchButton: View {
    var colors: [Color]
    @AppStorage(WindowMode.key) private var mini = false

    var body: some View {
        CircleIconButton(icon: mini ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left",
                         colors: colors) { WindowMode.toggle() }
            .help(mini ? "Chuyển Sang Bản Full (⇧⌘M)" : "Chuyển Sang Bản Mini (⇧⌘M)")
            .accessibilityLabel(mini ? "Chuyển Sang Bản Full" : "Chuyển Sang Bản Mini")
    }
}

/// Nút tròn nổi có icon, dùng ở đầu danh sách phát
struct CircleIconButton: View {
    var icon: String
    var colors: [Color]
    var action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Sym(icon, size: 13, weight: .bold)
                .foregroundColor(.white)
                .frame(width: PillButtonStyle.height, height: PillButtonStyle.height)
                .background(
                    Circle().fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                        .raised3D(Circle())
                )
                .overlay(Circle().fill(Color.white.opacity(hover ? 0.15 : 0)))
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.15), value: hover)
    }
}
