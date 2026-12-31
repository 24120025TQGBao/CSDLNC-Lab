// ============================================================================
// CHƯƠNG 6: PHÁT TRIỂN ỨNG DỤNG DEMO GỌI THỦ TỤC TRÊN MỨC ỨNG DỤNG
// ============================================================================

#let ui-figure(path, caption, width) = figure(
  box(stroke: 0.5pt + luma(190), radius: 3pt, clip: true, image(path, width: width)),
  caption: caption,
  supplement: [Hình],
)

= Cài đặt ứng dụng demo gọi thủ tục trên mức ứng dụng

Nhóm xây dựng ứng dụng web 3 tầng *FitLife Hub Operations & Performance Portal* gọi trực tiếp *18/21 Stored Procedures* nghiệp vụ qua giao diện tương tác (3 thủ tục còn lại chạy ở tầng SQL/nền: `usp_DongBoMaBanLe`, `usp_CapNhatGoiHetHan`, `usp_ChiNhanh_DoiTrangThai`). Ứng dụng kết nối song song hai CSDL *Baseline* (`FitLifeHub`) và *Tuned* (`FitLifeHubPartitioned`) để vừa vận hành nghiệp vụ vừa đo độ trễ SQL đến từng mili-giây.

== Kiến trúc tổng thể và cơ chế đo độ trễ SQL

- *Giao diện (`web/`):* React 18 + Vite (`localhost:5173`), gồm 4 tab vận hành (`CheckInTab`, `PtTab`, `BillingTab`, `ReportingTab`) và màn hình *Phòng Đo Hiệu Năng* (`BenchmarkLabTab`).
- *API (`api/`):* Node.js 20 + Express + `mssql` (`localhost:4000`), gọi thẳng `request.execute('dbo.usp_...')` với tham số có kiểu SQL khớp lược đồ, không qua ORM.
- *CSDL (`docker-compose.yml`, `docker/init-db.sh`):* một container SQL Server 2022 chạy đồng thời `FitLifeHub` (Baseline: `0` chỉ mục `IX_*`) và `FitLifeHubPartitioned` (Tuned: phân vùng `CHECK_IN` + `6` chỉ mục `db/04_indexes.sql`).
- *Đo độ trễ dùng chung (`api/src/db.js`):* `execProc(mode, procName, inputs, outputs)` đo thời gian SQL bằng `process.hrtime.bigint()`, chuẩn hóa mã lỗi (`#50xxx`–`#53xxx`, `#2601`) và hiển thị qua `<ResultPanel />`.
- *Giám sát (`GET /api/health`):* kiểm tra kết nối 2 CSDL, trạng thái phân vùng `ps_CheckIn_Thang` và đếm số chỉ mục `IX_*` đang hoạt động.

#set text(size: 8.4pt)
#table(
  columns: (1.1fr, 0.6fr, 1.25fr, 2.5fr, 0.85fr),
  align: (left, left, left, left, center),
  table.header([*Phân hệ (Ticket)*], [*Phụ trách*], [*Mã nguồn API & UI*], [*Stored Procedures ánh xạ*], [*Tiến độ*]),
  [Hội viên, Check-in & Performance Lab (`FL-20`)], [Bảo], [`routes/checkin.js` \ `CheckInTab.jsx` \ `BenchmarkLabTab.jsx`], [`usp_CheckIn_VaoCong` \ `usp_CheckIn_TraLuotMo` \ `usp_CheckIn_CheckOut` \ + reset fixture `FL-08`], [*Hoàn thiện*],
  [Lịch hẹn PT & Nhân sự (`FL-21`)], [Thư], [`routes/pt.js` \ `PtTab.jsx`], [`usp_LichHenPT_DatLich` \ `usp_LichHenPT_ChuyenTrangThai` \ `usp_LichHenPT_ChuyenGiaoPT` \ `usp_PT_TinhHoaHongThang` \ `usp_PT_DoiSoatLichSuCongTac` \ `usp_NhanVien_DieuChuyenChiNhanh`], [*Hoàn thiện*],
  [Bán lẻ, Hóa đơn & Hạng (`FL-22`)], [Dung], [`routes/billing.js` \ `BillingTab.jsx` \ `BillingTab.css`], [`usp_ThanhToanHoaDon` \ `usp_HuyHoaDonDaThanhToan` \ `usp_XetHangHangDem` \ `usp_DoiSoatHangTuHoaDon`], [*Hoàn thiện*],
  [Chi nhánh & Báo cáo (`FL-23`)], [Đăng], [`routes/reporting.js` \ `ReportingTab.jsx`], [`usp_BaoCao_LapDayTheoGio` \ `usp_BaoCao_DoanhThuNgay` \ `usp_DoiSoat_DoanhThuNgay` \ `usp_ChiNhanh_TaoMoi` \ `usp_ChiNhanh_CapNhatThongTinVaDichVu` \ *(SQL-only: `usp_ChiNhanh_DoiTrangThai`)*], [*Hoàn thiện*],
)
#set text(size: 10.5pt)

