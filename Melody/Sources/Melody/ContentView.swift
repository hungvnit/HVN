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
    static let margin: CGFloat = 28
    /// Chiều cao vùng thanh tiêu đề ẩn (chỗ 3 nút đỏ-vàng-xanh)
    static let titleBar: CGFloat = 28
}

struct LeftHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

enum Theme {
    /// Bảng màu dùng khi chưa có bài nào đang phát
    static let defaultPalette: [Color] = [Color(hex: 0xFF3CAC), Color(hex: 0x784BA0), Color(hex: 0x2B86C5)]

    static func palette(_ track: Track?) -> [Color] {
        guard let t = track else { return defaultPalette }
        return randomPalette(seed: t.paletteSeed)
    }

    /// Sinh gradient ngẫu nhiên (2–3 màu tươi, hài hoà) từ một seed.
    /// Cùng seed luôn cho cùng màu, nên mọi view của một bài hiển thị giống nhau.
    static func randomPalette(seed: UInt64) -> [Color] {
        var rng = SplitMix64(seed: seed)
        let base = Double.random(in: 0..<1, using: &rng)
        // Kiểu phối: các màu liền kề, bổ túc lệch, hoặc tam giác
        let offsets: [Double]
        switch Int.random(in: 0..<4, using: &rng) {
        case 0: offsets = [0, 0.08, 0.17]
        case 1: offsets = [0, 0.42]
        case 2: offsets = [0, 0.33, 0.66]
        default: offsets = [0, 0.12]
        }
        return offsets.map { off in
            var h = (base + off + Double.random(in: -0.02...0.02, using: &rng)).truncatingRemainder(dividingBy: 1)
            if h < 0 { h += 1 }
            return Color(hue: h,
                         saturation: Double.random(in: 0.6...0.9, using: &rng),
                         brightness: Double.random(in: 0.85...1.0, using: &rng))
        }
    }

    static let base = Color(hex: 0x0E0B1F)
}

func formatTime(_ t: Double) -> String {
    guard t.isFinite, t > 0 else { return "0:00" }
    let s = Int(t)
    return String(format: "%d:%02d", s / 60, s % 60)
}

struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

// MARK: - Màn hình chính

struct ContentView: View {
    @EnvironmentObject var model: PlayerModel
    @State private var leftHeight: CGFloat = 0

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            NowPlayingView()
                .frame(width: 360)
                .background(
                    GeometryReader { g in
                        Color.clear.preference(key: LeftHeightKey.self, value: g.size.height)
                    }
                )
            PlaylistView()
                .frame(height: leftHeight > 0 ? leftHeight : 480)
                .padding(.trailing, Layout.margin)
        }
        // Phía trên đã có thanh tiêu đề ẩn (~28pt) nên chỉ cần bù phần còn lại
        .padding(.top, max(0, Layout.margin - Layout.titleBar))
        .padding(.bottom, Layout.margin)
        .frame(maxWidth: .infinity)
        .onPreferenceChange(LeftHeightKey.self) { h in
            // Đổi chiều cao không kèm hiệu ứng để bố cục không bị nhún
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { leftHeight = h }
        }
        .modifier(MelodyWindowStyle())
    }
}

/// Phần chung của cả hai giao diện: nền chuyển màu, chữ trắng, kéo thả nhạc vào cửa sổ
struct MelodyWindowStyle: ViewModifier {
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

    func body(content: Content) -> some View {
        let colors = Theme.palette(model.currentTrack)
        content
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
    @State private var animate = false

    var body: some View {
        ZStack {
            Circle()
                .fill(colors.first ?? .pink)
                .frame(width: 560, height: 560)
                .blur(radius: 150)
                .opacity(0.55)
                .offset(x: animate ? -260 : -140, y: animate ? -200 : -60)
            Circle()
                .fill(colors.last ?? .blue)
                .frame(width: 520, height: 520)
                .blur(radius: 160)
                .opacity(0.45)
                .offset(x: animate ? 300 : 180, y: animate ? 220 : 100)
            Circle()
                .fill(colors.count > 2 ? colors[1] : (colors.first ?? .purple))
                .frame(width: 360, height: 360)
                .blur(radius: 140)
                .opacity(0.3)
                .offset(x: animate ? 60 : -40, y: animate ? -40 : 180)
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 1.2), value: colors)
        // Hiệu ứng lặp vô hạn chỉ gắn vào nền. Trước đây dùng withAnimation trong onAppear
        // nên các thay đổi bố cục cùng lúc (chiều cao cột trái) cũng bị lặp lên xuống mãi.
        .animation(.easeInOut(duration: 9).repeatForever(autoreverses: true), value: animate)
        .onAppear {
            DispatchQueue.main.async { animate = true }
        }
        // Màu nền đặt ngoài hiệu ứng lặp: nếu cửa sổ đổi cỡ đúng lúc hiệu ứng bắt đầu
        // (mở app, chuyển Mini → Full) thì nền không bị co giãn theo, lộ dải xám bên phải.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.base.ignoresSafeArea())
    }
}

