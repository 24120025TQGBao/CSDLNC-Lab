// ============================================================================
// CHƯƠNG 6: PHÁT TRIỂN ỨNG DỤNG DEMO GỌI THỦ TỤC TRÊN MỨC ỨNG DỤNG
// ============================================================================

= Cài đặt ứng dụng demo gọi thủ tục trên mức ứng dụng

Nhằm đáp ứng yêu cầu *"Cài đặt ứng dụng gọi các thủ tục để demo trên mức ứng dụng"* của Giai đoạn 2, nhóm phát triển ứng dụng web 3 tầng *FitLife Hub Operations & Performance Portal* gọi trực tiếp toàn bộ 20 Stored Procedures trên SQL Server 2022, kết nối song song cả hai cơ sở dữ liệu *Baseline* (`FitLifeHub`) và *Tuned* (`FitLifeHubPartitioned`) để vừa vận hành nghiệp vụ phòng tập thực tế vừa đối chiếu tốc độ thực thi đến từng mili-giây (`ms`).

== Kiến trúc tổng thể và cơ chế đo độ trễ SQL

- *Tầng giao diện (`web/`):* *React 18 + Vite* (`http://localhost:5173`), bố cục thanh điều hướng trái (sidebar) tách biệt 4 phân hệ vận hành (`CheckInTab`, `PtTab`, `BillingTab`, `ReportingTab`) và màn hình *Phòng Đo Hiệu Năng* (`BenchmarkLabTab`).
- *Tầng API (`api/`):* *Node.js 20 + Express + `mssql`* (`http://localhost:4000`), gọi trực tiếp `request.execute('dbo.usp_...')` với tham số có kiểu SQL khớp lược đồ, không qua ORM.
- *Tầng CSDL (`docker-compose.yml` + `docker/init-db.sh`):* một container *SQL Server 2022 Developer* vận hành đồng thời `FitLifeHub` (*Baseline*: không phân vùng, `0` chỉ mục hiệu năng `IX_*`) và `FitLifeHubPartitioned` (*Tuned*: phân vùng tháng `CHECK_IN` + `6` chỉ mục hiệu năng `db/04_indexes.sql`).
- *Hàm thực thi và đo thời gian dùng chung (`api/src/db.js`):* `execProc(mode, procName, inputs, outputs)` định tuyến theo `mode = 'baseline' | 'tuned'`, đo chính xác thời gian thực thi SQL bằng `process.hrtime.bigint()` (`elapsedMs`), chuẩn hóa mã lỗi SQL (`#50xxx`–`#53xxx`, `#2601`) và trả về thống nhất cho thành phần giao diện dùng chung `<ResultPanel />` (`web/src/components/ResultPanel.jsx`).
- *Giám sát trạng thái CSDL (`GET /api/health`):* kiểm tra kết nối cả hai CSDL, số dòng `CHECK_IN`, trạng thái phân vùng (`ps_CheckIn_Thang`) và đếm chính xác số chỉ mục hiệu năng `IX_*` trên bảng người dùng (`OBJECTPROPERTY(i.object_id, 'IsUserTable') = 1`).

