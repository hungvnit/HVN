import AppKit
import Darwin

/// Nhạc nằm trên Google Drive, đọc qua app "Google Drive cho máy tính".
/// Drive hiện trong máy như một thư mục; file chưa tải chỉ là "vỏ rỗng", đọc tới thì macOS mới tải về.
/// Melody chỉ ĐỌC trong thư mục này, không bao giờ sửa, xoá hay ghi gì vào đó.
enum CloudDrive {
    static let appID = "com.google.drivefs"
    static let downloadPage = URL(string: "https://www.google.com/drive/download/")!

    private static var home: URL { FileManager.default.homeDirectoryForCurrentUser }
    private static var storage: URL { home.appendingPathComponent("Library/CloudStorage", isDirectory: true) }

    static var appURL: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: appID) }

    static func isCloud(_ url: URL) -> Bool { url.path.hasPrefix(storage.path + "/") }

    /// File mới chỉ là vỏ, nội dung còn ở trên mạng. Dùng lstat nên không làm file bị tải về.
    static func needsDownload(_ url: URL) -> Bool {
        var st = stat()
        guard lstat(url.path, &st) == 0 else { return false }
        return st.st_flags & 0x4000_0000 != 0   // SF_DATALESS
    }

    /// Thư mục mở sẵn trong bảng chọn nhạc
    static var startFolder: URL? {
        let fm = FileManager.default
        let names = (try? fm.contentsOfDirectory(atPath: storage.path)) ?? []
        let accounts = names.filter { $0.hasPrefix("GoogleDrive-") }.sorted()
        if accounts.count > 1 { return storage }
        if let one = accounts.first {
            let root = storage.appendingPathComponent(one, isDirectory: true)
            // Tên thư mục gốc tuỳ ngôn ngữ của Drive: "My Drive", "Drive của tôi"…
            let visible = ((try? fm.contentsOfDirectory(atPath: root.path)) ?? []).filter { !$0.hasPrefix(".") }
            let mine = visible.first { $0 == "My Drive" } ?? visible.first { $0.hasPrefix("Drive") }
            return mine.map { root.appendingPathComponent($0, isDirectory: true) } ?? root
        }
        let mirrored = home.appendingPathComponent("My Drive", isDirectory: true)
        return fm.fileExists(atPath: mirrored.path) ? mirrored : nil
    }
}

/// Một lần tải bài từ mạng về để phát. Huỷ được khi người dùng chuyển sang bài khác.
final class CloudDownload: @unchecked Sendable {
    private let coordinator = NSFileCoordinator()

    func cancel() { coordinator.cancel() }

    func start(_ url: URL, done: @escaping @MainActor (Bool) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            var ok = false
            var error: NSError?
            coordinator.coordinate(readingItemAt: url, options: [], error: &error) { real in
                // Đọc thử 1 byte: hệ thống sẽ đợi tải xong nội dung rồi mới trả về
                guard let file = try? FileHandle(forReadingFrom: real) else { return }
                defer { try? file.close() }
                ok = ((try? file.read(upToCount: 1)) ?? nil)?.isEmpty == false
            }
            let result = ok && error == nil
            DispatchQueue.main.async { MainActor.assumeIsolated { done(result) } }
        }
    }
}