// MARK: - Đang phát

struct NowPlayingView: View {
    @EnvironmentObject var model: PlayerModel

    var body: some View {
        let colors = Theme.palette(model.currentTrack)
        let track = model.currentTrack

        VStack(spacing: 18) {
            ArtworkView(image: track?.artwork, colors: colors, isPlaying: model.isPlaying)

            VStack(spacing: 5) {
                Text(track?.title ?? "Chưa Chọn Bài")
                    .font(.system(size: 21, weight: .bold, design: .rounded))
                    .lineLimit(1)
                // Luôn giữ chỗ cho dòng này để chiều cao cột trái không đổi
                Text(track == nil ? "Kéo Thả Nhạc Vào Cửa Sổ Để Bắt Đầu" : "Đang Tải Từ Google Drive…")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.6))
                    .lineLimit(1)
                    .opacity(track == nil || model.downloadingID != nil ? 1 : 0)
            }
            .padding(.horizontal, 8)

            VStack(spacing: 6) {
                SlimSlider(value: model.currentTime,
                           total: model.duration,
                           colors: colors,
                           live: false) { model.seek(to: $0) }
                HStack {
                    Text(formatTime(model.currentTime))
                    Spacer()
                    Text(remainingText)
                }
                .font(.system(size: 11, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundColor(.white.opacity(0.55))
            }

            HStack(spacing: 18) {
                IconButton(system: "shuffle", active: model.shuffle, tint: colors.first ?? .pink) {
                    model.shuffle.toggle()
                }
                .help("Trộn Bài")
                IconButton(system: "backward.fill", size: 20) { model.previous() }
                    .help("Bài Trước")

                Button { model.togglePlay() } label: {
                    ZStack {
                        Circle()
                            .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 68, height: 68)
                            .raised3D(Circle(), depth: 1.6)
                            .shadow(color: (colors.first ?? .pink).opacity(0.6), radius: 18, y: 8)
                        Sym(model.isPlaying ? "pause.fill" : "play.fill", size: 26, weight: .bold)
                            .foregroundColor(.white)
                            .offset(x: model.isPlaying ? 0 : 2)
                    }
                }
                .buttonStyle(PressStyle())
                .help("Phát / Tạm Dừng (⌘P)")

                IconButton(system: "forward.fill", size: 20) { model.next() }
                    .help("Bài Tiếp Theo")
                IconButton(system: model.repeatMode == .one ? "repeat.1" : "repeat",
                           active: model.repeatMode != .off,
                           tint: colors.first ?? .pink) {
                    model.cycleRepeat()
                }
                .help("Lặp Lại")
            }

            HStack(spacing: 10) {
                Button { model.toggleMute() } label: {
                    Sym(volumeIcon, size: 16, weight: .semibold)
                        .foregroundColor(.white)
                        .frame(width: 30, height: 30, alignment: .center)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .help("Tắt / Bật Tiếng")
                SlimSlider(value: Double(model.volume), total: 1, colors: colors, live: true) {
                    model.volume = Float($0)
                }
                Text(volumePercent)
                    .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundColor(.white.opacity(0.85))
                    .frame(width: 40, alignment: .trailing)
            }
            .padding(.leading, 6)
            .padding(.trailing, 14)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color.white.opacity(0.08)).raised3D(Capsule()))
        }
        .padding(.horizontal, 30)
    }

    private var volumePercent: String {
        let p: Int = Int((model.volume * 100).rounded())
        return "\(p)%"
    }

    private var remainingText: String {
        let r: Double = max(0, model.duration - model.currentTime)
        return "-" + formatTime(r)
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

struct ArtworkView: View {
    var image: NSImage?
    var colors: [Color]
    var isPlaying: Bool

    var body: some View {
        ZStack {
            if let image = image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle()
                    .fill(Color.white.opacity(0.12))
                    .frame(width: 145, height: 145)
                Sym("music.note", size: 74, weight: .bold)
                    .foregroundColor(.white.opacity(0.95))
                    .shadow(color: .black.opacity(0.2), radius: 10, y: 6)
            }
        }
        .frame(width: 220, height: 220)
        .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        .raised3D(RoundedRectangle(cornerRadius: 34, style: .continuous), depth: 2.5)
        .shadow(color: (colors.first ?? .pink).opacity(0.55), radius: 34, y: 18)
        .scaleEffect(isPlaying ? 1 : 0.9)
        .animation(.spring(response: 0.5, dampingFraction: 0.62), value: isPlaying)
    }
}

