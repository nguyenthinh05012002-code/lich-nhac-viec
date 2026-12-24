# Lịch & Nhắc Việc — app iOS native

App iPhone thật (SwiftUI, iOS 17+): lịch dương + lịch âm Việt Nam, báo thức
**tự động thông báo kể cả khi đóng app** (thông báo cục bộ của iOS), ghi chú
việc quan trọng chưa xử lý. Không cần đăng nhập, không cần mạng, dữ liệu lưu
ngay trên điện thoại.

## Tính năng

- **Hôm nay**: ngày dương lớn, ngày âm + năm can chi, nhãn Mùng 1 / Ngày rằm,
  đếm ngược tới Tết (khi còn dưới 60 ngày), số việc chưa xử lý, việc quá hạn
  hiện đỏ, thẻ báo thức sắp tới.
- **Lịch tháng**: ngày âm nhỏ dưới mỗi ngày dương, mùng 1 và rằm màu đỏ, bấm
  vào ngày để xem / thêm việc.
- **Chưa xử lý**: lọc Quan trọng / Có báo thức / Đã xong, tìm kiếm, vuốt để
  xoá hoặc đánh dấu xong.
- **Thêm việc**: tên, chi tiết, ngày giờ, nhắc trước (đúng giờ / 10 phút /
  30 phút / 1 giờ / 1 ngày), đánh dấu quan trọng, lặp ngày / tuần / tháng,
  chọn âm thanh báo thức.
- **Âm thanh báo thức** (kêu cả khi đóng app): chuông hệ thống, chuông ngân
  dịu, bíp cổ điển, marimba — chọn riêng cho từng việc, bấm chọn là nghe thử.
- **Thông báo sinh động**: vuốt giữ thông báo để chọn **Đã xong** hoặc
  **Báo lại 5 / 10 / 30 phút**. Bấm vào thông báo (hoặc báo thức kêu lúc app
  đang mở) sẽ hiện màn hình báo thức: chuông rung với vòng sóng lan toả,
  âm thanh lặp, rung máy theo nhịp, nút Đã xong / Báo lại.
- **Giao diện + chuyển động** (bản build lại theo taste): iPhone gốc, không
  tím hồng/gradient AI, lịch âm một dòng gọn, thẻ hiện dần từng lớp khi đổi
  tab, ô lịch tháng nảy nhẹ theo thứ tự, nút bấm đàn hồi, màn hình báo thức
  nảy vào với chuông rung và vòng sóng. Máy bật Giảm chuyển động thì app
  hiện thẳng, không animation.
- Nếu bạn lỡ tắt quyền thông báo, màn hình Hôm nay sẽ hiện cảnh báo đỏ kèm
  nút mở Cài đặt. Giờ nhắc đã qua cũng được cảnh báo ngay khi thêm việc.
- Số badge trên icon = việc quá hạn + việc hôm nay chưa xử lý.

## Cài lên iPhone (cần máy Mac)

1. Giải nén file ZIP, mở **LichNhacViec.xcodeproj** bằng Xcode (15 trở lên).
2. Bấm vào tên project **LichNhacViec** ở cột trái → tab
   **Signing & Capabilities** → mục **Team** chọn Apple ID của bạn
   (nếu chưa có: Xcode → Settings → Accounts → thêm Apple ID).
   Nếu Xcode báo trùng Bundle Identifier, sửa `com.lichnhacviec.app`
   thành tên khác, ví dụ `com.tenban.lichnhacviec`.
3. Cắm iPhone vào Mac bằng cáp, mở khoá iPhone, bấm **Trust / Tin cậy** nếu
   được hỏi. Trên iPhone bật **Cài đặt → Quyền riêng tư & Bảo mật →
   Chế độ nhà phát triển** (Developer Mode) rồi khởi động lại nếu máy yêu cầu.
4. Trên Xcode, chọn iPhone của bạn ở thanh trên cùng rồi bấm nút **Run**
   (hình tam giác) hoặc phím `Cmd + R`.
5. Lần đầu mở app trên iPhone, nếu báo "Untrusted Developer": vào
   **Cài đặt → Cài đặt chung → VPN & Quản lý thiết bị** → chọn Apple ID của
   bạn → **Tin cậy**.
6. Mở app, bấm **Cho phép** khi app xin quyền thông báo. Xong — từ giờ báo
   thức tự kêu đúng giờ kể cả khi đóng app, khoá màn hình.

## Lưu ý quan trọng (nói thẳng)

- **Apple ID miễn phí**: app cài kiểu này hết hạn sau **7 ngày**. Hết hạn thì
  cắm iPhone vào Mac, mở Xcode bấm Run lại là dùng tiếp (dữ liệu vẫn còn).
  Muốn 1 năm không phải cài lại thì cần tài khoản Apple Developer trả phí
  (99 USD/năm). Đây là quy định của Apple với mọi app tự cài, không tránh được.
- Âm thanh thông báo tuỳ chỉnh của iOS tối đa **30 giây**; các chuông trong
  app dài 7–8 giây nên hợp lệ. Trong app, chuông lặp lại tới khi bạn bấm
  Đã xong / Báo lại.
- Báo thức "critical" (kêu xuyên chế độ im lặng / Không làm phiền) cần quyền
  đặc biệt Apple cấp riêng nên không có trong bản này. App dùng mức
  **timeSensitive**: vẫn hiện nổi bật và xuyên được một số chế độ Tập trung
  nếu bạn cho phép trong Cài đặt → Thông báo → Lịch & Nhắc Việc.
- Nếu điện thoại để chế độ im lặng, thông báo vẫn hiện nhưng có thể không
  phát tiếng tuỳ cài đặt của bạn.
- iOS giữ tối đa 64 thông báo chờ cho mỗi app; app tự xếp 60 thông báo gần
  nhất (kể cả nhiều lần lặp sắp tới) và làm mới mỗi lần mở app.

## Cấu trúc project

- `LichNhacViec/LichNhacViecApp.swift` — điểm khởi động app
- `TodayView / CalendarView / UnresolvedView` — 3 màn hình chính
- `ItemEditorView` — thêm/sửa việc, chọn âm thanh
- `AlarmView` — màn hình báo thức sinh động (chuông rung, sóng lan, rung máy)
- `NotificationManager` — lịch thông báo cục bộ, nút Đã xong / Báo lại, badge
- `LunarCalendar` — thuật toán lịch âm Hồ Ngọc Đức (UTC+7), đã kiểm chứng:
  17/2/2026 = 1/1 Bính Ngọ, 23/12/2026 = 15/11, 25/9/2026 = 15/8
- `Store` — lưu dữ liệu JSON trên máy
- `chime.wav / beeps.wav / marimba.wav` — âm thanh báo thức

Build IPA: GitHub Actions (macos-15), Release `ipa-latest`.

<!-- build trigger 2026-12-24 intel retry -->
