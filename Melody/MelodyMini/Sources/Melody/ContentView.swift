import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Bảng màu

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

enum Layout {
    /// Khoảng cách đều quanh khung danh sách (trên, phải, dưới)
    static let margin: CGFloat = 16
    /// Chiều cao vùng thanh tiêu đề ẩn (chỗ 3 nút đỏ-vàng-xanh)
    static let titleBar: CGFloat = 28
}

enum Theme {
    /// Bản Mini: tông trắng đen phẳng, không gradient (2 màu giống nhau = màu đặc)
    static let mono: [Color] = [Color(white: 0.3), Color(white: 0.3)]

    static func palette(_ track: Track?) -> [Color] { mono }

    static let base = Color(hex: 0x0B0B0B)
}

func formatTime(_ t: Double) -> String {
    guard t.isFinite, t > 0 else { return "0:00" }
    let s = Int(t)
    return String(format: "%d:%02d", s / 60, s % 60)
}

// MARK: - Màn hình chính

struct ContentView: View {
    @EnvironmentObject var model: PlayerModel
    @State private var dropTargeted = false

    @ViewBuilder
    private var dropOverlay: some View {
        if dropTargeted {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 3, dash: [12, 8]))
                .foregroundColor(.white.opacity(0.8))
                .background(RoundedRectangle(cornerRadius: 24).fill(Color.white.opacity(0.06)))
                .overlay(
                    HStack(spacing: 8) {
                        Sym("square.and.arrow.down", size: 18, weight: .bold)
                        Text("Thả Để Thêm Vào Danh Sách")
                    }
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                )
                .padding(14)
                .allowsHitTesting(false)
        }
    }

    var body: some View {
        let colors = Theme.palette(model.currentTrack)
        // Bản Mini: không còn cột trái, chỉ còn danh sách phát
        PlaylistView()
            .frame(maxHeight: .infinity)
            .padding(.horizontal, Layout.margin)
            // Phía trên đã có thanh tiêu đề ẩn (~28pt) nên chỉ cần bù phần còn lại
            .padding(.top, max(0, Layout.margin - Layout.titleBar))
            .padding(.bottom, Layout.margin)
            .frame(maxWidth: .infinity)
        .background(AnimatedBackground(colors: colors).ignoresSafeArea())
        .overlay(dropOverlay.ignoresSafeArea())
        .foregroundColor(.white)
        .preferredColorScheme(.dark)
        .onDrop(of: [UTType.fileURL], isTargeted: $dropTargeted) { providers in
            let m = model
            for p in providers {
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    if let url = url {
                        Task { @MainActor in m.addURLs([url]) }
                    }
                }
            }
            return true
        }
    }
}

// MARK: - Nền chuyển động

struct AnimatedBackground: View {
    var colors: [Color]

    // Bản Mini: nền đen phẳng, không còn vệt màu mờ chuyển động
    var body: some View {
        Theme.base.ignoresSafeArea()
    }
}

// MARK: - Âm lượng

/// Icon loa tròn trên đầu danh sách.
/// Bấm: hiện bảng trượt nhỏ. Lăn chuột trên icon: tăng / giảm âm lượng.
struct VolumeButton: View {
    @EnvironmentObject var model: PlayerModel
    @State private var showSlider = false
    @State private var hover = false
    @State private var scrollMonitor: Any?

