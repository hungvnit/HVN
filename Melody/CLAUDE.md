# Quy tắc cho project Melody

## Chữ hiển thị trên giao diện
- Mọi chữ người dùng nhìn thấy trong app (tiêu đề, nút, menu, tooltip, thông báo, nhãn, đơn vị thời gian…) phải **viết hoa chữ cái đầu của mỗi từ**.
  - Ví dụ: "Danh Sách Phát", "Thêm Nhạc…", "Chưa Có Bài Hát Nào", "42 Bài Hát · 2 Giờ 15 Phút".
- Tên riêng / viết tắt giữ nguyên: Finder, MP3, FLAC, ⌘P…
- Áp dụng cho mọi chữ mới thêm vào sau này.

## Icon
- KHÔNG dùng `Image(systemName:)` / `Label(..., systemImage:)` — trên máy này chúng không hiển thị.
- Luôn dùng `Sym("tên.icon", size: ..., weight: ...)` (vẽ SF Symbols qua AppKit, định nghĩa trong ContentView.swift).

## Build
- Build bằng `./build-app.sh` (dùng `swiftc` trực tiếp, không dùng SwiftPM).
- Máy là Intel (x86_64), macOS 14, Command Line Tools Swift 6.0.3.
- Nếu lỗi `redefinition of module 'SwiftBridging'`: đổi tên
  `/Library/Developer/CommandLineTools/usr/include/swift/module.modulemap` thành `.bak`.