#set text(size: 8.4pt)
#table(
  columns: (1.1fr, 0.6fr, 1.25fr, 2.5fr, 0.85fr),
  align: (left, left, left, left, center),
  table.header([*Phân hệ (Ticket)*], [*Phụ trách*], [*Mã nguồn API & UI*], [*Stored Procedures ánh xạ*], [*Tiến độ*]),
  [Hội viên, Check-in & Performance Lab (`FL-20`)], [Bảo], [`routes/checkin.js` \ `CheckInTab.jsx` \ `BenchmarkLabTab.jsx`], [`usp_CheckIn_VaoCong` \ `usp_CheckIn_TraLuotMo` \ `usp_CheckIn_CheckOut` \ + reset fixture `FL-08`], [*Hoàn thiện*],
  [Lịch hẹn PT & Nhân sự (`FL-21`)], [Thư], [`routes/pt.js` \ `PtTab.jsx`], [`usp_LichHenPT_DatLich` \ `usp_LichHenPT_ChuyenTrangThai` \ `usp_LichHenPT_ChuyenGiaoPT` \ `usp_PT_TinhHoaHongThang` \ `usp_NhanVien_DieuChuyenChiNhanh` \ `usp_PT_DoiSoatLichSuCongTac`], [*Hoàn thiện*],
  [Bán lẻ, Hóa đơn & Hạng (`FL-22`)], [Dung], [`routes/billing.js` \ `BillingTab.jsx` \ `BillingTab.css`], [`usp_ThanhToanHoaDon` \ `usp_HuyHoaDonDaThanhToan` \ `usp_XetHangHangDem` \ `usp_DoiSoatHangTuHoaDon`], [*Hoàn thiện*],
  [Chi nhánh & Báo cáo (`FL-23`)], [Đăng], [`routes/reporting.js` \ `ReportingTab.jsx`], [`usp_BaoCao_LapDayTheoGio` \ `usp_BaoCao_DoanhThuNgay` \ `usp_DoiSoat_DoanhThuNgay` \ `usp_ChiNhanh_TaoMoi` \ `usp_ChiNhanh_CapNhatThongTinVaDichVu` \ `usp_ChiNhanh_DoiTrangThai`], [*Hoàn thiện*],
)
#set text(size: 10.5pt)

== Phân hệ 1: Quầy Lễ tân Check-in & Phòng Đo Hiệu Năng (`FL-20`)

Phân hệ đã hoàn thiện 100% và kiểm thử chạy thật trực tiếp trên bộ dữ liệu *6,42 triệu dòng `CHECK_IN`*.

=== Danh sách chức năng Quầy Lễ tân Check-in (`CheckInTab.jsx`)

- *Thanh cấu hình trạm quét cố định:* chọn *Chi nhánh* (kèm sức chứa và số hội viên hiện diện thực tế từ `GET /api/checkin/overview`) và *Cổng quét* (`CONG_QUET` theo dịch vụ `GYM`, `YOGA`, `GROUPX`, `SPA`), đồng thời chuyển đổi tức thời giữa chế độ *Tuned* và *Baseline*.
- *Quét thẻ hợp nhất (`POST /api/checkin/scan`):* nhập hoặc tìm nhanh hội viên theo `MaHV`, họ tên hoặc SĐT (`GET /api/checkin/members`). Khi nhấn *Quẹt thẻ*, API tự động gọi `dbo.usp_CheckIn_TraLuotMo` (`KB2a`):
  - Nếu chưa có lượt mở $arrow$ gọi `dbo.usp_CheckIn_VaoCong` (`KB1`) để xác thực quyền gói, kích hoạt gói lần đầu hoặc trừ `1` lượt vé Spa và mở cổng.
  - Nếu đang có lượt mở $arrow$ gọi `dbo.usp_CheckIn_CheckOut` (`KB2b`) để đóng lượt (hỗ trợ cả lượt qua đêm).
- *Bảng Hội viên đang tập & Check-out 1 chạm:* hiển thị danh sách lượt `ThoiGianRa IS NULL` tại chi nhánh hiện tại, cho phép lễ tân đóng lượt trực tiếp chỉ bằng 1 lần nhấn.
- *Hồ sơ, gói tập & nhật ký cổng trực tiếp:* khi chọn một hội viên (`GET /api/checkin/members/:maHV`), hiển thị trạng thái tài khoản, hạng thành viên, toàn bộ gói đang sở hữu (ngày kích hoạt, ngày hết hạn, số buổi còn lại, phạm vi chi nhánh) và nhật ký từng lượt quét kèm độ trễ SQL (`ms`).

#figure(
  image("figures/ui_checkin.png", width: 98%),
  caption: [Giao diện Quầy Lễ tân Check-in / Check-out (`CheckInTab.jsx`, bảng màu *Jade Pebble Morning*): quét thẻ `HV99990001` thành công trên `FitLifeHubPartitioned` (`9,62 ms < 50 ms`), cập nhật bảng đang tập và thẻ gói hội viên.],
)

