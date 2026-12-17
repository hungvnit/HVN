# 🎵 Melody — App nghe nhạc cho macOS

App nghe nhạc gọn nhẹ viết bằng SwiftUI, giao diện tối với dải màu gradient rực rỡ, đổi màu theo từng bài.

## Build & chạy

Yêu cầu: macOS 13 (Ventura) trở lên + Xcode Command Line Tools (`xcode-select --install`).

```bash
cd /Volumes/DATA/PRJCLAUDE/Melody
chmod +x build-app.sh
./build-app.sh
open Melody.app
```

Muốn cài hẳn thì kéo `Melody.app` vào thư mục **Applications**.

## Tính năng

- Hai giao diện trong một app: **Full** và **Mini** (cửa sổ nhỏ, hiện vừa 3 bài), cùng phong cách. Bấm nút mũi tên ở góc phải đầu danh sách để chuyển qua lại, nhạc vẫn phát liên tục, cửa sổ luôn nằm giữa màn hình. Mở app luôn vào bản Full
- Thêm nhạc bằng nút **Thêm nhạc** (⌘O) hoặc **kéo thả** file / cả thư mục vào cửa sổ
- Phát nhạc trong **Google Drive** bằng nút đám mây (⇧⌘O). Cần cài app Google Drive cho máy tính và đăng nhập; bài nào phát thì mới tải bài đó, Melody chỉ đọc chứ không sửa file trên Drive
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
| ⇧⌘O | Thêm nhạc từ Google Drive |
| ⇧⌘S | Bật/tắt trộn bài |
| ⇧⌘R | Đổi chế độ lặp |
| ⇧⌘M | Đổi giao diện Full / Mini |

## Cấu trúc

```
Melody/
├── build-app.sh
├── Resources/AppIcon.png
└── Sources/Melody/
    ├── MelodyApp.swift     # Khởi tạo app, menu, phím tắt
    ├── PlayerModel.swift   # Logic phát nhạc, playlist, metadata
    ├── CloudDrive.swift    # Đọc và tải nhạc từ Google Drive
    ├── WindowMode.swift    # Chuyển đổi Full / Mini
    ├── ContentView.swift   # Giao diện Full
    └── MiniView.swift      # Giao diện Mini
```