// MARK: - Danh sách phát

struct PlaylistView: View {
    @EnvironmentObject var model: PlayerModel
    /// Giao diện Mini: thêm nút âm lượng, hiện thời gian đang chạy trong dòng nhạc
    var mini = false
    /// Mini hiện vừa đúng 3 bài: 3 dòng cao 46, cách nhau 4, cộng lề trên dưới 4 (138 + 8 + 8)
    static let miniListHeight: CGFloat = 154
    @State private var showOptions = false
    @State private var optionsHover = false

    var body: some View {
        let accent = Theme.palette(model.currentTrack)

        VStack(alignment: .leading, spacing: 16) {
            header(accent)
            trackList(accent)
                .frame(height: listHeight)
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Color.black.opacity(0.28))
                .raised3D(RoundedRectangle(cornerRadius: 26, style: .continuous), depth: 2)
        )
    }

    private var listHeight: CGFloat? { mini ? Self.miniListHeight : nil }

    private func header(_ accent: [Color]) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Danh Sách Phát")
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                Text(playlistSummary)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.55))
            }
            Spacer()
            if mini { VolumeButton(colors: accent) }
            Button { model.openPanel() } label: {
                HStack(spacing: 6) {
                    Sym("plus", size: 12, weight: .bold)
                    Text("Thêm Nhạc")
                }
            }
            .buttonStyle(PillButtonStyle(colors: accent))
            .help("Thêm Bài Hát Hoặc Thư Mục (⌘O)")
            CircleIconButton(icon: "cloud.fill", colors: accent) { model.openGoogleDrive() }
                .help("Thêm Nhạc Từ Google Drive (⇧⌘O)")
                .accessibilityLabel("Google Drive")
            Button { showOptions.toggle() } label: {
                Sym("ellipsis", size: 14, weight: .bold)
                    .foregroundColor(.white)
                    .frame(width: PillButtonStyle.height, height: PillButtonStyle.height)
                    .background(
                        Circle().fill(LinearGradient(colors: accent,
                                                     startPoint: .leading,
                                                     endPoint: .trailing))
                            .raised3D(Circle())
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
            ModeSwitchButton(colors: accent)
        }
    }
}

extension PlaylistView {
    @ViewBuilder
    func trackList(_ accent: [Color]) -> some View {
        if model.tracks.isEmpty {
            EmptyStateView(colors: accent, mini: mini)
        } else {
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(Array(model.tracks.enumerated()), id: \.element.id) { item in
                        TrackRow(track: item.element, index: item.offset, mini: mini)
                    }
                }
                .padding(.vertical, 4)
                .padding(.trailing, 24)
            }
        }
    }

    var playlistSummary: String {
        let total: Double = model.tracks.reduce(0.0) { $0 + $1.duration }
        if model.scanningCloud { return "Đang Đọc Google Drive…" }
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
    var mini = false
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
                    .foregroundColor(isCurrent ? (colors.first ?? .white) : .white)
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
                .frame(minWidth: mini && isCurrent ? 96 : 44, alignment: .trailing)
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
        if model.downloadingID == track.id { return "Đang Tải…" }
        if model.failedID == track.id { return "Không Tải Được" }
        guard isCurrent, model.duration > 0 else { return track.duration > 0 ? formatTime(track.duration) : "–:–" }
        // Mini không có thanh tua nên hiện thời gian đã chạy / tổng thời gian
        return mini ? formatTime(model.currentTime) + " / " + formatTime(model.duration)
                    : formatTime(model.duration)
    }

    private func rowFill(isCurrent: Bool, colors: [Color]) -> AnyShapeStyle {
        if isCurrent {
            let faded: [Color] = colors.map { $0.opacity(0.28) }
            return AnyShapeStyle(LinearGradient(colors: faded, startPoint: .leading, endPoint: .trailing))
        }
        let a: Double = hover ? 0.07 : 0
        return AnyShapeStyle(Color.white.opacity(a))
    }
}