=== Danh sách chức năng Phòng Đo Hiệu Năng (`BenchmarkLabTab.jsx`)

- *So sánh `KB1` Baseline vs. Tuned (`POST /api/checkin/compare-kb1`):* chạy cùng một kịch bản quẹt thẻ trên hội viên hợp lệ (ví dụ `HV00080000`) trên cả `FitLifeHub` và `FitLifeHubPartitioned` rồi tự dọn dòng thử để đo lặp lại nhiều lần. Trên bộ 6,42 triệu dòng, `KB1` warm giảm từ *`28–30 ms`* (`2.731` reads `HOA_DON`) xuống *`3 ms`* (`3` reads `HOA_DON`).
- *Kiểm thử tranh chấp đồng thời 2 chi nhánh (`POST /api/checkin/race-test`):* dùng `Promise.all` bắn song song 2 yêu cầu `usp_CheckIn_VaoCong` cho cùng `HV99990001` tại `CN01` và `CN02` ở cùng một mốc thời gian — đúng 1 cổng thành công, cổng còn lại bị từ chối với mã lỗi `#53007` hoặc `#2601` (`UX_CHECK_IN_LuotMo`).
- *Đặt lại Fixture `FL-08` 1 chạm (`POST /api/system/reset-fl08`) & các ca biên:* reset đồng bộ 4 hội viên mẫu `HV99990001`–`HV99990004` trên cả hai CSDL để demo kích hoạt `GYM12`, đóng lượt qua đêm (`HV99990002`), chặn ngoài giờ mở cửa (`03:00` $arrow$ `#53006`), từ chối vé `SPA1` sai chi nhánh (`HV99990003` tại `CN02` $arrow$ `#53008`) và chặn hội viên khóa (`HV99990004` $arrow$ `#53002`).

#figure(
  image("figures/ui_benchmark_lab.png", width: 98%),
  caption: [Giao diện Phòng Đo Hiệu Năng (`BenchmarkLabTab.jsx`): đối chiếu `KB1` Baseline (`32,42 ms`) vs. Tuned (`3,63 ms`, giảm `28,79 ms`), Race Test đồng thời 2 chi nhánh (`1/2` thành công) và kiểm thử ca biên `#53002`.],
)

== Phân hệ 2: Lịch hẹn PT & Quản lý nhân sự (`FL-21`)

Phân hệ đã hoàn thiện 100% và hợp nhất trên `master` (`api/src/routes/pt.js` và `web/src/tabs/PtTab.jsx`, bảng màu *Jade Pebble Morning*), gọi trực tiếp toàn bộ *6 thủ tục* phân hệ PT & Nhân sự kèm bộ fixture tái lập `FL-09`/`FL-14` (`HV89*`, `NV89*`, `CN91`/`CN92`):

- *Đặt lịch hẹn PT 1-1 (`KB3.1` — `usp_LichHenPT_DatLich`):* chọn hội viên, gói PT (tự điền chi nhánh/HLV khớp gói), 5 nút ca biên `FL-14` (`#52002`, `#52003`, `#52012`, `#52018`, `#52022`) và bộ bắn tranh chấp đồng thời 3 kịch bản (`Case A` tranh HLV `#52023`, `Case B` trùng lịch hội viên `#52024`, `Case C` `INSERT` trực tiếp đụng Filtered Unique Index `#2601`).
- *Chuyển trạng thái & hoàn buổi (`KB3.2` — `usp_LichHenPT_ChuyenTrangThai`):* xác nhận `Đã hoàn thành` sau 60 phút hoặc `Hủy` kèm tự động hoàn buổi nếu hủy trước 2 giờ (`@LyDoHuy`), cùng kịch bản tự động 4 bước kiểm chứng biên `2h00m00s` vs `1h59m59s`.
- *Chuyển giao lịch PT (`KB3.3*` — `usp_LichHenPT_ChuyenGiaoPT`):* bàn giao lịch `Đã đặt` sang HLV khác cùng chi nhánh trực tiếp từ bảng lịch hẹn hoặc bảng lịch tồn đọng của nhân sự trước khi điều chuyển.
- *Tính hoa hồng & thu nhập tháng (`KB4.1` — `usp_PT_TinhHoaHongThang`) và Đối soát công tác (`KB4.3*` — `usp_PT_DoiSoatLichSuCongTac`):* hiển thị đầy đủ 2 tập kết quả (chi tiết theo chi nhánh và tổng thu nhập tháng `LuongCoBan + SUM(HoaHong)`), đối chiếu trực tiếp Baseline vs. Tuned (`I3`, đo cả `elapsedMs` và `logical reads`).
- *Điều chuyển nhân sự (`KB4.2` — `usp_NhanVien_DieuChuyenChiNhanh`):* điều chuyển chi nhánh nguyên tử (đóng đợt cũ, mở đợt mới, cập nhật `ChiNhanhHienTai`, chặn `#52086` nếu HLV còn lịch tồn đọng và `#52087` nếu lùi ngày).

