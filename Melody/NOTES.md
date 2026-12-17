# Ghi chú tiến độ Melody

Cập nhật: 17/12/2026

## Quyết định thiết kế
- Một app duy nhất, hai giao diện Full và Mini cùng phong cách (Full là chuẩn). View dùng chung nằm trong `ContentView.swift`.
- Mở app luôn vào Full. Chuyển qua lại (nút mũi tên, ⇧⌘M): cửa sổ mờ đi, đổi cỡ lúc đang ẩn rồi hiện ra giữa màn hình, vì đổi cỡ ngay trước mắt trông bị giật.
- Nút xanh (phóng to) bị tắt. Vẫn kéo mép để chỉnh bề ngang bản Full được.
- Mini cao vừa đúng 3 bài (`miniListHeight`).
- Google Drive: đọc qua app "Google Drive cho máy tính", không đăng nhập trong Melody. Chỉ đọc, không ghi. Bài nào phát thì mới tải bài đó.

## Còn lại
- Chưa thử phát nhạc thật trên Google Drive (mới thử bằng file giả lập).
- Chưa xem màn hình Mini lúc danh sách trống.
- Bản gộp đã đưa lên GitHub ngày 17/12/2026 (hungvnit/HVN, nhánh master).