== Phân hệ 1: Quầy Lễ tân Check-in & Phòng Đo Hiệu Năng (`FL-20`)

Kiểm thử trực tiếp trên bộ *6,42 triệu dòng `CHECK_IN`*.

=== Quầy Lễ tân Check-in (`CheckInTab.jsx`)

- *Cấu hình trạm quét:* chọn Chi nhánh, Cổng quét (`CONG_QUET`) và chuyển nhanh giữa *Tuned* và *Baseline*.
- *Quét thẻ hợp nhất (`POST /api/checkin/scan`):* tìm theo `MaHV`, họ tên hoặc SĐT, rồi tự gọi `usp_CheckIn_TraLuotMo` (`KB2a`):
  - Chưa có lượt mở $arrow$ gọi `usp_CheckIn_VaoCong` (`KB1`) để xác thực gói, kích hoạt lần đầu hoặc trừ 1 vé Spa.
  - Đang có lượt mở $arrow$ gọi `usp_CheckIn_CheckOut` (`KB2b`) để đóng lượt (hỗ trợ qua đêm).
- *Bảng đang tập & hồ sơ hội viên:* liệt kê lượt `ThoiGianRa IS NULL` cho phép check-out 1 chạm, kèm thẻ gói tập và nhật ký quét cổng theo `ms`.

#ui-figure("figures/ui_checkin.png", [Quầy Check-in (`CheckInTab.jsx`): quét thẻ `HV99990001` trên `FitLifeHubPartitioned` (`9,62 ms < 50 ms`), cập nhật danh sách đang tập và thẻ gói], 94%)

=== Phòng Đo Hiệu Năng (`BenchmarkLabTab.jsx`)

- *So sánh `KB1` (`POST /api/checkin/compare-kb1`):* chạy `usp_CheckIn_VaoCong` trên cả 2 CSDL rồi tự dọn dòng thử. Trên `6,42M` dòng, `KB1` warm giảm từ `28–30 ms` (`2.731` reads) xuống `3 ms` (`3` reads).
- *Race Test 2 chi nhánh (`POST /api/checkin/race-test`):* dùng `Promise.all` bắn song song 2 lệnh vào cổng cho `HV99990001` tại `CN01` và `CN02` — đúng 1 cổng thành công, cổng còn lại bị chặn (`#53007`/`#2601`).
- *Reset Fixture `FL-08` (`POST /api/system/reset-fl08`) & ca biên:* đặt lại 4 hội viên mẫu `HV99990001`–`04` đồng bộ cả 2 CSDL (giữ khớp `TH_DOANH_THU_NGAY` và `TH_CHI_TIEU_NGAY`), kiểm chứng lỗi ngoài giờ `#53006`, Spa sai chi nhánh `#53008` và hội viên bị khóa `#53002`.
- *Đo tổn thất bảo trì chỉ mục CRUD (`POST /api/system/compare-crud-overhead`):* chạy cùng lô `500` dòng `INSERT`/`UPDATE`/`DELETE` trong `BEGIN TRAN ... ROLLBACK` trên cả 2 CSDL (chi tiết số liệu ở Mục 5.5.2.8) để định lượng trực tiếp *write penalty* so với lợi ích đọc của bộ 6 chỉ mục `I1`–`I6`.