    var body: some View {
        Button { showSlider.toggle() } label: {
            Sym(volumeIcon, size: 14, weight: .bold)
                .foregroundColor(.white)
                .frame(width: PillButtonStyle.height, height: PillButtonStyle.height)
                .background(Circle().fill(Color(white: 0.3)))
                .overlay(Circle().fill(Color.white.opacity(hover ? 0.15 : 0)))
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle())
        .help("Âm Lượng \(volumePercent) · Lăn Chuột Để Chỉnh")
        .onHover { h in
            hover = h
            h ? startScrollMonitor() : stopScrollMonitor()
        }
        .onDisappear { stopScrollMonitor() }
        .popover(isPresented: $showSlider, arrowEdge: .bottom) {
            HStack(spacing: 10) {
                Button { model.toggleMute() } label: {
                    Sym(volumeIcon, size: 11, weight: .semibold)
                        .foregroundColor(.white)
                        .frame(width: 18, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .help("Tắt / Bật Tiếng")
                SlimSlider(value: Double(model.volume), total: 1,
                           colors: Theme.palette(nil), live: true) {
                    model.volume = Float($0)
                }
                .frame(width: 100, height: 14)
                Text(volumePercent)
                    .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundColor(.white.opacity(0.85))
                    .frame(width: 30, alignment: .trailing)
            }
            .padding(.horizontal, 10.5)
            .padding(.vertical, 7.5)
            .preferredColorScheme(.dark)
        }
    }

    private func startScrollMonitor() {
        guard scrollMonitor == nil else { return }
        let m = model
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { e in
            let step: CGFloat = e.hasPreciseScrollingDeltas ? e.scrollingDeltaY / 300 : e.scrollingDeltaY * 0.05
            MainActor.assumeIsolated {
                m.volume = Float(min(1, max(0, CGFloat(m.volume) + step)))
            }
            return nil   // đang trỏ vào icon loa thì không cuộn danh sách
        }
    }

    private func stopScrollMonitor() {
        if let mon = scrollMonitor { NSEvent.removeMonitor(mon) }
        scrollMonitor = nil
    }

    private var volumePercent: String {
        let p: Int = Int((model.volume * 100).rounded())
        return "\(p)%"
    }

    private var volumeIcon: String {
        switch model.volume {
        case 0: return "speaker.slash.fill"
        case ..<0.34: return "speaker.wave.1.fill"
        case ..<0.67: return "speaker.wave.2.fill"
        default: return "speaker.wave.3.fill"
        }
    }
}

// MARK: - Danh sách phát

struct PlaylistView: View {
    @EnvironmentObject var model: PlayerModel
    @State private var showOptions = false
    @State private var optionsHover = false

    var body: some View {
        let accent = Theme.palette(model.currentTrack)

        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Danh Sách Phát")
                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                    Text(playlistSummary)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.55))
                }
                Spacer()
                VolumeButton()
                Button { model.openPanel() } label: {
                    HStack(spacing: 6) {
                        Sym("plus", size: 12, weight: .bold)
                        Text("Thêm Nhạc")
                    }
                }
                .buttonStyle(PillButtonStyle(colors: accent))
                .help("Thêm Bài Hát Hoặc Thư Mục (⌘O)")
                Button { showOptions.toggle() } label: {
                    Sym("ellipsis", size: 14, weight: .bold)
                        .foregroundColor(.white)
                        .frame(width: PillButtonStyle.height, height: PillButtonStyle.height)
                        .background(
                            Circle().fill(LinearGradient(colors: accent,
                                                         startPoint: .leading,
                                                         endPoint: .trailing))
                        )
                        .overlay(Circle().fill(Color.white.opacity(optionsHover ? 0.15 : 0)))
                        .shadow(color: (accent.first ?? .pink).opacity(optionsHover ? 0.7 : 0.4),
                                radius: optionsHover ? 12 : 8, y: 4)
                        .scaleEffect(optionsHover ? 1.06 : 1)
                        .contentShape(Circle())
                }
                .buttonStyle(PressStyle())
                .onHover { optionsHover = $0 }
                .animation(.easeOut(duration: 0.15), value: optionsHover)
                .help("Tuỳ Chọn")
                .popover(isPresented: $showOptions, arrowEdge: .bottom) {
                    ClearAllMenu(colors: accent, disabled: model.tracks.isEmpty) {
                        showOptions = false
                        model.clearAll()
                    }
                }
            }

            if model.tracks.isEmpty {
                EmptyStateView(colors: accent)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(Array(model.tracks.enumerated()), id: \.element.id) { item in
                            TrackRow(track: item.element, index: item.offset)
                        }
                    }
                    .padding(.vertical, 4)
                    .padding(.trailing, 24)   // chừa chỗ cho thanh cuộn, không dính vào cột thời gian
                }
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(RaisedPanel(cornerRadius: 26))
    }
}

