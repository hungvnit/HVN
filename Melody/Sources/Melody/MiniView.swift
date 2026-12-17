import SwiftUI
import AppKit

/// Giao diện Mini (ngang 600, cao vừa 3 bài): cùng phong cách với bản Full, chỉ giữ danh sách phát
struct MiniContentView: View {
    var body: some View {
        PlaylistView(mini: true)
            .padding(.horizontal, 16)
            .padding(.bottom, 16)   // phía trên đã có thanh tiêu đề ẩn
            .frame(width: WindowMode.miniWidth)
            .fixedSize(horizontal: false, vertical: true)   // chiều cao theo nội dung
            .modifier(MelodyWindowStyle())
    }
}

// MARK: - Âm lượng

/// Icon loa tròn trên đầu danh sách.
/// Bấm: hiện bảng trượt nhỏ. Lăn chuột trên icon: tăng / giảm âm lượng.
struct VolumeButton: View {
    @EnvironmentObject var model: PlayerModel
    var colors: [Color]
    @State private var showSlider = false
    @State private var hover = false
    @State private var scrollMonitor: Any?

    var body: some View {
        Button { showSlider.toggle() } label: {
            Sym(volumeIcon, size: 14, weight: .bold)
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
                           colors: colors, live: true) {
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