#ui-figure("figures/ui_benchmark_lab.png", [Phòng Đo Hiệu Năng (`BenchmarkLabTab.jsx`): `KB1` Baseline (`22,66 ms`) vs. Tuned (`4,86 ms`, giảm `17,8 ms`), Race Test `CN01/TB0001` vs. `CN02/TB0001` (`1/2`, `#53007`) và ca biên `#53002`], 94%)

== Phân hệ 2: Lịch hẹn PT & Quản lý nhân sự (`FL-21`)

Gồm router `api/src/routes/pt.js` (*13 endpoints*) và `web/src/tabs/PtTab.jsx` (*4 sub-tab*), gọi đủ *6 Stored Procedures* lõi của phân hệ (`KB3.1–KB4.3*`) kèm tra cứu lịch sử công tác (`PT-TVP4`). Các chức năng quản trị/đánh giá phụ (`PT-TVP1–3`, `PT-TVP5`, `PT-TVP6a–6b` như đánh giá buổi tập, báo cáo hiệu suất HLV, cập nhật lương/nghỉ việc) nằm ngoài phạm vi màn hình demo. Mọi ca demo dùng bộ fixture cô lập `FL-14` (`CN91/CN92`, `NV89001..05`, `HV89000001..02`), có nút *Reset / Dọn Fixture* ở thanh đầu trang để không ảnh hưởng dữ liệu benchmark.

#let pt-fig(path, caption, width) = figure(
  box(stroke: 0.5pt + luma(190), radius: 3pt, clip: true, image(path, width: width)),
  caption: caption,
  supplement: [Hình],
)

=== Sub-tab 1: Đặt lịch, Chuyển trạng thái & Chuyển giao PT (`KB3.1`, `KB3.2`, `KB3.3*`)

- *API:* `GET /api/pt/overview`, `GET /api/pt/packages`, `POST /api/pt/dat-lich`, `POST /api/pt/chuyen-tt`, `POST /api/pt/chuyen-giao`.
- *Chức năng:* đặt lịch PT kèm kích hoạt gói lần đầu (`KB3.1`), xác nhận hoàn thành / hủy biên 2 giờ (`KB3.2`) hoặc chuyển giao cho HLV khác cùng chi nhánh (`KB3.3*`).
- *Kết quả chụp:* đặt lịch kích hoạt `GM89000002` sinh `LH90000201` (`50,57 ms`, còn `9/10` buổi); hủy `LH89000004` đúng biên `2h00m00s` hoàn đủ 1 buổi (`9` $arrow$ `10`, `67,46 ms`).

#pt-fig("figures/ui_pt_1_booking.png", [Phân hệ PT — Sub-tab 1: Đặt lịch `KB3.1` kích hoạt `GM89000002` (`LH90000201`) và hủy `KB3.2` đúng biên `2h00m00s` hoàn 1 buổi], 92%)

=== Sub-tab 2: Chống đặt trùng & Biên hủy 2 giờ (`FL-09`, `FL-14`)

- *API:* `POST /api/pt/race-overbook`, `POST /api/pt/demo-cancel-boundary`.
- *Race Test (`FL-09`):* chạy song song 2 request cho Case A (tranh HLV $arrow$ `#52023`), Case B (tranh hội viên $arrow$ `#52024`) và Case C (`INSERT` trực tiếp đụng `UX_LICH_HEN_PT_CaHLV`: Phiên 1 `13,28 ms`, Phiên 2 chặn `#2601` sau `16,37 ms`, `0` deadlock).
- *Chuỗi biên 2 giờ (`FL-14`):* tự động kiểm tra 4 bước — hủy đúng `2h00m00s` (hoàn buổi), hủy lặp (`#52037`), hủy trễ 1 giây tại `1h59m59s` (không hoàn buổi) và hủy do `PT` (vẫn hoàn buổi) — đạt `PASS 4/4`.

