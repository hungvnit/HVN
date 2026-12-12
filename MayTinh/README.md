# Máy Tính – app macOS (SwiftUI)

Máy tính tông đen cam với các phép **+ − × ÷**, có thêm AC, +/−, %, dấu thập phân và nút xoá lùi.
Số hiển thị kiểu Việt Nam (1.234.567,5). Chia cho 0 sẽ hiện "Không Thể Chia Cho 0"; bấm số bất kỳ hoặc AC để tiếp tục.

**Yêu cầu:** macOS 13 trở lên, đã cài Command Line Tools (`xcode-select --install`).

## Build và mở app
```bash
./build-app.sh
```
Script biên dịch thẳng bằng `swiftc` (không qua SwiftPM), đóng gói thành `MayTinh.app` rồi tự mở app.
Nếu có lỗi, chi tiết nằm trong `build.log`.

## Đổi icon
Sửa `Tools/make-icon.swift`, rồi chạy:
```bash
swift Tools/make-icon.swift
./build-app.sh
```

## Thư mục
- `Sources/MayTinh/` – mã nguồn app
- `Resources/AppIcon.png` – icon app (tạo bởi `Tools/make-icon.swift`)
- `build-app.sh` – build và đóng gói app
- `Package.swift` – để mở dự án bằng Xcode nếu cần

## Phím tắt
- Số `0–9`, `,` hoặc `.`; phép tính `+ - * /`; `%`
- `Enter` hoặc `=`: ra kết quả
- `Esc`: xoá hết (AC); `Delete`: xoá 1 chữ số
- `⌘C`: sao chép kết quả
