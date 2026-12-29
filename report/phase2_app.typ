// ============================================================================
// CHƯƠNG 6: PHÁT TRIỂN ỨNG DỤNG DEMO GỌI THỦ TỤC TRÊN MỨC ỨNG DỤNG
// ============================================================================

#let ui-slot(title, hint) = block(
  width: 100%,
  stroke: (paint: luma(165), dash: "dashed", thickness: 0.7pt),
  fill: luma(248),
  radius: 3pt,
  inset: 8pt,
  below: 0.6em,
  breakable: false,
)[
  #align(center)[
    #text(size: 9pt, weight: "bold")[Khung ảnh minh họa giao diện: #title] \
    #text(size: 8.2pt, fill: luma(90))[#hint]
  ]
]

#let ui-figure(path, caption, width) = figure(
  box(stroke: 0.5pt + luma(190), radius: 3pt, clip: true, image(path, width: width)),
  caption: caption,
  supplement: [Hình],
)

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
  [Lịch hẹn PT & Nhân sự (`FL-21`)], [Thư], [`routes/pt.js` \ `PtTab.jsx`], [`usp_LichHenPT_DatLich` \ `usp_LichHenPT_ChuyenTrangThai` \ `usp_LichHenPT_ChuyenGiaoPT` \ `usp_PT_TinhHoaHongThang` \ `usp_NhanVien_DieuChuyenChiNhanh`], [Khung sẵn sàng],
  [Bán lẻ, Hóa đơn & Hạng (`FL-22`)], [Dung], [`routes/billing.js` \ `BillingTab.jsx`], [`usp_ThanhToanHoaDon` \ `usp_HuyHoaDonDaThanhToan` \ `usp_XetHangHangDem` \ `usp_DoiSoatHangTuHoaDon`], [*Hoàn thiện*],
  [Chi nhánh & Báo cáo (`FL-23`)], [Đăng], [`routes/reporting.js` \ `ReportingTab.jsx`], [`usp_BaoCao_LapDayTheoGio` \ `usp_BaoCao_DoanhThuNgay` \ `usp_DoiSoat_DoanhThuNgay` \ `usp_ChiNhanh_TaoMoi` \ `usp_ChiNhanh_CapNhatThongTinVaDichVu` \ `usp_ChiNhanh_DoiTrangThai`], [Khung sẵn sàng],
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

#ui-slot("Quầy Lễ tân Check-in / Ra vào (CheckInTab.jsx)", "Chèn ảnh chụp màn hình Quầy Check-in khi quét thẻ thành công (hiển thị trạm quét, ô quét hợp nhất, bảng đang tập và thẻ gói hội viên) vào report/figures/ui_checkin.png")

=== Danh sách chức năng Phòng Đo Hiệu Năng (`BenchmarkLabTab.jsx`)

- *So sánh `KB1` Baseline vs. Tuned (`POST /api/checkin/compare-kb1`):* chạy cùng một kịch bản quẹt thẻ trên hội viên hợp lệ (ví dụ `HV00080000`) trên cả `FitLifeHub` và `FitLifeHubPartitioned` rồi tự dọn dòng thử để đo lặp lại nhiều lần. Trên bộ 6,42 triệu dòng, `KB1` warm giảm từ *`28–30 ms`* (`2.731` reads `HOA_DON`) xuống *`3 ms`* (`3` reads `HOA_DON`).
- *Kiểm thử tranh chấp đồng thời 2 chi nhánh (`POST /api/checkin/race-test`):* dùng `Promise.all` bắn song song 2 yêu cầu `usp_CheckIn_VaoCong` cho cùng `HV99990001` tại `CN01` và `CN02` ở cùng một mốc thời gian — đúng 1 cổng thành công, cổng còn lại bị từ chối với mã lỗi `#53006` hoặc `#2601` (`UX_CHECK_IN_LuotMo`).
- *Đặt lại Fixture `FL-08` 1 chạm (`POST /api/system/reset-fl08`) & các ca biên:* reset đồng bộ 4 hội viên mẫu `HV99990001`–`HV99990004` trên cả hai CSDL để demo kích hoạt `GYM12`, đóng lượt qua đêm (`HV99990002`), từ chối vé `SPA1` sai chi nhánh (`HV99990003` tại `CN02` $arrow$ `#53010`) và chặn hội viên khóa (`HV99990004` $arrow$ `#53003`).

#ui-slot("Phòng Đo Hiệu Năng — Baseline vs. Tuned & Race Test 2 Chi nhánh (BenchmarkLabTab.jsx)", "Chèn ảnh chụp màn hình so sánh KB1 Baseline vs Tuned và kết quả kiểm thử đồng thời 2 chi nhánh vào report/figures/ui_benchmark_lab.png")

