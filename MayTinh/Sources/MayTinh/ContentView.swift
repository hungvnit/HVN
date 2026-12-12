import SwiftUI
import AppKit

// MARK: Bảng màu đen cam

extension Color {
    static func hex(_ hex: UInt32) -> Color {
        Color(.sRGB,
              red: Double((hex >> 16) & 0xFF) / 255,
              green: Double((hex >> 8) & 0xFF) / 255,
              blue: Double(hex & 0xFF) / 255,
              opacity: 1)
    }

    static let calcBg = hex(0x0e0e0e)
    static let calcPanel = hex(0x1c1c1e)
    static let calcScreen = hex(0x050505)
    static let calcScreenText = hex(0xffffff)
    static let calcMuted = hex(0xff9f43)
    static let calcKey = hex(0x3a3a3c)
    static let calcKeyText = hex(0xffffff)
    static let calcUtil = hex(0x636366)
    static let calcUtilText = hex(0xffffff)
    static let calcOp = hex(0xff9500)
    static let calcOpText = hex(0xffffff)
    static let calcEq = hex(0xff6a00)
    static let calcEqText = hex(0xffffff)
}

// MARK: Giao diện

struct ContentView: View {
    @EnvironmentObject private var engine: CalculatorEngine

    private let gap: CGFloat = 8
    static let margin: CGFloat = 15
    static let topMargin: CGFloat = 30
    /// Chiều cao dải thanh tiêu đề ẩn (đo được trên máy này)
    static let titleBarInset: CGFloat = 28

    var body: some View {
        VStack(spacing: 12) {
            screen
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: gap), count: 4),
                      spacing: gap) {
                key("AC", .util) { engine.clear() }
                key("+/−", .util) { engine.toggleSign() }
                key("%", .util) { engine.percent() }
                opKey(.divide)
                digit("7"); digit("8"); digit("9"); opKey(.multiply)
                digit("4"); digit("5"); digit("6"); opKey(.subtract)
                digit("1"); digit("2"); digit("3"); opKey(.add)
                digit("0")
                key(",", .number) { engine.inputDecimal() }
                CalcKey(style: .util, action: { engine.backspace() }) {
                    Sym("delete.left", size: 16, weight: .semibold)
                }
                key("=", .equals) { engine.equals() }
            }
        }
        .padding(12)
        .frame(width: 264)
        .background(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(LinearGradient(colors: [.hex(0x2a2a2c), .calcPanel],
                                     startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.6), radius: 10, y: 6)
        )
        // Lề: trái, phải, dưới 15pt; trên 30pt (tính từ mép cửa sổ) để 3 nút cửa sổ (cao tới 22pt) không đè lên thân máy
        .padding(.horizontal, Self.margin)
        .padding(.bottom, Self.margin)
        // macOS chừa sẵn dải 28pt cho thanh tiêu đề ẩn; lề âm kéo thân máy lên
        // để mép trên chỉ còn cách mép cửa sổ 15pt
        .padding(.top, Self.topMargin - Self.titleBarInset)
        .background(Color.calcBg.ignoresSafeArea())
        .background(KeyboardHandler(engine: engine))
    }

    private var screen: some View {
        let value = engine.displayText
        return VStack(alignment: .trailing, spacing: 0) {
            Text(engine.expressionText)
                .font(.system(size: 12))
                .foregroundColor(.calcMuted)
                .frame(minHeight: 15, alignment: .bottomTrailing)
            Text(value)
                .font(.system(size: value.count > 10 ? 22 : 30, weight: .semibold))
                .foregroundColor(engine.hasError ? .calcOp : .calcScreenText)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .textSelection(.enabled)
                // Chiều cao cố định bằng dòng chữ cỡ 30: câu dài thu nhỏ chữ nhưng màn hình không nhảy
                .frame(height: 36, alignment: .trailing)
        }
        .frame(maxWidth: .infinity, alignment: .bottomTrailing)
        // Giữ đúng chiều cao, không để cửa sổ ép màn hình số nhỏ lại
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color.calcScreen)
                // màn hình lõm vào
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .stroke(LinearGradient(colors: [.black, .white.opacity(0.12)],
                                           startPoint: .top, endPoint: .bottom), lineWidth: 1.5))
        )
    }

    private func digit(_ d: String) -> some View {
        key(d, .number) { engine.inputDigit(d) }
    }

    private func opKey(_ op: CalcOperation) -> some View {
        key(op.symbol, .op) { engine.setOperation(op) }
    }

    private func key(_ title: String, _ style: KeyStyle, _ action: @escaping () -> Void) -> some View {
        CalcKey(style: style, action: action) {
            Text(title).font(.system(size: 18, weight: .semibold))
        }
    }
}