#figure(
  image("figures/ui_pt.png", width: 98%),
  caption: [Giao diện Phân hệ Lịch hẹn PT & Quản lý nhân sự (`PtTab.jsx` — `FL-21`): đối chiếu trực tiếp Baseline vs. Tuned cho Filtered Covering Index `I3` (giảm `96,7%` logical reads `LICH_HEN_PT`) và bảng hoa hồng tháng `KB4.1`.],
)

== Phân hệ 3: Bán lẻ, Tồn kho, Hóa đơn & Điểm thưởng (`FL-22`)

Phân hệ đã hoàn thiện 100% và hợp nhất trên `master` (`api/src/routes/billing.js`, `web/src/tabs/BillingTab.jsx`, `web/src/tabs/BillingTab.css`), ánh xạ 4 thủ tục nghiệp vụ bán lẻ và chương trình thân thiết kèm bộ fixture 1 chạm (`HD9922*`, `HV9922*`):

- *Lập/thanh toán hóa đơn (`KB7` — `usp_ThanhToanHoaDon`):* giao diện phiếu thu POS kèm thẻ hội viên *Silver / Gold / Platinum* cập nhật tức thời, 5 kịch bản mẫu (SP + gói lên hạng Gold, giảm 5% + dùng điểm, khách vãng lai, thiếu tồn kho `#51008`, hội viên khóa `#51012`), nút *Gửi 2 yêu cầu cùng lúc* chứng minh chống xử lý lặp (*idempotent*) và đối chiếu trung vị 5 lượt Baseline vs. Tuned (`I4`).
- *Hủy hóa đơn đã thanh toán trong 7 ngày (`KB8` — `usp_HuyHoaDonDaThanhToan`):* 4 kịch bản mẫu (gói chưa dùng, gói đã check-in `#51026`, đúng biên 7 ngày 0 giây, quá 7 ngày 1 giây `#51024`), chọn quản lý chi nhánh (`#51023`), hộp thoại xác nhận và bảng đối chiếu trước/sau tồn kho, gói, điểm, doanh thu.
- *Xét lại hạng hội viên hằng đêm (`KB9` — `usp_XetHangHangDem`) và Đối soát từ hóa đơn (`usp_DoiSoatHangTuHoaDon`):* chạy cập nhật 80.000 hội viên theo từng lô `5.000` người, đối soát chỉ đọc không sai lệch và đối chiếu tốc độ đọc `TH_CHI_TIEU_NGAY` so với quét hóa đơn gốc.
- *Tra cứu tốc độ cao (`BL-TV1` & `BL-TV5`):* đối chiếu trực tiếp Baseline vs. Tuned trên giao diện cho chỉ mục `I6` (`IX_HOI_VIEN_SDT`) và `I5` (`IX_LICH_SU_DIEM_MaHV_ThoiDiem`).

#figure(
  image("figures/ui_billing.png", width: 98%),
  caption: [Giao diện Phân hệ Bán lẻ, Hóa đơn & Hạng hội viên (`BillingTab.jsx` — `FL-22`): thanh toán hóa đơn nguyên tử `KB7` (`10,26 ms`), thăng hạng *Silver* $arrow$ *Gold*, đối chiếu trạng thái trước/sau và so sánh tốc độ Baseline (`20,47 ms`) vs. Tuned (`1,58 ms`).],
)