== Phân hệ 2: Lịch hẹn PT & Quản lý nhân sự (`FL-21`)

Sử dụng router `api/src/routes/pt.js` và giao diện `web/src/tabs/PtTab.jsx` (khung mô-đun đã đấu nối sẵn với `execProc` và `<ResultPanel />`), gọi trực tiếp 5 thủ tục phân hệ PT & Nhân sự:

- *Đặt lịch hẹn PT 1-1 (`KB3.1` — `usp_LichHenPT_DatLich`):* chọn hội viên, gói PT, HLV khả dụng tại chi nhánh và khung giờ đầu giờ; kèm nút bắn tranh chấp 2 hội viên cùng đặt 1 HLV ở cùng khung giờ để minh họa lỗi `#52023`/`#2601` từ `UX_LICH_HEN_PT_CaHLV`.
- *Chuyển trạng thái & hoàn buổi (`KB3.2` — `usp_LichHenPT_ChuyenTrangThai`):* xác nhận `Đã hoàn thành` sau 60 phút hoặc `Hủy` kèm tự động hoàn buổi nếu hủy trước 2 giờ (`@LyDoHuy`).
- *Chuyển giao lịch PT (`KB3.3*` — `usp_LichHenPT_ChuyenGiaoPT`):* bàn giao lịch `Đã đặt` sang HLV khác cùng chi nhánh mà không trừ thêm buổi.
- *Tính hoa hồng & thu nhập tháng (`KB4.1` — `usp_PT_TinhHoaHongThang`) và Đối soát công tác (`KB4.3*` — `usp_PT_DoiSoatLichSuCongTac`):* hiển thị bảng hoa hồng theo `(MaPT, MaCN)` và tổng thu nhập tháng (`LuongCoBan + SUM(HoaHong)`), kèm đối chiếu Baseline vs. Tuned với chỉ mục `I3`.
- *Điều chuyển nhân sự (`KB4.2` — `usp_NhanVien_DieuChuyenChiNhanh`):* điều chuyển chi nhánh nguyên tử (đóng đợt cũ, mở đợt mới, cập nhật `ChiNhanhHienTai`, chặn nếu HLV còn lịch tồn đọng).

#ui-slot("Phân hệ Lịch hẹn PT & Quản lý nhân sự (PtTab.jsx)", "Chèn ảnh chụp màn hình đặt lịch PT, kiểm thử chống đặt trùng và bảng hoa hồng tháng sau khi hoàn tất FL-21 vào report/figures/ui_pt.png")

== Phân hệ 3: Bán lẻ, Tồn kho, Hóa đơn & Điểm thưởng (`FL-22`)

Phân hệ đã hoàn thiện, gồm router `api/src/routes/billing.js` và giao diện `web/src/tabs/BillingTab.jsx`. Màn hình có 4 chế độ: *Thanh toán* (`KB7`), *Hủy hóa đơn* (`KB8`), *Xét hạng đêm* (`KB9`) và *Tra cứu* (`BL-TV1`, `BL-TV5`). Sau mỗi thao tác ghi, ứng dụng đọc lại dữ liệu và đặt giá trị *trước* và *sau* cạnh nhau, nhờ đó người xem thấy ngay thủ tục đã đổi những bảng nào.

Ứng dụng không lập hóa đơn mới. Các ca demo dùng 9 hóa đơn mẫu có mã bắt đầu bằng `HD9922`; nút *Tạo lại dữ liệu demo* (`POST /api/billing/reset-fixture`) đưa chúng về trạng thái ban đầu trên cả hai CSDL. Người dùng cũng có thể nhập mã của một hóa đơn bất kỳ.

Bốn hình trong mục này chụp ngày 29/12/2026 trên máy cá nhân với bộ dữ liệu `benchmark`. Hai CSDL trên máy này đặt tên `FitLifeDemo` (Baseline) và `FitLifeDemoTuned` (Tuned), tạo từ cùng các script với `FitLifeHub` và `FitLifeHubPartitioned`.

=== Thanh toán hóa đơn (`KB7`, `POST /api/billing/thanh-toan`)