enum KeyStyle {
    case number, util, op, equals

    var background: Color {
        switch self {
        case .number: return .calcKey
        case .util: return .calcUtil
        case .op: return .calcOp
        case .equals: return .calcEq
        }
    }

    var foreground: Color {
        switch self {
        case .number: return .calcKeyText
        case .util: return .calcUtilText
        case .op: return .calcOpText
        case .equals: return .calcEqText
        }
    }
}

struct CalcKey<Label: View>: View {
    let style: KeyStyle
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    var body: some View {
        Button(action: action) {
            label()
                .foregroundColor(style.foreground)
                .shadow(color: .black.opacity(0.35), radius: 0, y: 1)
        }
        .buttonStyle(Key3DStyle(color: style.background))
    }
}

/// Nút nổi 3D: mặt trên sáng dần, viền sáng phía trên, đế tối và bóng đổ.
/// Khi bấm, nút lún xuống và bóng thu lại.
struct Key3DStyle: ButtonStyle {
    let color: Color
    private let radius: CGFloat = 5
    private let height: CGFloat = 46
    private let depth: CGFloat = 4

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return ZStack {
            // Đế nút (phần cạnh dày bên dưới)
            shape
                .fill(color)
                .overlay(shape.fill(Color.black.opacity(0.45)))
                .offset(y: depth)
            // Mặt nút
            ZStack {
                shape.fill(color)
                shape.fill(LinearGradient(colors: [.white.opacity(0.28), .clear, .black.opacity(0.18)],
                                          startPoint: .top, endPoint: .bottom))
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.05)],
                                                  startPoint: .top, endPoint: .bottom), lineWidth: 1)
                configuration.label
            }
            .offset(y: pressed ? depth - 1 : 0)
            .brightness(pressed ? -0.06 : 0)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .padding(.bottom, depth)
        .shadow(color: .black.opacity(pressed ? 0.3 : 0.55), radius: pressed ? 1 : 4, y: pressed ? 1 : 4)
        .contentShape(Rectangle())
        .animation(.easeOut(duration: 0.06), value: pressed)
    }
}

// MARK: Icon (theo CLAUDE.md: không dùng Image(systemName:) vì trên máy này không hiện)

struct Sym: View {
    let name: String
    let size: CGFloat
    let weight: Font.Weight

    init(_ name: String, size: CGFloat, weight: Font.Weight = .regular) {
        self.name = name
        self.size = size
        self.weight = weight
    }

    var body: some View {
        if let img = Sym.make(name, size: size, weight: weight) {
            Image(nsImage: img)
                .renderingMode(.template)
        } else {
            Color.clear.frame(width: size, height: size)
        }
    }

    static func make(_ name: String, size: CGFloat, weight: Font.Weight) -> NSImage? {
        let w: NSFont.Weight
        if weight == .bold { w = .bold }
        else if weight == .heavy { w = .heavy }
        else if weight == .semibold { w = .semibold }
        else if weight == .medium { w = .medium }
        else { w = .regular }
        let cfg = NSImage.SymbolConfiguration(pointSize: size, weight: w)
        guard let base = NSImage(systemSymbolName: name, accessibilityDescription: nil),
              let img = base.withSymbolConfiguration(cfg) else { return nil }
        img.isTemplate = true
        return img
    }
}

// MARK: Bàn phím

/// Số, + - * /, Enter / =, Esc (xoá hết), Delete (xoá lùi), % và , hoặc .
struct KeyboardHandler: NSViewRepresentable {
    let engine: CalculatorEngine

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated { context.coordinator.handle(event) } ? nil : event
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(engine: engine) }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        if let m = coordinator.monitor { NSEvent.removeMonitor(m) }
    }

    @MainActor
    final class Coordinator {
        let engine: CalculatorEngine
        var monitor: Any?
        init(engine: CalculatorEngine) { self.engine = engine }

        func handle(_ event: NSEvent) -> Bool {
            if event.modifierFlags.contains(.command) { return false }
            switch event.keyCode {
            case 36, 76: engine.equals(); return true      // Return, Enter
            case 53: engine.clear(); return true            // Esc
            case 51: engine.backspace(); return true        // Delete
            default: break
            }
            guard let ch = event.charactersIgnoringModifiers else { return false }
            switch ch {
            case "0"..."9": engine.inputDigit(ch)
            case ".", ",": engine.inputDecimal()
            case "+": engine.setOperation(.add)
            case "-": engine.setOperation(.subtract)
            case "*", "x": engine.setOperation(.multiply)
            case "/": engine.setOperation(.divide)
            case "=": engine.equals()
            case "%": engine.percent()
            default: return false
            }
            return true
        }
    }
}