== Phân hệ 4: Chi nhánh, Dịch vụ & Báo cáo thống kê (`FL-23`)

Phân hệ đã hoàn thiện 100% và hợp nhất trên `master` (`api/src/routes/reporting.js` và `web/src/tabs/ReportingTab.jsx`), ánh xạ nhóm thủ tục quản trị chi nhánh và báo cáo thống kê:

- *Báo cáo lấp đầy theo giờ (`KB5` — `usp_BaoCao_LapDayTheoGio`):* chọn chi nhánh và ngày báo cáo (hỗ trợ các nút chọn nhanh ngày biên tháng `2026-12-01`), hiển thị bảng và thanh tỷ lệ lấp đầy 16 khung giờ `06:00–21:00`, đối chiếu tuần tự Baseline vs. Tuned kèm kiểm chứng khớp tuyệt đối 16/16 khung giờ.
- *Báo cáo doanh thu ngày & Đối soát (`KB6` — `usp_BaoCao_DoanhThuNgay`, `usp_DoiSoat_DoanhThuNgay`):* chuyển nhanh giữa `SUMMARY` (`TH_DOANH_THU_NGAY`) và `SOURCE` (hóa đơn gốc có dấu), đối chiếu tốc độ và độ khớp (`MismatchRowCount = 0`), kèm nút đối soát có bảo vệ phân quyền quản lý chi nhánh (`#50608`).
- *Quản trị chi nhánh & dịch vụ (`CN-TVP5/6` — `usp_ChiNhanh_TaoMoi`, `usp_ChiNhanh_CapNhatThongTinVaDichVu`):* khai trương chi nhánh mới (tự khởi tạo `TON_KHO = 0` cho mọi sản phẩm đang bán theo BR 7), sửa thông tin vận hành tại chỗ và bật/tắt dịch vụ kèm nhãn số cổng quét tham chiếu (minh họa chặn lỗi `#50005`).

#figure(
  image("figures/ui_reporting.png", width: 98%),
  caption: [Giao diện Phân hệ Chi nhánh, Dịch vụ & Báo cáo thống kê (`ReportingTab.jsx` — `FL-23`): báo cáo lấp đầy 16 khung giờ `KB5` biên tháng `2026-12-01` và đối chiếu trực tiếp Baseline (`2,13 s`) vs. Tuned (`113 ms`, khớp 16/16 khung giờ).],
)

== Quy trình cài đặt và chạy tái lập toàn hệ thống

Toàn bộ hệ thống (CSDL Baseline, CSDL Tuned, dữ liệu `6,42` triệu dòng, API và giao diện React) được đóng gói tái lập hoàn toàn qua 4 bước (chi tiết trong `README.md`):

```bash
# 1. Cấu hình biến môi trường & sinh dữ liệu (chọn smoke hoặc benchmark)
cp .env.example .env
python3 data-gen/generate.py --profile benchmark --output ./seed-data/benchmark

# 2. Khởi chạy SQL Server 2022 & tự động nạp schema, phân vùng, 20 SP, dữ liệu và verify
docker compose up -d --build
docker compose logs -f db-init

# 3. Cài đặt 6 chỉ mục hiệu năng (db/04_indexes.sql) lên riêng DB Tuned
docker compose exec -T -w /workspace db sh -c \
  'SQLCMDPASSWORD="$MSSQL_SA_PASSWORD" /opt/mssql-tools18/bin/sqlcmd \
   -S tcp:127.0.0.1,1433 -U sa -C -b -I -f 65001 \
   -d FitLifeHubPartitioned -i /workspace/db/04_indexes.sql'

# 4. Chạy API (cổng 4000) và Giao diện React (cổng 5173)
cp api/.env.example api/.env
npm --prefix api install && npm --prefix api run dev
npm --prefix web install && npm --prefix web run dev
```