- *Chức năng:* chọn hóa đơn, hình thức thanh toán và số điểm muốn dùng, sau đó API gọi `dbo.usp_ThanhToanHoaDon`. Trong một giao dịch, thủ tục trừ tồn kho, cấp gói, ghi bút toán điểm, cộng chi tiêu 12 tháng, nâng hạng và cộng doanh thu ngày của chi nhánh.
- *Ví dụ ở hình dưới:* hội viên Silver đã chi `18.500.000` đ trả hóa đơn `2.850.000` đ gồm một sản phẩm và một gói. Tồn kho giảm từ `5.139` xuống `5.138`, hội viên được cộng `28` điểm, chi tiêu 12 tháng đạt `21.350.000` đ nên lên hạng Gold.
- *Chống thanh toán lặp:* nút *Bấm thanh toán lần nữa* gọi lại thủ tục trên hóa đơn đã trả. Nút *Gửi 2 yêu cầu cùng lúc* dùng `Promise.all` gửi hai yêu cầu song song, giống trường hợp cổng thanh toán gọi lại hai lần. Thủ tục khóa dòng `HOA_DON` bằng `UPDLOCK, HOLDLOCK` rồi mới kiểm tra trạng thái, vì vậy yêu cầu đến sau phải chờ, thấy hóa đơn đã thanh toán và nhận lại kết quả cũ mà không ghi thêm. Ràng buộc `UNIQUE` trên `LICH_SU_DIEM.MaYeuCau` là lớp bảo vệ thứ hai cho sổ điểm.
- *Các ca bị từ chối:* không đủ tồn kho (`#51008`) và hội viên bị khóa mua gói (`#51012`). Toàn bộ giao dịch được hoàn tác, màn hình hiển thị mã lỗi và cho thấy dữ liệu giữ nguyên.
- *So sánh Baseline và Tuned (`POST /api/billing/compare-kb7`):* chạy cùng một hóa đơn 5 lần xen kẽ trên hai CSDL, mỗi lần đều `ROLLBACK`, rồi lấy trung vị. Ở lượt chụp, thời gian giảm từ `28,38 ms` xuống `4,26 ms` nhờ `I4`, tức mỗi hóa đơn nhanh hơn `24,12 ms`.

#ui-figure("figures/ui_billing_kb7.png", [Thanh toán hóa đơn `KB7`: dữ liệu trước và sau giao dịch, so sánh Baseline và Tuned], 82%)

=== Hủy hóa đơn trong 7 ngày (`KB8`, `POST /api/billing/huy-hd`)

- *Chức năng:* chọn quản lý duyệt, xác nhận trong hộp thoại rồi gọi `dbo.usp_HuyHoaDonDaThanhToan`. Thủ tục hoàn tồn kho, hủy gói chưa dùng và các lịch PT đang đặt, trả điểm đã dùng, thu hồi điểm đã tích, trừ chi tiêu ở ngày thanh toán gốc và ghi giảm doanh thu ở ngày hủy.
- *Ví dụ ở hình dưới:* hủy hóa đơn `3.630.000` đ, nhập lại `2` sản phẩm, trả `50` điểm đã dùng và thu hồi `36` điểm đã tích. Chi tiêu 12 tháng còn `18.500.000` đ, thấp hơn mức Gold, nhưng hạng chỉ được hạ khi chạy `KB9`. Hóa đơn thu từ ngày 10/12 nhưng khoản giảm được ghi vào ngày hủy, nên doanh thu ngày 12/12 của chi nhánh giảm từ `5.533.500` đ xuống `1.903.500` đ.
- *Các ca biên:* hủy đúng 7 ngày 0 giây được chấp nhận; quá 7 ngày 1 giây bị chặn (`#51024`); gói đã có lượt check-in bị chặn (`#51026`).

#ui-figure("figures/ui_billing_kb8.png", [Hủy hóa đơn `KB8`: hoàn kho, đảo bút toán điểm, trừ chi tiêu và doanh thu], 80%)

=== Xét hạng hằng đêm và đối soát (`KB9`, `POST /api/billing/xet-hang`, `POST /api/billing/doi-soat-hang`)