#pt-fig("figures/ui_pt_2_race_boundary.png", [Phân hệ PT — Sub-tab 2: Race Test Case C (`#2601`, `0` deadlock) và chuỗi biên hủy `2h00m00s` vs. `1h59m59s` (`PASS 4/4`)], 92%)

=== Sub-tab 3: Hoa hồng tháng, Đối soát công tác & So sánh `I3` (`KB4.1`, `KB4.3*`)

- *API:* `GET /api/pt/hoa-hong`, `GET /api/pt/doi-soat`, `POST /api/pt/compare-i3`.
- *Chức năng:* hiển thị bảng hoa hồng 2 tầng (không cộng lặp `LuongCoBan`, giữ đủ HLV `0` buổi `NV89004` và NV đổi chức vụ `NV89005`), chạy đối soát `KB4.3*` (`0` lệch) và so sánh Baseline vs. Tuned kèm `STATISTICS IO`.
- *Kết quả chụp:* `I3` cắt reads `LICH_HEN_PT` trên `KB4.1` từ `2.246` $arrow$ `75` (`-96,7%`), và trên `KB4.3*` từ `2.140` $arrow$ `75` (`-96,5%`, tổng reads `2.148` $arrow$ `83`, thời gian `30,78` $arrow$ `15,3 ms`). *(Lưu ý đọc số đo ở ảnh chụp Sub-tab 3 bên dưới: trên `KB4.1`, thời gian lượt chụp Tuned `121,84 ms` cao hơn Baseline `106,26 ms` do đây là phép đo đơn lẻ 1 lượt qua API gồm chi phí đường truyền và dao động runtime, trong khi phần lớn thời gian `KB4.1` nằm ở bước join `GOI_DA_MUA` và `CHI_TIET_HOA_DON`; tương tự, số reads thô `KB4.1` Baseline `2.246` so với `2.140` LR ở SSMS Mục 5.6.4 chênh nhẹ do khác môi trường SQL Server Docker/kế hoạch thực thi và có thêm dòng fixture `FL-14`. Tỷ lệ cắt reads `-96,7%` khớp sát với `-96,6%`; số đo hiệu năng chính thức lấy từ SSMS `FL-17`.)*

#pt-fig("figures/ui_pt_3_commission_i3.png", [Phân hệ PT — Sub-tab 3: So sánh Baseline vs. Tuned (`I3`), đối soát `KB4.3*` (`0` lệch) và bảng hoa hồng 2 tầng `KB4.1`], 92%)

=== Sub-tab 4: Điều chuyển nhân sự & Lịch sử công tác (`KB4.2`, `KB3.3*`)

- *API:* `GET /api/pt/staff/:maNV/history`, `POST /api/pt/dieu-chuyen`.
- *Trình diễn `FL-14`:*
  - `C1`: điều chuyển HLV `NV89001` (`CN91` $arrow$ `CN92`) khi còn lịch `LH89000003` bị chặn ngay với `#52086` (`20,41 ms`) và liệt kê lịch cần bàn giao.
  - `C2` & `C9`: chuyển giao `LH89000003` sang `NV89002` (`19,07 ms`, không trừ thêm buổi) và điều chuyển quản lý `NV89003` (`59,33 ms`, đóng `CT890003`, mở `CT900103` và tự gỡ `CN91.MaNVQuanLy = NULL`).

#pt-fig("figures/ui_pt_4_hr_transfer.png", [Phân hệ PT — Sub-tab 4 (`C1`): Chặn điều chuyển HLV `NV89001` với mã lỗi `#52086` khi còn lịch tồn đọng `LH89000003` tại `CN91`], 92%)