/// Khung vuông bo góc nổi lên kiểu 3D (trắng đen):
/// bóng tối phía dưới-phải, ánh sáng nhẹ phía trên-trái, viền sáng mảnh ở mép trên.
struct RaisedPanel: View {
    var cornerRadius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        shape
            .fill(
                LinearGradient(colors: [Color(white: 0.16), Color(white: 0.10)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            .overlay(
                shape.strokeBorder(
                    LinearGradient(colors: [Color.white.opacity(0.18), Color.white.opacity(0.02)],
                                   startPoint: .top, endPoint: .bottom),
                    lineWidth: 1
                )
            )
            .shadow(color: Color.black.opacity(0.85), radius: 12, x: 6, y: 8)
            .shadow(color: Color.white.opacity(0.06), radius: 8, x: -4, y: -4)
    }
}

extension PlaylistView {
    var playlistSummary: String {
        let total: Double = model.tracks.reduce(0.0) { $0 + $1.duration }
        return "\(model.tracks.count) Bài Hát · " + formatLong(total)
    }
}

func formatLong(_ t: Double) -> String {
    guard t.isFinite, t > 0 else { return "0 Phút" }
    let s: Int = Int(t)
    let h: Int = s / 3600
    let m: Int = (s % 3600) / 60
    if h > 0 { return "\(h) Giờ \(m) Phút" }
    return "\(m) Phút \(s % 60) Giây"
}

struct TrackRow: View {
    @EnvironmentObject var model: PlayerModel
    let track: Track
    let index: Int
    @State private var hover = false

    var body: some View {
        // Dùng chung bảng màu của bài đang phát (đọc trực tiếp từ model)
        // để danh sách luôn cùng màu với nền
        let colors = Theme.palette(model.currentTrack)
        let isCurrent = model.currentIndex == index

        HStack(spacing: 12) {
            ZStack {
                if let art = track.artwork {
                    Image(nsImage: art)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                    if !(isCurrent || hover) {
                        Sym("music.note", size: 11, weight: .bold)
                    }
                }
                if isCurrent || hover {
                    Color.black.opacity(0.35)
                    if isCurrent && model.isPlaying && !hover {
                        EqualizerBars(animating: true)
                            .scaleEffect(0.75)
                    } else {
                        Sym(isCurrent && model.isPlaying ? "pause.fill" : "play.fill", size: 11, weight: .bold)
                    }
                }
            }
            .frame(width: 32, height: 32)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(track.title)
                    .font(.system(size: 14, weight: isCurrent ? .bold : .semibold, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            if hover {
                Button { model.remove(track) } label: {
                    Sym("xmark", size: 11, weight: .bold)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Color.white.opacity(0.12)))
                }
                .buttonStyle(.plain)
                .help("Xoá Khỏi Danh Sách")
            }

            Text(timeText(isCurrent: isCurrent))
                .font(.system(size: 12, weight: isCurrent ? .bold : .medium, design: .rounded).monospacedDigit())
                .foregroundColor(isCurrent ? .white.opacity(0.9) : .white.opacity(0.5))
                .frame(minWidth: isCurrent ? 96 : 44, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(rowFill(isCurrent: isCurrent, colors: colors))
        )
        .contentShape(Rectangle())
        .onTapGesture { model.play(track) }
        .onHover { hover = $0 }
        .contextMenu {
            Button("Phát") { model.play(track) }
            Button("Hiện Trong Finder") { NSWorkspace.shared.activateFileViewerSelecting([track.url]) }
            Divider()
            Button("Xoá Khỏi Danh Sách", role: .destructive) { model.remove(track) }
        }
        .animation(.easeOut(duration: 0.15), value: hover)
    }

    private func timeText(isCurrent: Bool) -> String {
        guard isCurrent, model.duration > 0 else { return formatTime(track.duration) }
        // Bài đang phát: thời gian đã chạy / tổng thời gian
        return formatTime(model.currentTime) + " / " + formatTime(model.duration)
    }

    private func rowFill(isCurrent: Bool, colors: [Color]) -> AnyShapeStyle {
        if isCurrent {
            return AnyShapeStyle(Color.white.opacity(0.12))
        }
        let a: Double = hover ? 0.07 : 0
        return AnyShapeStyle(Color.white.opacity(a))
    }
}

struct EmptyStateView: View {
    @EnvironmentObject var model: PlayerModel
    var colors: [Color]

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 72, height: 72)
                    .shadow(color: (colors.first ?? .pink).opacity(0.5), radius: 16, y: 6)
                Sym("music.note.list", size: 30, weight: .bold)
            }
            // Bản Mini: bỏ dòng "Chưa Có Bài Hát Nào"
            Text("Kéo Thả File Nhạc Hoặc Cả Thư Mục Vào Cửa Sổ.")
                .multilineTextAlignment(.center)
                .lineLimit(1)
                .fixedSize()   // luôn hiện đủ chữ, không bị cắt thành "…"
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundColor(.white.opacity(0.55))
            Button { model.openPanel() } label: {
                HStack(spacing: 6) {
                    Sym("folder.badge.plus", size: 12, weight: .bold)
                    Text("Chọn Nhạc…")
                }
            }
            .buttonStyle(PillButtonStyle(colors: colors))
            .offset(y: 10)   // hạ nút Chọn Nhạc xuống 10pt
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Thành phần nhỏ

/// Vẽ icon SF Symbols qua AppKit (Image(systemName:) không hiển thị trên máy này)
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

struct ClearAllMenu: View {
    var colors: [Color]
    var disabled: Bool
    var action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Sym("trash", size: 10, weight: .semibold)
                Text("Xoá Toàn Bộ")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
            }
            // Bản Mini: không có nền bên trong, chữ và icon màu trắng
            .foregroundColor(.white)
            .padding(.horizontal, 10)
            .frame(height: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .disabled(disabled)
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.15), value: hover)
        .padding(4.5)
        .preferredColorScheme(.dark)
    }

}