- *Xét hạng:* `dbo.usp_XetHangHangDem` cộng chi tiêu 12 tháng từ `TH_CHI_TIEU_NGAY`, rồi cập nhật chi tiêu và hạng theo lô `5.000` hội viên. Trong hình, hội viên vừa bị hủy hóa đơn ở `KB8` xuống từ Gold còn Silver. Cả lượt chạy xét `80.006` hội viên, chỉ hạ hạng đúng `1` người này và không ghi lại các hội viên không thay đổi.
- *Đối soát:* `dbo.usp_DoiSoatHangTuHoaDon` tính lại từ `HOA_DON` và liệt kê hội viên có số liệu lệch. Trong hình, đối soát ngay sau khi xét hạng cho kết quả khớp hoàn toàn, `0` hội viên lệch. Nếu nạp thêm dữ liệu mẫu của `FL-08`, bốn hội viên `HV9999*` sẽ bị báo lệch, vì hóa đơn của họ được chèn thẳng mà không qua `KB7`.
- *So sánh hai nguồn dữ liệu (`POST /api/billing/compare-kb9`):* chỉ so cùng một việc là cộng chi tiêu 12 tháng theo hội viên. Hai cách cho cùng kết quả; ở lượt chụp, đọc `TH_CHI_TIEU_NGAY` mất `90,87 ms`, nhanh hơn `40,14 ms` so với đọc `HOA_DON` (`131,01 ms`). Thời gian của cả hai thủ tục được ghi riêng và không đem so trực tiếp, vì `usp_XetHangHangDem` còn phải đối chiếu và cập nhật `80.000` hội viên, trong khi `usp_DoiSoatHangTuHoaDon` chỉ đọc.

#ui-figure("figures/ui_billing_kb9.png", [Xét hạng `KB9`, đối soát từ hóa đơn gốc và so sánh hai nguồn dữ liệu], 80%)

=== Tra cứu tại quầy (`BL-TV1`, `BL-TV5`)

- *Tìm hội viên theo số điện thoại (`BL-TV1`, `GET /api/billing/tra-sdt`):* trả họ tên, hạng và điểm hiện có. Tuned dùng `I6`.
- *20 giao dịch điểm gần nhất (`BL-TV5`, `GET /api/billing/lich-su-diem`):* Tuned dùng `I5`, chỉ mục đã sắp sẵn theo thời điểm giảm dần nên không cần bước sắp xếp.
- Mỗi lần tra cứu chạy trên cả hai CSDL và hiển thị trung vị. Ở lượt chụp, `BL-TV1` giảm từ `19,53 ms` xuống `2,77 ms`, `BL-TV5` giảm từ `21,6 ms` xuống `4,43 ms`.

#ui-figure("figures/ui_billing_tracuu.png", [Tra cứu hội viên theo SĐT và lịch sử điểm trên hai CSDL], 92%)

*Lưu ý khi đọc số đo:* thời gian trong ứng dụng gồm cả đường truyền từ API tới SQL Server, nên lớn hơn số đo bên trong SQL Server ở chương 5 (ví dụ `BL-TV5` trên Tuned là `0,082 ms`). Hai cách đo cho cùng kết luận.

== Phân hệ 4: Chi nhánh, Dịch vụ & Báo cáo thống kê (`FL-23`)

Sử dụng router `api/src/routes/reporting.js` và giao diện `web/src/tabs/ReportingTab.jsx`, ánh xạ 6 thủ tục quản trị chi nhánh và báo cáo thống kê:

- *Báo cáo lấp đầy theo giờ (`KB5` — `usp_BaoCao_LapDayTheoGio`):* chọn chi nhánh và ngày báo cáo (hỗ trợ ngày biên tháng `2026-12-01`), hiển thị bảng/biểu đồ tỷ lệ lấp đầy 16 khung giờ `06:00–21:00` và đối chiếu thời gian Baseline (`16.089 ms`) vs. Tuned (`200 ms`).
- *Báo cáo doanh thu ngày & Đối soát (`KB6` — `usp_BaoCao_DoanhThuNgay`, `usp_DoiSoat_DoanhThuNgay`):* xem doanh thu gói, doanh thu sản phẩm và số hóa đơn ròng theo ngày/tháng/12 tháng từ `TH_DOANH_THU_NGAY` (`0–19 ms`), đối chiếu trực tiếp với đường quét nguồn (`178–2.796 ms`) và chạy nút đối soát cuối ngày (`MismatchRowCount = 0`).
- *Quản trị chi nhánh & dịch vụ (`CN-TVP5/6` — `usp_ChiNhanh_TaoMoi`, `usp_ChiNhanh_CapNhatThongTinVaDichVu`, `usp_ChiNhanh_DoiTrangThai`):* khai trương chi nhánh mới (tự khởi tạo `TON_KHO = 0` cho mọi sản phẩm đang bán), cập nhật giờ mở cửa/sức chứa/dịch vụ và đổi trạng thái chi nhánh.

#ui-slot("Phân hệ Chi nhánh, Dịch vụ & Báo cáo thống kê (ReportingTab.jsx)", "Chèn ảnh chụp màn hình báo cáo lấp đầy KB5 và đối chiếu doanh thu KB6 sau khi hoàn tất FL-23 vào report/figures/ui_reporting.png")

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