#pt-fig("figures/ui_pt_5_transfer_timeline.png", [Phân hệ PT — Sub-tab 4 (`C2` & `C9`): Chuyển giao `KB3.3*` (`LH89000003`), điều chuyển quản lý `NV89003` (`CN91` $arrow$ `CN92`, gỡ `MaNVQuanLy`) và timeline `LICH_SU_CONG_TAC`], 92%)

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
- *Đối soát:* `dbo.usp_DoiSoatHangTuHoaDon` tính lại từ `HOA_DON` và liệt kê hội viên lệch. Ngay sau khi xét hạng, kết quả khớp hoàn toàn (`0` hội viên lệch). *(Bản `reset-fl08` mới cũng đã đồng bộ đủ `TH_CHI_TIEU_NGAY` và `TH_DOANH_THU_NGAY` cho 4 hội viên mẫu `HV9999*`.)*
- *So sánh hai nguồn dữ liệu (`POST /api/billing/compare-kb9`):* chỉ so cùng một việc là cộng chi tiêu 12 tháng theo hội viên. Hai cách cho cùng kết quả; ở lượt chụp, đọc `TH_CHI_TIEU_NGAY` mất `90,87 ms`, nhanh hơn `40,14 ms` so với đọc `HOA_DON` (`131,01 ms`). Thời gian của cả hai thủ tục được ghi riêng và không đem so trực tiếp, vì `usp_XetHangHangDem` còn phải đối chiếu và cập nhật `80.000` hội viên, trong khi `usp_DoiSoatHangTuHoaDon` chỉ đọc.

#ui-figure("figures/ui_billing_kb9.png", [Xét hạng `KB9`, đối soát từ hóa đơn gốc và so sánh hai nguồn dữ liệu], 80%)

=== Tra cứu tại quầy (`BL-TV1`, `BL-TV5`)

- *Tìm hội viên theo số điện thoại (`BL-TV1`, `GET /api/billing/tra-sdt`):* trả họ tên, hạng và điểm hiện có. Tuned dùng `I6`.
- *20 giao dịch điểm gần nhất (`BL-TV5`, `GET /api/billing/lich-su-diem`):* Tuned dùng `I5`, chỉ mục đã sắp sẵn theo thời điểm giảm dần nên không cần bước sắp xếp.
- Mỗi lần tra cứu chạy trên cả hai CSDL và hiển thị trung vị. Ở lượt chụp, `BL-TV1` giảm từ `19,53 ms` xuống `2,77 ms`, `BL-TV5` giảm từ `21,6 ms` xuống `4,43 ms`.

#ui-figure("figures/ui_billing_tracuu.png", [Tra cứu hội viên theo SĐT và lịch sử điểm trên hai CSDL], 92%)

*Lưu ý khi đọc số đo:* thời gian trong ứng dụng gồm cả đường truyền từ API tới SQL Server, nên lớn hơn số đo bên trong SQL Server ở chương 5 (ví dụ `BL-TV5` trên Tuned là `0,082 ms`). Hai cách đo cho cùng kết luận.

== Phân hệ 4: Chi nhánh, Dịch vụ & Báo cáo thống kê (`FL-23`)

Phân hệ đã hoàn thiện 100% và hợp nhất trên `master` (`api/src/routes/reporting.js` và `web/src/tabs/ReportingTab.jsx`, bảng màu *Jade Pebble Morning*), gồm 3 sub-tab gọi trực tiếp nhóm thủ tục quản trị chi nhánh và báo cáo thống kê:

=== Sub-tab 1: Báo cáo lấp đầy theo giờ (`KB5` — `usp_BaoCao_LapDayTheoGio`)

- Chọn chi nhánh và ngày báo cáo (hỗ trợ các nút chọn nhanh ngày biên tháng `2026-12-01`), hiển thị bảng và thanh tỷ lệ lấp đầy 16 khung giờ `06:00–21:00`, đối chiếu tuần tự Baseline (`2,13 s`) vs. Tuned (`113 ms`, giảm `2,02 s`) kèm kiểm chứng khớp tuyệt đối `16/16` khung giờ.