struct EmptyStateView: View {
    @EnvironmentObject var model: PlayerModel
    var colors: [Color]
    var mini = false

    var body: some View {
        if mini { miniBody } else { fullBody }
    }

    /// Bản gọn cho cửa sổ Mini
    private var miniBody: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 72, height: 72)
                    .shadow(color: (colors.first ?? .pink).opacity(0.5), radius: 16, y: 6)
                Sym("music.note.list", size: 30, weight: .bold)
            }
            Text("Kéo Thả File Nhạc Hoặc Cả Thư Mục Vào Cửa Sổ.")
                .lineLimit(1)
                .fixedSize()
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundColor(.white.opacity(0.55))
            chooseButton
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var chooseButton: some View {
        Button { model.openPanel() } label: {
            HStack(spacing: 6) {
                Sym("folder.badge.plus", size: 12, weight: .bold)
                Text("Chọn Nhạc…")
            }
        }
        .buttonStyle(PillButtonStyle(colors: colors))
    }

    private var fullBody: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 110, height: 110)
                    .shadow(color: (colors.first ?? .pink).opacity(0.5), radius: 24, y: 10)
                Sym("music.note.list", size: 44, weight: .bold)
            }
            Text("Chưa Có Bài Hát Nào")
                .font(.system(size: 18, weight: .bold, design: .rounded))
            Text("Kéo Thả File Nhạc Hoặc Cả Thư Mục Vào Cửa Sổ,\nHoặc Bấm Nút Bên Dưới.")
                .multilineTextAlignment(.center)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundColor(.white.opacity(0.55))
            chooseButton
            Text("Hỗ Trợ MP3 · M4A · AAC · WAV · AIFF · FLAC")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundColor(.white.opacity(0.35))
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
                Sym("trash", size: 13, weight: .semibold)
                Text("Xoá Toàn Bộ")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
            }
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .frame(height: 34)
            .background(Capsule().fill(menuFill).raised3D(Capsule()))
            .shadow(color: (colors.first ?? .pink).opacity(hover ? 0.45 : 0), radius: 8, y: 3)
            .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
        .disabled(disabled)
        .opacity(disabled ? 0.4 : 1)
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.15), value: hover)
        .padding(10)
        .preferredColorScheme(.dark)
    }

    private var menuFill: AnyShapeStyle {
        if hover && !disabled {
            return AnyShapeStyle(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
        }
        return AnyShapeStyle(Color.white.opacity(0.1))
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
                    .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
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

struct IconButton: View {
    let system: String
    var size: CGFloat = 16
    var active: Bool = false
    var tint: Color = .white
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Sym(system, size: size, weight: .semibold)
                .foregroundColor(active ? tint : .white.opacity(hover ? 1 : 0.75))
                .frame(width: size + 22, height: size + 22)
                .background(Circle().fill(Color.white.opacity(hover ? 0.14 : 0.07)).raised3D(Circle(), depth: 0.8))
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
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
            .background(Capsule().fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                .raised3D(Capsule(), pressed: configuration.isPressed))
            .shadow(color: (colors.first ?? .pink).opacity(0.4), radius: 8, y: 4)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

// MARK: - Kiểu 3D nổi
extension View {
    /// Làm một hình (nút, dòng nhạc…) trông nổi lên: ánh sáng phía trên, tối phía dưới,
    /// viền sáng/tối và bóng đổ. Gắn vào hình nền, không gắn vào chữ/icon.
    func raised3D<S: InsettableShape>(_ shape: S, depth: CGFloat = 1, pressed: Bool = false) -> some View {
        self
            .overlay(
                shape.fill(LinearGradient(colors: [.white.opacity(pressed ? 0.06 : 0.26),
                                                   .white.opacity(0.0),
                                                   .black.opacity(pressed ? 0.04 : 0.22)],
                                          startPoint: .top, endPoint: .bottom))
                    .allowsHitTesting(false)
            )
            .overlay(
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(pressed ? 0.15 : 0.45),
                                                           .white.opacity(0.05),
                                                           .black.opacity(0.35)],
                                                  startPoint: .top, endPoint: .bottom),
                                   lineWidth: 1)
                    .allowsHitTesting(false)
            )
            .shadow(color: .black.opacity(pressed ? 0.25 : 0.45),
                    radius: (pressed ? 2 : 5) * depth,
                    x: 0, y: (pressed ? 1 : 4) * depth)
    }
}
