# Cài app Lịch Nhắc Việc — chỉ cần bấm Tin cậy

App này là app iPhone thật: **không đăng nhập Muse**, dữ liệu nằm trên máy,
**đóng app vẫn tự thông báo** đúng giờ. Bạn không cần mở Xcode, không cần tự build.

Nói thẳng trước: iPhone gốc **không cho cài app chưa ký**. Mọi app ngoài App Store
đều phải được ký bằng một Apple ID. Cách dưới đây là cách sạch và miễn phí:
GitHub build giúp file IPA, AltStore/SideStore ký bằng **chính Apple ID của bạn**,
xong bạn vào Cài đặt bấm **Tin cậy** là dùng. Không ai cần mật khẩu Apple ID của bạn
ngoài chính bạn — đừng đưa mật khẩu cho bất kỳ trang web/dịch vụ ký app nào.

## Bước 1 — Lấy file IPA (GitHub build giúp, khoảng 5 phút)

1. Tạo tài khoản GitHub miễn phí tại github.com (nếu chưa có).
2. Bấm **New repository**, đặt tên tuỳ ý (ví dụ `lich-nhac-viec`), chọn **Private** cũng được, bấm **Create repository**.
3. Đưa toàn bộ thư mục project này lên repo:
   - **Không biết dùng git:** trong repo bấm **uploading an existing file** → kéo thả
     tất cả file/thư mục của project vào (nhớ gồm cả thư mục ẩn `.github`) → **Commit changes**.
     Nếu kéo thả không nhận thư mục ẩn `.github`, tạo tay file
     `.github/workflows/build-ipa.yml` bằng nút **Add file → Create new file**
     và dán nội dung file đó vào.
   - **Biết dùng git:** `git init`, `git add .`, `git commit`, rồi push lên nhánh `main`.
4. Vào tab **Actions** của repo → chọn **Build IPA (chưa ký)** → bấm **Run workflow**
   (nếu vừa push lên `main` thì nó tự chạy rồi).
5. Đợi dấu tích xanh → bấm vào lần chạy đó → mục **Artifacts** → tải
   **LichNhacViec-ipa** về, giải nén được file `LichNhacViec.ipa`.

## Bước 2 — Cài IPA lên iPhone bằng AltStore hoặc SideStore

Chọn **một** trong hai:

### Cách A: AltStore (cần máy tính Mac hoặc Windows)

1. Vào altstore.io tải **AltServer** cho máy tính, cài đặt.
2. Cắm iPhone vào máy tính (hoặc cùng Wi-Fi), mở AltServer → **Install AltStore** → chọn iPhone,
   nhập Apple ID **của bạn** (AltServer gửi thẳng tới Apple để ký, không qua bên thứ ba).
3. Trên iPhone mở AltStore → tab **My Apps** → dấu **+** → chọn file `LichNhacViec.ipa`.
   AltStore sẽ ký và cài app giúp bạn.
4. Sau này cứ để iPhone và máy tính **cùng Wi-Fi**, AltServer chạy nền là app tự gia hạn,
   không phải cài lại.

### Cách B: SideStore (không cần máy tính sau lần đầu)

1. Làm theo hướng dẫn chính thức tại sidestore.io: cài SideStore, tạo **pairing file**
   (cần máy tính một lần đầu để lấy file ghép nối), bật **LocalDevVPN** khi cài/gia hạn app.
2. Mở SideStore → **+** → chọn `LichNhacViec.ipa`, đăng nhập Apple ID của bạn để ký.
3. Gia hạn sau này làm ngay trên iPhone (bật LocalDevVPN rồi bấm Refresh trong SideStore).

## Bước 3 — Tin cậy và cho phép thông báo

1. Vào **Cài đặt → Cài đặt chung → VPN & Quản lý thiết bị** → bấm vào Apple ID của bạn
   → **Tin cậy** → **Tin cậy** lần nữa. (Chỉ làm một lần cho mỗi Apple ID.)
2. Mở app **Lịch Nhắc Việc**, bấm **Cho phép** khi app xin quyền thông báo.
3. Thêm việc, đặt giờ nhắc — tới giờ máy tự kêu chuông và hiện thông báo
   kể cả khi bạn đã đóng hẳn app. Vuốt giữ thông báo có nút **Đã xong / Báo lại 5/10/30 phút**.

## Giới hạn thật, nói trước để khỏi bất ngờ

- **Apple ID miễn phí ký app được 7 ngày.** Hết hạn app không mở được cho tới khi gia hạn.
  AltStore tự gia hạn khi iPhone và máy tính cùng Wi-Fi; SideStore gia hạn ngay trên máy.
  Gia hạn không mất dữ liệu.
- Tối đa **3 app** tự ký cùng lúc trên một Apple ID miễn phí (kể cả AltStore/SideStore).
- Không có cách nào bỏ qua bước ký trên iOS gốc hiện nay. **TrollStore** cài app vĩnh viễn
  không cần ký nhưng chỉ chạy trên một số bản iOS cũ (khoảng 14.0–16.6.1 và 17.0 tuỳ máy);
  iOS mới hơn thì không dùng được.
- Tránh xa các dịch vụ "ký app hộ / chứng chỉ doanh nghiệp" rao trên mạng: app có thể bị
  thu hồi bất cứ lúc nào và bạn phải giao file/mật khẩu cho người lạ. Cách trên chỉ dùng
  Apple ID của chính bạn nên an toàn và bền nhất trong tầm miễn phí.
- Muốn hết cảnh gia hạn: tài khoản Apple Developer trả phí (99 USD/năm) ký được 1 năm,
  hoặc đưa app lên App Store.