#ui-figure("figures/ui_reporting.png", [Phân hệ Chi nhánh & Báo cáo — Sub-tab 1 (`KB5`): báo cáo lấp đầy 16 khung giờ biên tháng `2026-12-01` và đối chiếu trực tiếp Baseline (`2,13 s`) vs. Tuned (`113 ms`, khớp `16/16` khung giờ)], 92%)

=== Sub-tab 2: Báo cáo doanh thu ngày & Đối soát sửa bảo vệ (`KB6` — `usp_BaoCao_DoanhThuNgay`, `usp_DoiSoat_DoanhThuNgay`)

- Chuyển nhanh giữa `SUMMARY` (`TH_DOANH_THU_NGAY`) và `SOURCE` (hóa đơn gốc có dấu), đối chiếu trực tiếp tốc độ và độ khớp (trên 12 chi nhánh tháng `11/2026`: `SOURCE 194 ms` $arrow$ `SUMMARY 3,72 ms`, giảm `190 ms`, `Mismatch = 0`), đi kèm biểu mẫu đối soát sửa bảo vệ (`UPDLOCK, HOLDLOCK` trên `(Ngay, MaCN)`, kiểm tra phân quyền quản lý chi nhánh `#50608`).

#ui-figure("figures/ui_reporting_kb6.png", [Phân hệ Chi nhánh & Báo cáo — Sub-tab 2 (`KB6`): so sánh `SOURCE` (`194 ms`) vs. `SUMMARY` (`3,72 ms`, `Mismatch = 0`) trên toàn chuỗi tháng `11/2026` và biểu mẫu đối soát sửa bảo vệ], 92%)

=== Sub-tab 3: Quản trị chi nhánh & dịch vụ (`FL-07` — `usp_ChiNhanh_TaoMoi`, `usp_ChiNhanh_CapNhatThongTinVaDichVu`)

- Khai trương chi nhánh mới (tự khởi tạo `TON_KHO = 0` cho mọi sản phẩm đang bán theo `RB14`), sửa thông tin vận hành tại chỗ và thêm/gỡ dịch vụ kèm nhãn số cổng quét tham chiếu; khi thử gỡ `GYM` khỏi `CN01` đang có `1` cổng quét, hệ thống chặn ngay với lỗi `#50005` (`17 ms`).

#ui-figure("figures/ui_reporting_fl07.png", [Phân hệ Chi nhánh & Báo cáo — Sub-tab 3 (`FL-07`): biểu mẫu khai trương chi nhánh mới (`TON_KHO = 0`), danh sách dịch vụ kèm số cổng quét và minh họa chặn gỡ dịch vụ `#50005`], 80%)

#block(breakable: false)[
== Quy trình cài đặt và chạy tái lập toàn hệ thống

Toàn bộ hệ thống (CSDL Baseline, CSDL Tuned, dữ liệu `6,42` triệu dòng, API và giao diện React) được đóng gói tái lập qua 4 bước (chi tiết trong `README.md`):

#set text(size: 8.6pt)
```bash
# 1. Cấu hình biến môi trường & sinh dữ liệu (chọn smoke hoặc benchmark)
cp .env.example .env
python3 data-gen/generate.py --profile benchmark --output ./seed-data/benchmark

# 2. Khởi chạy SQL Server 2022 & tự động nạp schema, phân vùng, SP/UDF, dữ liệu và verify
docker compose up -d --build && docker compose logs -f db-init

# 3. Cài đặt 6 chỉ mục hiệu năng (db/04_indexes.sql) lên riêng DB Tuned
docker compose exec -T -w /workspace db sh -c \
  'SQLCMDPASSWORD="$MSSQL_SA_PASSWORD" /opt/mssql-tools18/bin/sqlcmd \
   -S tcp:127.0.0.1,1433 -U sa -C -b -I -f 65001 -d FitLifeHubPartitioned -i /workspace/db/04_indexes.sql'

# 4. Chạy API (cổng 4000) và Giao diện React (cổng 5173)
cp api/.env.example api/.env && npm --prefix api install && npm --prefix api run dev
npm --prefix web install && npm --prefix web run dev
```
#set text(size: 10.5pt)
]
