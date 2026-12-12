# 🎵 Melody — App nghe nhạc cho macOS

App nghe nhạc gọn nhẹ viết bằng SwiftUI, giao diện tối với dải màu gradient rực rỡ, đổi màu theo từng bài.

## Build & chạy

Yêu cầu: macOS 13 (Ventura) trở lên + Xcode Command Line Tools (`xcode-select --install`).

```bash
cd /Volumes/DATA/PRJCLAUDE/Melody
chmod +x build_app.sh
./build_app.sh
open Melody.app
```

Muốn cài hẳn thì kéo `Melody.app` vào thư mục **Applications**.
(Chạy thử nhanh không cần đóng gói: `swift run`)

## Tính năng

- Thêm nhạc bằng nút **Thêm nhạc** (⌘O) hoặc **kéo thả** file / cả thư mục vào cửa sổ
- Hỗ trợ MP3, M4A, AAC, WAV, AIFF, FLAC, ALAC
- Tự đọc tên bài, nghệ sĩ, ảnh bìa và thời lượng từ file
- Phát / tạm dừng, bài trước / sau, tua, âm lượng, tắt tiếng
- Trộn bài, lặp tất cả / lặp 1 bài
- Tìm kiếm không phân biệt dấu (gõ "nguoi" vẫn ra "Người")
- Danh sách phát được nhớ lại sau khi tắt app
- Điều khiển bằng phím media F7 / F8 / F9 và Trung tâm điều khiển của macOS
- Chuột phải vào bài: Phát, Hiện trong Finder, Xoá

## Phím tắt

| Phím | Chức năng |
|---|---|
| ⌘P | Phát / Tạm dừng |
| ⌘→ / ⌘← | Bài tiếp / Bài trước |
| ⌘↑ / ⌘↓ | Tăng / Giảm âm lượng |
| ⌘O | Thêm nhạc |
| ⇧⌘S | Bật/tắt trộn bài |
| ⇧⌘R | Đổi chế độ lặp |

## Cấu trúc

```
Melody/
├── Package.swift
├── build_app.sh
├── Resources/AppIcon.png
└── Sources/Melody/
    ├── MelodyApp.swift     # Khởi tạo app, menu, phím tắt
    ├── PlayerModel.swift   # Logic phát nhạc, playlist, metadata
    └── ContentView.swift   # Giao diện
```