struct SlimSlider: View {
    var value: Double
    var total: Double
    var colors: [Color]
    var live: Bool
    var knobIcon: String? = nil
    var onChange: (Double) -> Void

    @State private var dragValue: Double? = nil
    @State private var hovering = false

    var body: some View {
        GeometryReader { geo in
            let width: CGFloat = max(geo.size.width, 1)
            let frac: CGFloat = fraction()
            let active: Bool = hovering || dragValue != nil
            let barH: CGFloat = active ? 8 : 5
            let fillW: CGFloat = max(width * frac, barH)
            let knobSize: CGFloat = knobIcon == nil ? 14 : 24
            let knobX: CGFloat = knobOffset(width: width, frac: frac, size: knobSize)
            let showKnob: Bool = active || knobIcon != nil

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.16))
                    .frame(height: barH)
                Capsule()
                    .fill(Color.white)
                    .frame(width: fillW, height: barH)
                ZStack {
                    Circle()
                        .fill(Color.white)
                        .shadow(color: .black.opacity(0.3), radius: 3)
                    if let icon = knobIcon {
                        Sym(icon, size: 10, weight: .bold)
                            .foregroundStyle(LinearGradient(colors: colors,
                                                            startPoint: .topLeading,
                                                            endPoint: .bottomTrailing))
                    }
                }
                .frame(width: knobSize, height: knobSize)
                .offset(x: knobX)
                .opacity(showKnob ? 1 : 0)
            }
            .frame(width: width, height: geo.size.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        let v: Double = valueAt(g.location.x, width: width)
                        dragValue = v
                        if live { onChange(v) }
                    }
                    .onEnded { g in
                        let v: Double = valueAt(g.location.x, width: width)
                        onChange(v)
                        dragValue = nil
                    }
            )
            .onHover { hovering = $0 }
        }
        .frame(height: knobIcon == nil ? 16 : 26)
        .animation(.easeOut(duration: 0.15), value: hovering)
    }

    private func knobOffset(width: CGFloat, frac: CGFloat, size: CGFloat) -> CGFloat {
        let x: CGFloat = width * frac - size / 2
        guard knobIcon != nil else { return x }
        return min(max(x, 0), width - size)
    }

    private func fraction() -> CGFloat {
        guard total > 0 else { return 0 }
        let shown: Double = dragValue ?? value
        let f: Double = min(max(shown / total, 0), 1)
        return CGFloat(f)
    }

    private func valueAt(_ x: CGFloat, width: CGFloat) -> Double {
        let f: Double = Double(min(max(x / width, 0), 1))
        return f * total
    }
}

struct EqualizerBars: View {
    var animating: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !animating)) { ctx in
            let t: Double = ctx.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<3, id: \.self) { i in
                    Capsule()
                        .fill(Color.white)
                        .frame(width: 3, height: barHeight(i, t))
                }
            }
            .frame(height: 14, alignment: .bottom)
        }
    }

    private func barHeight(_ i: Int, _ t: Double) -> CGFloat {
        guard animating else { return 5 }
        let k: Double = Double(i)
        let speed: Double = 4.0 + k * 1.3
        let wave: Double = abs(sin(t * speed + k))
        return CGFloat(4.0 + 10.0 * wave)
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct PillButtonStyle: ButtonStyle {
    static let height: CGFloat = 34
    var colors: [Color]

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundColor(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .frame(minWidth: 110, minHeight: PillButtonStyle.height,
                   maxHeight: PillButtonStyle.height, alignment: .center)
            .background(Capsule().fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)))
            .shadow(color: (colors.first ?? .pink).opacity(0.4), radius: 8, y: 4)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}
