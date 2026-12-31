// ============================================================================
// CHƯƠNG 5: THIẾT KẾ MỨC VẬT LÝ (GIAI ĐOẠN 2)
// Giữ thống nhất khổ giấy A4 dọc như Báo cáo Giai đoạn 1; đối chiếu cấu trúc
// minh họa Kế hoạch thực thi Trước/Sau tham khảo từ báo cáo mẫu CSDLNC.
// ============================================================================

#let plan-compare(title, before-plan, after-plan, before-rows, after-rows, before-lr, after-lr, before-cost, after-cost, before-time, after-time, note) = block(
  width: 100%,
  stroke: 0.5pt + luma(175),
  radius: 3pt,
  inset: 6pt,
  below: 0.7em,
  breakable: false,
)[
  #text(size: 9pt, weight: "bold")[Đối chiếu Kế hoạch thực thi (Actual Execution Plan) — #title]
  #v(0.25em)
  #set text(size: 8.3pt)
  #table(
    columns: (1.2fr, 2.35fr, 2.35fr),
    align: (left, left, left),
    inset: 3.5pt,
    table.header([*Chỉ tiêu Execution Plan*], [*Trước tối ưu (Baseline)*], [*Sau tối ưu (Tuned)*]),
    [Toán tử & chỉ mục chính], [#before-plan], [*#after-plan*],
    [Estimated Subtree Cost], [#before-cost], [*#after-cost*],
    [Number of Rows Read], [#before-rows], [*#after-rows*],
    [Logical Reads (`STATISTICS IO`)], [#before-lr], [*#after-lr*],
    [Thời gian thực thi thực tế], [#before-time], [*#after-time*],
  )
  #v(0.2em)
  #text(size: 8.5pt, style: "italic")[*Nhận xét:* #note]
]

// Ảnh Actual Execution Plan chụp từ SSMS: trước (a) ở trên, sau (b) ở dưới.
#let ssms-pair(before, after, label-before, label-after, caption, width: 100%) = figure(
  block(width: 100%, breakable: false)[
    #set text(size: 8.5pt)
    #set align(left)
    (a) #label-before
    #v(-0.5em)
    #box(stroke: 0.5pt + luma(190), image(before, width: width))
    #v(-0.2em)
    (b) #label-after
    #v(-0.5em)
    #box(stroke: 0.5pt + luma(190), image(after, width: width))
  ],
  caption: caption,
  kind: image,
  supplement: [Hình],
)

= Thiết kế mức vật lý

Chương này chuyển đổi lược đồ luận lý 18 quan hệ sang cài đặt vật lý trên *SQL Server 2022 Developer*. Trình tự thực hiện đi từ phân tích tải nền đến tối ưu: môi trường & dữ liệu chuẩn (5.1), kịch bản đọc – ghi (5.2), ma trận tham chiếu (5.3), 16 mẫu phân tích truy vấn (5.4), đề xuất giải pháp vật lý (5.5) và kết quả đo kiểm thực tế (5.6).

== Môi trường cài đặt, quy mô dữ liệu và tối ưu kiểu dữ liệu

=== Môi trường thử nghiệm và điều khiển đồng thời

Hệ thống chạy trên *SQL Server 2022 Developer* (`16.0`, Docker `fitlife-sql` và SQL Server cục bộ cho `FL-17`):

- *Cấu hình chuẩn:* Collation `Vietnamese_100_CI_AS`, mức tương thích `160`.
- *Cô lập giao dịch (`RCSI`):* bật `READ_COMMITTED_SNAPSHOT ON` trên cả hai CSDL đối chứng (`FitLifeHub` nền và `FitLifeHubPartitioned` sau tối ưu). Lượt đọc thường dùng phiên bản dòng (không chặn ghi). Các bước đọc để quyết định ghi lấy khóa tường minh (`UPDLOCK, HOLDLOCK`) và kiểm tra lại sau khi giữ khóa.
- *Thứ tự khóa chung chống deadlock (`docs/demo-contract.md`):*
  `NHAN_VIEN` $arrow$ `HOA_DON` $arrow$ `HOI_VIEN` $arrow$ `TON_KHO` $arrow$ `GOI_DA_MUA` $arrow$ `CHECK_IN` $arrow$ `LICH_HEN_PT` $arrow$ `LICH_SU_DIEM` $arrow$ `TH_CHI_TIEU_NGAY` $arrow$ `TH_DOANH_THU_NGAY`.
  + Mọi thủ tục bỏ qua bảng không dùng và khóa nhiều dòng theo khóa chính tăng dần (`TON_KHO` theo `(MaCN, MaSP)`).
  + Ngoại lệ duy nhất là `KB8`: khóa các gói của hóa đơn trước khi hoàn `TON_KHO` để chắc chắn gói chưa dùng. Cách này không gây vòng chờ với `KB7` (chỉ chèn gói mới) và tuần tự hóa hoàn toàn `KB1` vs. `KB8` trên cùng dòng `GOI_DA_MUA`.
  + Tác vụ đêm `KB9` dùng `sp_getapplock` (`FitLife_XetHangHangDem`) để tránh xung đột với quầy bán lẻ; lô mặc định `5.000` dòng có thể hạ xuống `2.000–4.000` khi cần tránh *lock escalation*.

=== Quy mô dữ liệu benchmark tất định (`seed = 262701`)

Bộ sinh Python (`data-gen/generate.py`) tạo dữ liệu tất định cho 12 tháng (`12/12/2025` – `11/12/2026`, mốc chốt `2026-12-12 00:00`, lịch PT đến `25/12/2026`). Dữ liệu nạp qua `BULK INSERT` bật đủ `FK`/`CHECK` và qua kiểm chứng `data-gen/verify.sql`. Quy mô nâng lên *`80.000` hội viên* (`+33%` so với ước tính ban đầu) để kiểm chứng hiệu năng dưới tải lớn:

#table(
  columns: (1.5fr, auto, 1.9fr, 2.2fr),
  align: (left, right, left, left),
  table.header([*Quan hệ*], [*Số dòng*], [*Khóa chính / Khóa ứng viên*], [*Vai trò & quy mô*]),
  [`CHECK_IN`], [6.423.103], [`PK (MaCheckIn)`], [Bảng lớn nhất (`470,45 MB`), ghi nóng (`20.000` lượt/ngày).],
  [`CHI_TIET_HOA_DON`], [226.690], [`PK (MaHD, MaDong)`], [Dòng chi tiết sản phẩm/gói theo hóa đơn.],
  [`LICH_SU_DIEM`], [174.086], [`PK (MaGD)` + `UQ (MaYeuCau)`], [Sổ cái biến động điểm, đọc nhiều theo `MaHD` và `MaHV`.],
  [`HOA_DON`], [163.872], [`PK (MaHD)`], [Hóa đơn chờ, đã trả và đã hủy (`1.945` hủy sau TT).],
  [`LICH_HEN_PT`], [160.061], [`PK (MaLichHen)`], [Lịch tập 1-1 trong 12 tháng lịch sử + 14 ngày tới.],
  [`TH_CHI_TIEU_NGAY`], [159.964], [`PK (MaHV, Ngay)`], [Tổng hợp chi tiêu hợp lệ theo ngày phục vụ `KB9`.],
  [`GOI_DA_MUA`], [141.369], [`PK (MaGoiDaMua)` + `UQ (MaHD, MaDong)`], [Bảng chịu nhiều kịch bản ghi nhất (5 kịch bản).],
  [`HOI_VIEN`], [80.000], [`PK (MaHV)`], [Hồ sơ dùng chung 12 chi nhánh, lưu sẵn điểm/hạng.],
  [`TH_DOANH_THU_NGAY`], [4.380], [`PK (Ngay, MaCN)`], [12 CN $times$ 365 ngày (`0,24 MB`), phục vụ `KB6`.],
  [9 bảng danh mục khác], [5 – 148], [`PK` tự nhiên / khóa ghép], [`LICH_SU_CONG_TAC` (148), `NHAN_VIEN` (135), `TON_KHO` (72), `CHI_NHANH_DICH_VU` (60), `CONG_QUET` (48), `CHI_NHANH` (12), `GOI_DICH_VU` (8), `SAN_PHAM` (6), `DICH_VU` (5).],
)

=== Tinh gọn kiểu dữ liệu vật lý (`db/01_schema.sql`)

Nhóm rút gọn kiểu dữ liệu trong `db/01_schema.sql` (`docs/db/schema-changes.md`) để thu nhỏ kích thước dòng và khóa gom cụm:

- *Mã cố định `CHAR(n)` thay cho `VARCHAR(20)`:* `CHAR(10)` cho `MaCheckIn`, `MaHD`, `MaGoiDaMua`, `MaLichHen`, `MaHV`, `MaGD`; `CHAR(8)` cho `MaDot`; `CHAR(7)` cho `MaNV`, `MaSP`; `CHAR(6)` cho `MaThietBi`; `CHAR(4)` cho `MaCN`. Nhờ đó `CHECK_IN` không có cột biến thiên: khóa gom cụm đúng *16 byte* và mỗi dòng chỉ *52 byte*.
- *Kiểu số gọn:* đơn giá, giảm giá dòng, lương cơ bản dùng `INT` (4B) thay `DECIMAL(19,2)` (9B); tổng tiền/doanh thu dùng `DECIMAL(12,2)`; `ThoiHanThang`, `DanhGia` dùng `TINYINT` (1B); `SoBuoi`, `SoBuoiConLai`, `MaDong`, `SoLuong`, `SucChua` dùng `SMALLINT` (2B).
- *Cứng hóa ràng buộc DDL:* thêm `CK_NHAN_VIEN_ChiNhanhHienTai` bảo đảm nhân viên đang làm phải có chi nhánh, còn nhân viên đã nghỉ có `ChiNhanhHienTai IS NULL`.

== Xác định kịch bản nghiệp vụ (đọc và ghi dữ liệu)

Hệ thống xác định *9 nhóm kịch bản lõi (`KB1`–`KB9`)* cùng các truy vấn phụ theo 4 phân hệ (`HV-TVP`, `PT-TVP`, `CN-TVP`, `BL-TV`), bao phủ đầy đủ thao tác *chỉ đọc (`R`)*, *ghi (`I`/`U`/`D`)* và *giao dịch đọc + ghi đa bảng (`R, I, U`)*:

#set text(size: 8.7pt)
#table(
  columns: (0.68fr, 1.65fr, 0.85fr, 1.15fr, 2.35fr),
  align: (left, left, center, left, left),
  table.header([*Mã KB*], [*Tên kịch bản / nghiệp vụ*], [*Đọc / Ghi*], [*Tần suất ước tính*], [*Thủ tục cài đặt (`dbo.*`)*]),
  [*KB1*], [Check-in tại cổng, kích hoạt gói / trừ vé Spa], [Đọc + Ghi (`R, I, U`)], [20.000/ngày; đỉnh 3.500/giờ (`< 50 ms`)], [`usp_CheckIn_VaoCong`],
  [*KB2*], [Tra lượt đang mở toàn chuỗi & Check-out], [Đọc + Ghi (`R, U`)], [20.000–40.000/ngày; đỉnh 5.250/giờ], [`usp_CheckIn_TraLuotMo` \ `usp_CheckIn_CheckOut`],
  [*KB3.1*], [Đặt lịch hẹn PT 1-1 & chống đặt trùng], [Đọc + Ghi (`R, I, U`)], [300–500/ngày; đỉnh 67/giờ], [`usp_LichHenPT_DatLich`],
  [*KB3.2*], [Hoàn thành / Hủy lịch PT & hoàn buổi], [Đọc + Ghi (`R, U`)], [300–500/ngày; đỉnh 67/giờ], [`usp_LichHenPT_ChuyenTrangThai`],
  [*KB3.3\**], [Chuyển giao lịch PT đã đặt sang HLV khác], [Đọc + Ghi (`R, U`)], [50–80/tháng], [`usp_LichHenPT_ChuyenGiaoPT`],
  [*KB4.1*], [Tính hoa hồng & tổng thu nhập tháng PT], [Chỉ đọc (`R`)], [1 lần/tháng (cuối tháng)], [`usp_PT_TinhHoaHongThang`],
  [*KB4.2*], [Điều chuyển nhân sự giữa các chi nhánh], [Đọc + Ghi (`R, I, U`)], [5–10 lần/tháng], [`usp_NhanVien_DieuChuyenChiNhanh`],
  [*KB4.3\**], [Đối soát lịch sử công tác & chi nhánh buổi tập], [Chỉ đọc (`R`)], [1 lần/tháng], [`usp_PT_DoiSoatLichSuCongTac`],
  [*KB5*], [Báo cáo lấp đầy và hội viên hiện diện theo giờ], [Chỉ đọc (`R`)], [1–2/ngày/CN (18/ngày)], [`usp_BaoCao_LapDayTheoGio`],
  [*KB6*], [Báo cáo doanh thu ngày (tổng hợp) & đối soát], [Đọc + Ghi (`R, I, U`)], [24/ngày (đọc) + 1/ngày/CN (đối soát)], [`usp_BaoCao_DoanhThuNgay` \ `usp_DoiSoat_DoanhThuNgay`],
  [*KB7*], [Thanh toán hóa đơn nguyên tử & chống lặp], [Đọc + Ghi (`R, I, U`)], [1.500/ngày; đỉnh 200/giờ], [`usp_ThanhToanHoaDon`],
  [*KB8*], [Hủy hóa đơn đã thanh toán trong 7 ngày], [Đọc + Ghi (`R, I, U`)], [15/ngày (1% hóa đơn)], [`usp_HuyHoaDonDaThanhToan`],
  [*KB9*], [Xét lại hạng hội viên hằng đêm & đối chứng], [Đọc + Ghi lô (`R, U`)], [1 lần/đêm lúc 02:00 (80.000 HV)], [`usp_XetHangHangDem` \ `usp_DoiSoatHangTuHoaDon`],
  [*CN-TVP5/6*], [Quản trị chi nhánh, dịch vụ & đóng/mở CN], [Đọc + Ghi (`R, I, U, D`)], [18/tháng; 1–2/năm], [`usp_ChiNhanh_TaoMoi` \ `usp_ChiNhanh_CapNhatThongTinVaDichVu` \ `usp_ChiNhanh_DoiTrangThai`],
  [*BL-TV1,5*], [Tra hội viên theo SĐT (lập HĐ) & 20 giao dịch điểm], [Chỉ đọc (`R`)], [1.400/ngày (TV1); 1.000/ngày (TV5)], [Truy vấn OLTP quầy bán lẻ],
)
#set text(size: 10.5pt)

Trong 15 nhóm kịch bản/truy vấn trọng điểm trên, có *4 nhóm chỉ đọc (`R`)* (`KB4.1`, `KB4.3*`, `KB5`, `BL-TV1,5`) và *11 nhóm đọc – ghi (`R, I, U, D`)*, bảo đảm bài toán tối ưu vật lý phải cân bằng chặt chẽ giữa tốc độ truy vấn đọc và chi phí bảo trì chỉ mục khi ghi (*write penalty*).

== Ma trận tham chiếu truy vấn – quan hệ và nhận xét

Ma trận dưới đây ánh xạ *18 quan hệ* (nhóm theo quy mô dữ liệu) với *14 nhóm kịch bản chính* (đủ 13 kịch bản lõi `KB1`–`KB9` kèm `CN-TVP`), kèm tổng số kịch bản Đọc/Ghi và đặc tính tải làm cơ sở cho bước phân tích truy vấn kế tiếp:

#let mhead(txt) = table.cell(fill: luma(228), align: center)[*#txt*]
#let mcell(txt) = {
  if txt == "" { [] }
  else if txt.contains("I") or txt.contains("U") or txt.contains("D") {
    table.cell(fill: rgb("#FEF3C7"), align: center)[*#txt*]
  } else {
    table.cell(fill: rgb("#DBEAFE"), align: center)[#txt]
  }
}

#set text(size: 6.6pt)
#table(
  columns: (1.65fr, ..range(14).map(_ => 0.48fr), 0.50fr, 0.92fr),
  align: center,
  inset: 2.0pt,
  table.header(
    mhead("Quan hệ (Dòng)"),
    mhead("KB1"), mhead("KB2"), mhead("KB3.1"), mhead("KB3.2"), mhead("KB3.3*"), mhead("KB4.1"), mhead("KB4.2"), mhead("KB4.3*"),
    mhead("KB5"), mhead("KB6"), mhead("KB7"), mhead("KB8"), mhead("KB9"), mhead("CN\nTVP"),
    mhead("R/W"), mhead("Đặc tính tải"),
  ),
  table.cell(colspan: 17, fill: luma(240), align: left)[*Nhóm 1: 6 bảng giao dịch lớn ($>= 140.000$ dòng) — Trọng tâm phân tích chi phí đọc/ghi*],
  align(left)[`CHECK_IN` (6,42M)], mcell("R,I"), mcell("R,U"), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell("R"), mcell(""), mcell(""), mcell("R"), mcell(""), mcell("R"), [5/2], [Đọc/Ghi rất nóng],
  align(left)[`CHI_TIET_HOA_DON` (227k)], mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell("R"), mcell(""), mcell(""), mcell(""), mcell("R"), mcell("R,U"), mcell("R"), mcell(""), mcell(""), [4/1], [Đọc theo `MaHD`],
  align(left)[`LICH_SU_DIEM` (174k)], mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell("R,I"), mcell("R,I"), mcell(""), mcell(""), [2/2], [Đọc theo `MaHD`/`MaHV`],
  align(left)[`HOA_DON` (164k)], mcell("R"), mcell(""), mcell("R"), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell("R"), mcell("R,U"), mcell("R,U"), mcell("R"), mcell(""), [6/2], [Đọc nóng `KB1`],
  align(left)[`LICH_HEN_PT` (160k)], mcell(""), mcell(""), mcell("R,I"), mcell("R,U"), mcell("R,U"), mcell("R"), mcell("R"), mcell("R"), mcell(""), mcell(""), mcell(""), mcell("R,U"), mcell(""), mcell("R"), [8 / *4*], [Ghi nóng + đọc tháng],
  align(left)[`GOI_DA_MUA` (141k)], mcell("R,U"), mcell(""), mcell("R,U"), mcell("R,U"), mcell(""), mcell("R"), mcell(""), mcell(""), mcell(""), mcell(""), mcell("I"), mcell("R,U"), mcell(""), mcell("R"), [6 / *5*], [Ghi nhiều nhất],
  table.cell(colspan: 17, fill: rgb("#DCFCE7"), align: left)[*Nhóm 2: 2 bảng tổng hợp hạ chuẩn*],
  align(left)[`TH_CHI_TIEU_NGAY` (160k)], mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell("I,U"), mcell("U"), mcell("R"), mcell(""), [1/2], [Đọc lô đêm `KB9`],
  align(left)[`TH_DOANH_THU_NGAY` (4,4k)], mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell("R,I,U"), mcell("I,U"), mcell("I,U"), mcell(""), mcell(""), [1 / *3*], [Ghi dòng nóng],
  table.cell(colspan: 17, fill: luma(240), align: left)[*Nhóm 3: 10 bảng hồ sơ & danh mục (`HOI_VIEN` 80k; 9 bảng nhỏ 5–148 dòng)*],
  align(left)[`HOI_VIEN` (80k)], mcell("R"), mcell(""), mcell("R"), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell("R,U"), mcell("R,U"), mcell("R,U"), mcell(""), [5 / *3*], [Đọc nhiều + `BL-TV1`],
  align(left)[`LICH_SU_CONG_TAC` (148)], mcell(""), mcell(""), mcell("R"), mcell(""), mcell("R"), mcell(""), mcell("R,I,U"), mcell("R"), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), [4/1], [Bảng nhỏ (RAM)],
  align(left)[`NHAN_VIEN` (135)], mcell(""), mcell(""), mcell("R"), mcell(""), mcell("R"), mcell("R"), mcell("R,U"), mcell("R"), mcell(""), mcell("R"), mcell(""), mcell("R"), mcell(""), mcell(""), [7/1], [Bảng nhỏ (RAM)],
  align(left)[`TON_KHO` (72)], mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell("U"), mcell("U"), mcell(""), mcell("I"), [0 / *3*], [Ghi tranh chấp],
  align(left)[`CHI_NHANH_DICH_VU` (60)], mcell(""), mcell(""), mcell("R"), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell("R"), mcell(""), mcell(""), mcell("R,I,D"), [3/1], [Bảng nhỏ (RAM)],
  align(left)[`CONG_QUET` (48)], mcell("R"), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell("R"), [2/0], [Bảng nhỏ (RAM)],
  align(left)[`CHI_NHANH` (12)], mcell("R"), mcell(""), mcell("R"), mcell(""), mcell(""), mcell("R"), mcell("R,U"), mcell(""), mcell("R"), mcell("R"), mcell(""), mcell(""), mcell(""), mcell("R,I,U"), [7/2], [Bảng nhỏ (RAM)],
  align(left)[`GOI_DICH_VU` (8)], mcell("R"), mcell(""), mcell("R"), mcell("R"), mcell(""), mcell("R"), mcell(""), mcell(""), mcell(""), mcell(""), mcell("R"), mcell(""), mcell(""), mcell("R"), [6/0], [Bảng nhỏ (RAM)],
  align(left)[`SAN_PHAM` (6)], mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell("R"), [1/0], [Bảng nhỏ (RAM)],
  align(left)[`DICH_VU` (5)], mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell("R"), [1/0], [Bảng nhỏ (RAM)],
)
#set text(size: 8.5pt)
*Chú giải:* Ô xanh = chỉ đọc (`R`); ô vàng = có ghi (`I`/`U`/`D`); cột `R/W` = số kịch bản Đọc / Ghi (in đậm khi bảng có từ 3 kịch bản ghi). Ngoài 14 nhóm trên, `BL-TV1` đọc `HOI_VIEN` theo `SDT`, `BL-TV5` đọc 20 giao dịch điểm gần nhất trên `LICH_SU_DIEM`, và 7 truy vấn phụ phân hệ PT/QLNS (`PT-TVP1–6b`, đọc/ghi trên `LICH_HEN_PT`, `NHAN_VIEN`, `LICH_SU_CONG_TAC`) được tóm tắt tại Mục 5.4.
#set text(size: 10.5pt)

=== Nhận xét từ ma trận tham chiếu

1. *6 bảng giao dịch lớn ($>= 140.000$ dòng) là trọng tâm tối ưu:*
   - `CHECK_IN` (*6,42 triệu dòng*): vừa ghi liên tục (`20.000` lượt/ngày ở `KB1`/`KB2`), vừa bị đọc nặng bởi báo cáo `KB5`, `CN-TVP2` và kiểm tra hủy `KB8`. Mọi cấu trúc tăng tốc trên bảng này phải cân nhắc kỹ chi phí ghi.
   - `HOA_DON` (*163.872 dòng*): được đọc ở *mọi* lượt check-in `KB1` (để xác định gói thuộc hội viên nào) và ghi ở `KB7`/`KB8`. Cần tối ưu đường đọc theo hội viên nhưng tránh làm chậm luồng thanh toán.
   - `GOI_DA_MUA` (*141.369 dòng*): chịu nhiều kịch bản ghi nhất (`5/14`: `KB1`, `KB3.1`, `KB3.2`, `KB7`, `KB8`), trong khi mọi đường đọc đều đã đi qua khóa chính hoặc `(MaHD, MaDong)`. Cần giữ gọn để tránh tăng chi phí ghi.
   - `LICH_HEN_PT` (*160.061 dòng*): chịu đồng thời ghi tranh chấp (`KB3.1`, `KB3.2`, `KB3.3*`, `KB8`) và đọc tổng hợp cuối tháng (`KB4.1`, `KB4.3*`).
   - `LICH_SU_DIEM` (*174.086 dòng*): chỉ chèn mới (`KB7`, `KB8`) nhưng bị đọc lặp lại theo `MaHD` (cuối `KB7`) và theo hội viên gần nhất (`BL-TV5`).
   - `CHI_TIET_HOA_DON` (*226.690 dòng*): mọi truy vấn đều lọc theo `MaHD` (trùng phần đầu khóa chính), không xuất hiện điểm nghẽn đọc.
2. *2 bảng tổng hợp hạ chuẩn (`TH_DOANH_THU_NGAY`, `TH_CHI_TIEU_NGAY`):*
   - `TH_DOANH_THU_NGAY` (*4.380 dòng*) giúp báo cáo `KB6` tránh quét lại hóa đơn gốc, nhưng dòng `(Ngay, MaCN)` là điểm ghi tranh chấp khi nhiều quầy thanh toán cùng lúc.
   - `TH_CHI_TIEU_NGAY` (*159.964 dòng*) có khóa chính ghép `(MaHV, Ngay)`, thuận lợi để gom nhóm theo hội viên cho tác vụ đêm `KB9`.
3. *10 bảng hồ sơ và danh mục:*
   - `HOI_VIEN` (*80.000 dòng*) vừa bị cập nhật thường xuyên ở `KB7`/`KB8`/`KB9`, vừa bị tra cứu theo `SDT` ở quầy lễ tân (`BL-TV1`).
   - 9 bảng nhỏ (`5–148` dòng) nằm trọn trong 1–3 trang RAM nên không cần tối ưu truy xuất phụ; riêng `TON_KHO` (`72` dòng) chịu 3 kịch bản ghi nên trọng tâm là xử lý đồng thời.

== Mẫu phân tích truy vấn và nhận xét

Mục này trình bày *16 Mẫu phân tích truy vấn* theo biểu mẫu chuẩn Chương 7, bao phủ *13 kịch bản lõi* (`KB1`–`KB9`) và *3 truy vấn phụ tải lớn* (`BL-TV1`, `BL-TV5`, `CN-TVP2`), kèm bảng tóm tắt *7 truy vấn phụ phân hệ PT/QLNS (`PT-TVP1`–`PT-TVP6b`)* ở cuối mục. Toàn bộ 16 mẫu phân tích chi phí truy xuất trực tiếp trên *lược đồ quan hệ thuần* từ Chương 4 (chỉ có khóa chính `PK` và khóa ứng viên `UQ`, chưa thiết kế bất kỳ chỉ mục phụ hay phân vùng dữ liệu nào) nhằm chỉ rõ các điểm nghẽn đọc – ghi làm đầu vào cho bước đề xuất giải pháp vật lý ở Mục 5.5.

*Quy ước biểu mẫu:*
- Khối lượng quan hệ (`KL`) lấy thống nhất theo bộ benchmark ở Mục 5.1.2 (`CHECK_IN: 6.423.103`, `HOA_DON: 163.872`, `LICH_SU_DIEM: 174.086`, `LICH_HEN_PT: 160.061`, `HOI_VIEN: 80.000`, ...).
- Câu lệnh SQL trong từng mẫu là *bản rút gọn* các bước truy xuất chính từ thủ tục cài đặt tương ứng (`db/02_procs_*.sql`, `db/proc_FL-05-06-07.sql`).
- Trong *Đồ thị con đường truy xuất*: nút xanh-xám `[R]` là chỉ đọc, nút vàng `[I/U]` là có ghi; mũi tên đậm là điểm bắt đầu; `→` là quan hệ đến-1 và `↠` là đến-nhiều kèm `(min, avg, max)`.
- Bảng *Thông số về truy xuất* thể hiện số dòng phải quét trên lược đồ quan hệ thuần (chưa có chỉ mục hiệu năng, chỉ mục lọc hay phân vùng); biểu mẫu đầy đủ của các truy vấn phụ còn lại lưu trong thư mục `docs/` (gồm `docs/Kịch bản và mẫu truy vấn Lịch hẹn PT_QLNS.docx`).

#include "phase2_query_forms.typ"

#block(breakable: false)[
*Tóm tắt 7 truy vấn phụ phân hệ Lịch hẹn PT & Quản lý nhân sự (`PT-TVP1`–`PT-TVP6b`):*
Ngoài 6 kịch bản lõi (`KB3.1–KB4.3*`) trình bày đầy đủ ở trên, đặc tả phân hệ PT/QLNS trong `docs/Kịch bản và mẫu truy vấn Lịch hẹn PT_QLNS.docx` gồm 7 truy vấn phụ (trong đó có 3 nghiệp vụ ghi `PT-TVP3`, `PT-TVP6a`, `PT-TVP6b`) cần được xét cùng lúc khi cân bằng chi phí đọc – ghi ở Mục 5.5:

#set text(size: 8.2pt)
#table(
  columns: (0.85fr, 1.55fr, 0.72fr, 0.95fr, 2.35fr),
  align: (left, left, center, left, left),
  table.header([*Mã TVP*], [*Nghiệp vụ*], [*Đọc / Ghi*], [*Tần suất*], [*Bảng tác động & Yêu cầu cân nhắc cho thiết kế vật lý*]),
  [*PT-TVP1*], [Tra cứu danh sách PT khả dụng theo CN & khung giờ], [Chỉ đọc (`R`)], [300–500/ngày], [`NHAN_VIEN`, `LICH_SU_CONG_TAC`, `LICH_HEN_PT`; lọc lịch `Đã đặt` theo `(MaPT, NgayGioTap)` cùng điều kiện với `KB3.1`.],
  [*PT-TVP2*], [Tra cứu lịch hẹn PT (theo CN / PT / Hội viên)], [Chỉ đọc (`R`)], [300–500/ngày], [`LICH_HEN_PT`, `HOI_VIEN`, `NHAN_VIEN`; lọc theo `(MaCN, NgayGioTap)` hoặc `(MaPT/MaHV, NgayGioTap)` ở trạng thái `Đã đặt`.],
  [*PT-TVP3*], [Đánh giá buổi tập PT đã hoàn thành (`DanhGia` 1–5)], [Đọc + Ghi (`R, U`)], [100–300/ngày], [`LICH_HEN_PT` (tìm theo `PK` và `UPDATE DanhGia`); cần tránh đính kèm `DanhGia` vào các cấu trúc tăng tốc đọc trên bảng này để không tăng chi phí ghi.],
  [*PT-TVP4*], [Tra cứu lịch sử công tác của nhân viên], [Chỉ đọc (`R`)], [10–15/ngày], [`NHAN_VIEN`, `LICH_SU_CONG_TAC`, `CHI_NHANH`; lọc theo khóa ứng viên `(MaNV, TuLuc)` (bảng chỉ 148 dòng, nằm trọn RAM).],
  [*PT-TVP5*], [Báo cáo hiệu suất HLV (số buổi & điểm đánh giá TB)], [Chỉ đọc (`R`)], [5–10/ngày], [`LICH_HEN_PT`, `NHAN_VIEN`; tần suất thấp, đọc cột `DanhGia` theo chi nhánh/kỳ — cần cân nhắc tránh tạo cấu trúc riêng gây nặng thao tác ghi.],
  [*PT-TVP6a*], [Cập nhật lương cơ bản, SĐT & thêm mới nhân viên], [Đọc + Ghi (`R, I, U`)], [18–36/tháng], [`NHAN_VIEN`, `LICH_SU_CONG_TAC`; truy xuất trực tiếp qua `PK`, không có điểm nghẽn.],
  [*PT-TVP6b*], [Nghỉ việc & đổi chức vụ nhân viên], [Đọc + Ghi (`R, U`)], [1–4/tháng], [`NHAN_VIEN`, `LICH_SU_CONG_TAC`, `LICH_HEN_PT`, `CHI_NHANH`; kiểm lịch `Đã đặt` tương lai & đóng đợt công tác mở (`RB23`).],
)
#set text(size: 10.5pt)
]

== Đề xuất giải pháp vật lý và cài đặt

=== Rà soát Clustered Index và 5 Filtered Unique Index nền (Baseline)

Kết quả kiểm tra vật lý (`sys.dm_db_index_physical_stats(..., 'SAMPLED')`) trên bộ `benchmark` cho thấy toàn bộ Clustered Index thiết kế ở Giai đoạn 1 đều đạt độ đầy trang `97,0%–99,6%`, phân mảnh `0,00%–0,22%` ở các bảng lớn, chiều sâu cây B-tree chỉ `2–3` tầng:

#set text(size: 8.6pt)
#table(
  columns: (1.4fr, 1.95fr, auto, auto, auto, 1.75fr),
  align: (left, left, right, right, right, left),
  table.header([*Bảng*], [*Clustered Index*], [*Trang lá*], [*Đầy trang*], [*Phân mảnh*], [*Kết luận*]),
  [`CHECK_IN`], [`CX_CHECK_IN_ThoiGianVao (ThoiGianVao, MaCheckIn)`], [60.217], [99%+], [0%], [Giữ (16B cố định, nối cuối, aligned).],
  [`HOA_DON`], [`PK_HOA_DON (MaHD)`], [2.722], [99,1%], [0,00%], [Giữ (`MaHD` tăng tuần tự).],
  [`LICH_SU_DIEM`], [`PK_LICH_SU_DIEM (MaGD)`], [2.206], [99,5%], [0,14%], [Giữ (`seq_MaGD` nối cuối).],
  [`LICH_HEN_PT`], [`PK_LICH_HEN_PT (MaLichHen)`], [2.140], [99%+], [0%], [Giữ (tránh page split nếu đặt trên `NgayGioTap`).],
  [`CHI_TIET_HOA_DON`], [`PK_CHI_TIET_HOA_DON (MaHD, MaDong)`], [1.764], [99,6%], [0,00%], [Giữ (dòng cùng HĐ nằm liền kề).],
  [`HOI_VIEN`], [`PK_HOI_VIEN (MaHV)`], [1.742], [99,2%], [0,11%], [Giữ (seek PK & lô `KB9`).],
  [`GOI_DA_MUA`], [`PK_GOI_DA_MUA (MaGoiDaMua)`], [1.718], [99,4%], [0,00%], [Giữ (dùng sẵn `UQ (MaHD, MaDong)`).],
  [`TH_CHI_TIEU_NGAY`], [`PK_TH_CHI_TIEU_NGAY (MaHV, Ngay)`], [895], [99,3%], [0,22%], [Giữ (Stream Aggregate cho `KB9`).],
  [`TH_DOANH_THU_NGAY`], [`PK_TH_DOANH_THU_NGAY (Ngay, MaCN)`], [29], [97,0%], [3,45%], [Giữ (bảng nhỏ `0,24 MB`).],
)
#set text(size: 10.5pt)

Song song đó, *5 Filtered Unique Index* trong `db/01_schema.sql` bắt buộc tồn tại ở cả Baseline và Tuned để bảo vệ toàn vẹn dưới đồng thời:
1. `UX_HOI_VIEN_CCCD` trên `HOI_VIEN (CCCD) WHERE CCCD IS NOT NULL` (`RB01`).
2. `UX_LICH_SU_CONG_TAC_DotMo` trên `LICH_SU_CONG_TAC (MaNV) WHERE DenLuc IS NULL` (`RB23`, `133` dòng).
3. `UX_CHECK_IN_LuotMo` trên `CHECK_IN (MaHV) WHERE ThoiGianRa IS NULL ON [PRIMARY]` (`RB10`, `12` dòng / `0,02 MB`).
4. `UX_LICH_HEN_PT_CaHLV` trên `LICH_HEN_PT (MaPT, NgayGioTap) WHERE TrangThai = N'Đã đặt'` (`RB12`, `1.295` dòng / `0,09 MB`).
5. `UX_LICH_HEN_PT_CaHoiVien` trên `LICH_HEN_PT (MaHV, NgayGioTap) WHERE TrangThai = N'Đã đặt'` (`RB12`, `1.295` dòng / `0,09 MB`).

=== Cài đặt Chỉ mục Nonclustered (`db/04_indexes.sql`) và đối chiếu Kế hoạch thực thi

Cấu hình *Tuned* hợp nhất đúng *6 Nonclustered Index (`I1`–`I6`)* với tổng dung lượng bổ sung *`301,2 MB`*. Dưới đây là chi tiết cài đặt và đối chiếu *Actual Execution Plan* (trích trực tiếp từ các tệp `.sqlplan` xuất trên SSMS trong `bench/`) cho từng chỉ mục:

#set text(size: 8.3pt)
#table(
  columns: (0.4fr, 2.2fr, 0.9fr, 2.0fr, 0.72fr, 0.78fr),
  align: (center, left, left, left, right, left),
  table.header([*Mã*], [*Tên Index*], [*Bảng*], [*Định nghĩa (Key / INCLUDE / WHERE)*], [*Dung lượng*], [*Phục vụ*]),
  [*I1*], [`IX_HOA_DON_MaHV_TrangThai`], [`HOA_DON`], [`(MaHV, TrangThai)` — không `WHERE` tránh parameter sniffing], [9,07 MB], [`KB1` (`<50 ms`)],
  [*I2*], [`IX_CHECK_IN_MaCN_ThoiGianVao`], [`CHECK_IN`], [`(MaCN, ThoiGianVao)` `INCLUDE (ThoiGianRa, MaHV)` *(aligned khi phân vùng)*], [262,59 MB], [`KB5`, `CN-TVP2`, `FL-13`],
  [*I3*], [`IX_LICH_HEN_PT_` \ `HoanThanh_NgayGioTap`], [`LICH_HEN_PT`], [`(NgayGioTap, MaPT)` `INCLUDE (MaCN, MaGoiDaMua)` `WHERE TrangThai = N'Đã hoàn thành'`], [6,34 MB], [`KB4.1`, `KB4.3*`],
  [*I4*], [`IX_LICH_SU_DIEM_MaHD`], [`LICH_SU_DIEM`], [`(MaHD)` `INCLUDE (Loai, SoDiem)` `WHERE MaHD IS NOT NULL`], [8,99 MB], [`KB7`, `KB8`],
  [*I5*], [`IX_LICH_SU_DIEM_MaHV_ThoiDiem`], [`LICH_SU_DIEM`], [`(MaHV, ThoiDiem DESC)` `INCLUDE (Loai, SoDiem, MaHD)`], [11,70 MB], [`BL-TV5`],
  [*I6*], [`IX_HOI_VIEN_SDT`], [`HOI_VIEN`], [`(SDT)` — không `INCLUDE` để bảo vệ `KB7`], [2,51 MB], [`BL-TV1`],
)
#set text(size: 10.5pt)

==== Kịch bản Index 1 (`I1`): Tra gói hội viên khi check-in tại cổng (`KB1`)

- *Lý do & tần suất:* `KB1` chạy `20.000` lần/ngày (đỉnh `3.500` lần/giờ, mục tiêu `< 50 ms`). Vì `GOI_DA_MUA` không lưu `MaHV`, bước tìm gói phải nối qua `HOA_DON (MaHV, TrangThai)`. Không đặt `WHERE MaHV IS NOT NULL` để tránh bẫy *parameter sniffing* khi truyền biến `@MaHV`; không cần `INCLUDE (MaHD)` vì `MaHD` đã nằm sẵn ở trang lá qua Clustered Key.
```sql
-- Lệnh cài đặt I1 (dung lượng: 9,07 MB)
CREATE NONCLUSTERED INDEX IX_HOA_DON_MaHV_TrangThai
    ON dbo.HOA_DON (MaHV, TrangThai);

-- Truy vấn trọng tâm trong usp_CheckIn_VaoCong
SELECT TOP (1) g.MaGoiDaMua, d.ThoiHanThang, d.SoBuoi, g.NgayKichHoat
FROM dbo.GOI_DA_MUA g
JOIN dbo.HOA_DON h ON h.MaHD = g.MaHD
JOIN dbo.GOI_DICH_VU d ON d.MaGoi = g.MaGoi
WHERE h.MaHV = @MaHV AND h.TrangThai = N'Đã thanh toán' AND d.MaDV = @MaDV;
```
#plan-compare(
  "I1 trên KB1 (usp_CheckIn_VaoCong + usp_CheckIn_CheckOut)",
  "Clustered Index Scan [HOA_DON].[PK_HOA_DON]",
  "Index Seek [HOA_DON].[IX_HOA_DON_MaHV_TrangThai]",
  "Toàn bảng HOA_DON (163.872 dòng)",
  "Chỉ các hóa đơn của 1 hội viên (2–4 dòng)",
  "HOA_DON: 2.734 LR",
  "HOA_DON: 6 LR (riêng KB1: 3 LR)",
  "Quét toàn bảng mỗi lượt quẹt thẻ",
  "Covering Index Seek (0 Key Lookup)",
  "66–69 ms (KB1+KB2) / ~28–30 ms (KB1)",
  "10 ms (KB1+KB2) / ~3 ms (KB1)",
  "Giảm 56–59 ms cho trọn vòng KB1+KB2 (giảm 25–27 ms cho riêng KB1), đưa check-in cổng xuống rất xa dưới ngưỡng 50 ms."
)
#ssms-pair(
  "figures/KB1_baseline.png",
  "figures/KB1_Tuned.png",
  [Baseline (`KB1_Baseline.sqlplan`): `Clustered Index Scan [HOA_DON].[PK_HOA_DON]` (`92%`, đọc `163.876` dòng, `I/O Cost = 2,01876`, `19 ms`, cảnh báo Missing Index `98,2%`)],
  [Có `I1` (`KB1_Tuned.sqlplan`): `Index Seek [HOA_DON].[IX_HOA_DON_MaHV_TrangThai]` (`8%`, đọc `2` dòng, `I/O Cost = 0,003125`, `0 ms`, hết cảnh báo Missing Index)],
  [Actual Execution Plan của `KB1` trước và sau khi áp dụng chỉ mục `I1`],
  width: 96%,
)

==== Kịch bản Index 2 (`I2`): Báo cáo lấp đầy theo giờ (`KB5`) và danh sách check-in theo khung giờ (`CN-TVP2`)

- *Lý do & tần suất:* `CHECK_IN` có `6.423.103` dòng và chỉ gom cụm theo `(ThoiGianVao, MaCheckIn)` nên truy vấn lọc theo chi nhánh `@MaCN` phải quét trộn lẫn cả 12 chi nhánh. Đặt `ThoiGianRa` ở `INCLUDE` (không đặt ở Key) để thao tác check-out (`UPDATE ThoiGianRa`) cập nhật tại chỗ trên trang lá, không phải di chuyển nút trong B-tree.
```sql
-- Lệnh cài đặt I2 (aligned trên ps_CheckIn_Thang ở DB phân vùng; dung lượng: 262,59 MB)
CREATE NONCLUSTERED INDEX IX_CHECK_IN_MaCN_ThoiGianVao
    ON dbo.CHECK_IN (MaCN, ThoiGianVao)
    INCLUDE (ThoiGianRa, MaHV)
    ON ps_CheckIn_Thang (ThoiGianVao);

-- Lời gọi thủ tục đo đối chiếu (biên tháng 2026-12-01 tại CN01)
EXEC dbo.usp_BaoCao_LapDayTheoGio @MaCN = 'CN01', @NgayBaoCao = '2026-12-01';
```
#plan-compare(
  "I2 trên KB5 (KB5_1_Unpart_Baseline.sqlplan vs KB5_2_Unpart_CoveringIdx.sqlplan)",
  "Clustered Index Seek [CHECK_IN].[CX_CHECK_IN_ThoiGianVao]",
  "Index Seek [CHECK_IN].[IX_CHECK_IN_MaCN_ThoiGianVao] (Covering)",
  "74.676.888 dòng đọc (trộn 12 chi nhánh)",
  "5.987.340 dòng đọc (đúng 1/12 chi nhánh CN01)",
  "CHECK_IN: 700.116 LR",
  "CHECK_IN: 31.332 LR (C4: 31.716 LR)",
  "20,5917",
  "4,37802 (C4: 4,38753)",
  "16.089 ms (16,09 s)",
  "200 ms (C4: 216 ms)",
  "Giảm 15,89 giây thời gian thực thi và giảm 668.784 logical reads mà không phát sinh Key Lookup vào bảng chính."
)

#ssms-pair("figures/kb5_c1_baseline.png", "figures/kb5_c3_covering_idx.png", [C1 Baseline (`KB5_1_Unpart_Baseline.sqlplan`): `Clustered Index Seek CX_CHECK_IN_ThoiGianVao`, đọc `74.676.888` dòng, `700.116` LR, gợi ý Missing Index Impact `77,85`], [C3 Tuned + `I2` (`KB5_2_Unpart_CoveringIdx.sqlplan`): `Index Seek IX_CHECK_IN_MaCN_ThoiGianVao`, đọc `5.987.340` dòng, `31.332` LR (`-668.784` LR), `0` Key Lookup], [Actual Execution Plan SSMS — Hiệu quả Covering Index `I2` trên `KB5` (`CN01`, biên tháng `2026-12-01`)])

==== Kịch bản Index 3 (`I3`): Tính hoa hồng tháng và đối soát công tác PT (`KB4.1`, `KB4.3*`)

- *Lý do & tần suất:* Cả `KB4.1` và `KB4.3*` đều lọc hằng literal `TrangThai = N'Đã hoàn thành'` trong khoảng 1 tháng `[@DauThang, @DauThangSau)`. Dùng *Filtered Covering Index* giúp SQL Server khớp `100%` lúc biên dịch, đồng thời không chạm vào `KB3.1` (`Đã đặt`), `KB3.2` (`Hủy`) và `PT-TVP3` (không đưa `DanhGia` vào `INCLUDE`).
```sql
-- Lệnh cài đặt I3 (dung lượng: 6,34 MB; 151.493 dòng hoàn thành)
CREATE NONCLUSTERED INDEX IX_LICH_HEN_PT_HoanThanh_NgayGioTap
    ON dbo.LICH_HEN_PT (NgayGioTap, MaPT)
    INCLUDE (MaCN, MaGoiDaMua)
    WHERE TrangThai = N'Đã hoàn thành';

-- Truy vấn đối soát KB4.3* (chạy cùng điều kiện lọc tháng với KB4.1)
EXEC dbo.usp_PT_DoiSoatLichSuCongTac @Thang = 11, @Nam = 2026;
```
#plan-compare(
  "I3 trên KB4.3* & KB4.1 (FL17_Baseline_All.sqlplan vs FL17_Tuned_All.sqlplan)",
  "Clustered Index Scan [LICH_HEN_PT].[PK_LICH_HEN_PT]",
  "Index Seek [LICH_HEN_PT].[IX_LICH_HEN_PT_HoanThanh_NgayGioTap]",
  "160.061 dòng (toàn bảng)",
  "12.708 dòng (đúng 1 tháng 11/2026)",
  "LICH_HEN_PT: 2.140 LR (Tổng KB4.3*: 2.146)",
  "LICH_HEN_PT: 73 LR (Tổng KB4.3*: 79; 0 Key Lookup)",
  "3,9612 (KB4.3*) / 9,3150 (KB4.1)",
  "2,1515 (KB4.3*) / 7,5084 (KB4.1)",
  "28–32 ms (KB4.3*) / 168 ms (KB4.1)",
  "15–21 ms (KB4.3*) / 166 ms (KB4.1)",
  "Cắt 96,6% logical reads trên LICH_HEN_PT (2.140 -> 73), giảm 11–13 ms cho KB4.3* và ghi nhận +0 logical reads write penalty trên KB3.1, KB3.2 (Hủy) và PT-TVP3."
)

#let ep-fig(path, caption) = figure(
  box(stroke: 0.5pt + luma(190), radius: 3pt, clip: true, image(path, width: 100%)),
  caption: caption,
  kind: image,
  supplement: [Hình],
)

#ep-fig("figures/ep_pt_kb41_baseline.png", [Actual Execution Plan SSMS — `KB4.1` (Query 8) trước tối ưu (`FL17_Baseline_All.sqlplan`): `Clustered Index Scan [PK_LICH_HEN_PT]` đọc `160.061` dòng, `Estimated Subtree Cost = 1,75787`, kèm cảnh báo Missing Index])

#ep-fig("figures/ep_pt_kb41_tuned.png", [Actual Execution Plan SSMS — `KB4.1` (Query 8) sau tối ưu `I3` (`FL17_Tuned_All.sqlplan`): `Index Seek [IX_LICH_HEN_PT_HoanThanh_NgayGioTap]` đọc `12.708` dòng, `0` Key Lookup, `Estimated Subtree Cost = 0,129991`])

#ep-fig("figures/ep_pt_kb43_baseline.png", [Actual Execution Plan SSMS — `KB4.3*` (Query 12) trước tối ưu (`FL17_Baseline_All.sqlplan`): `Clustered Index Scan [PK_LICH_HEN_PT]` chiếm `44%` chi phí toàn truy vấn (`160.061` dòng đọc, `0,021 s`)])

#ep-fig("figures/ep_pt_kb43_tuned.png", [Actual Execution Plan SSMS — `KB4.3*` (Query 12) sau tối ưu `I3` (`FL17_Tuned_All.sqlplan`): `Index Seek [IX_LICH_HEN_PT_HoanThanh_NgayGioTap]` giảm còn `6%` chi phí (`12.708` dòng đọc, `0,001 s`, `0` Key Lookup)])

==== Kịch bản Index 4 (`I4`): Đọc biến động điểm theo hóa đơn khi thanh toán & hủy (`KB7`, `KB8`)

- *Lý do & tần suất:* `KB7` (`1.500` lần/ngày, đỉnh `200`/giờ) và `KB8` (`15` lần/ngày) truy vấn `LICH_SU_DIEM` theo `MaHD`. Bộ lọc `WHERE MaHD IS NOT NULL` loại bỏ bút toán điều chỉnh không gắn hóa đơn và vẫn được Optimizer sử dụng với tham số `@MaHD` vì phép so sánh bằng ngầm loại `NULL`.
```sql
-- Lệnh cài đặt I4 (dung lượng: 8,99 MB; thời gian tạo: 132 ms)
CREATE NONCLUSTERED INDEX IX_LICH_SU_DIEM_MaHD
    ON dbo.LICH_SU_DIEM (MaHD)
    INCLUDE (Loai, SoDiem)
    WHERE MaHD IS NOT NULL;
```
#plan-compare(
  "I4 trên KB7d (C0_Baseline_KB7d.sqlplan vs C2_Nhom1_KB8moi_KB7d.sqlplan)",
  "Clustered Index Scan [LICH_SU_DIEM].[PK_LICH_SU_DIEM]",
  "Index Seek [LICH_SU_DIEM].[IX_LICH_SU_DIEM_MaHD] (Covering)",
  "174.086 dòng (toàn bảng)",
  "1 dòng (đúng hóa đơn @MaHD)",
  "LICH_SU_DIEM: 2.215 LR (Tổng KB7d: 2.225)",
  "LICH_SU_DIEM: 3 LR (Tổng KB7d: 12)",
  "1,91825",
  "0,02129",
  "26,32 ms (KB7a–c: 26,5–28,2 ms)",
  "0,415 ms (KB7a–c: 2,08–5,42 ms)",
  "Giảm 21,1–26,1 ms ở MỖI lần thanh toán hóa đơn (tiết kiệm ~3,3 triệu trang đọc/ngày trên toàn chuỗi)."
)

#ssms-pair("figures/plan_kb7d_truoc.png", "figures/plan_kb7d_sau.png", [Baseline: Clustered Index Scan trên `PK_LICH_SU_DIEM`, `2.215` logical reads], [Có `I4`: Index Seek trên `IX_LICH_SU_DIEM_MaHD`, `3` logical reads], [Execution plan trên SSMS của câu đọc điểm theo hóa đơn (`KB7d`), lấy từ lượt đo riêng câu này (`D0_Baseline_KB7d_DiemTheoHD.sqlplan`, `D1_DeXuat_KB7d_DiemTheoHD.sqlplan`), hóa đơn mẫu có `2` dòng điểm])

==== Kịch bản Index 5 (`I5`): Xem 20 giao dịch điểm gần nhất của hội viên (`BL-TV5`)

- *Lý do & tần suất:* `BL-TV5` chạy `1.000` lần/ngày (đỉnh `130`/giờ). Sắp sẵn `ThoiDiem DESC` trong khóa chỉ mục kèm `INCLUDE (Loai, SoDiem, MaHD)` triệt tiêu cả toán tử `TopN Sort` lẫn `Key Lookup`.
```sql
-- Lệnh cài đặt I5 (dung lượng: 11,70 MB; thời gian tạo: 145 ms)
CREATE NONCLUSTERED INDEX IX_LICH_SU_DIEM_MaHV_ThoiDiem
    ON dbo.LICH_SU_DIEM (MaHV, ThoiDiem DESC)
    INCLUDE (Loai, SoDiem, MaHD);

-- Truy vấn mẫu BL-TV5
SELECT TOP (20) ThoiDiem, Loai, SoDiem, MaHD
FROM dbo.LICH_SU_DIEM WHERE MaHV = @MaHV ORDER BY ThoiDiem DESC;
```
#plan-compare(
  "I5 trên BL-TV5 (C0_Baseline_TV5_LichSuDiem.sqlplan vs C2_Nhom1_KB8moi_TV5_LichSuDiem.sqlplan)",
  "Clustered Index Scan [PK_LICH_SU_DIEM] + TopN Sort",
  "Index Seek [IX_LICH_SU_DIEM_MaHV_ThoiDiem] (0 Sort, 0 Lookup)",
  "174.086 dòng",
  "6 dòng (tối đa 20 dòng gần nhất)",
  "2.215 LR (Tổng: 2.218 LR)",
  "3 LR (Tổng: 6 LR)",
  "1,94045",
  "0,00329",
  "25,79 ms (cold: 41,4–50,1 ms)",
  "0,082 ms (cold: 4,2–8,4 ms)",
  "Giảm 25,71 ms (warm) và giảm 37–42 ms (cold cache), triệt tiêu hoàn toàn Sort và read-ahead từ đĩa."
)

#ssms-pair("figures/plan_tv5_truoc.png", "figures/plan_tv5_sau.png", [Baseline: Clustered Index Scan rồi Sort (Top N Sort), `2.215` logical reads], [Có `I5`: Index Seek trên `IX_LICH_SU_DIEM_MaHV_ThoiDiem`, không còn Sort, `3` logical reads], [Execution plan trên SSMS của `BL-TV5`, khung Properties ứng với toán tử được chọn])

==== Kịch bản Index 6 (`I6`): Lễ tân tra cứu hội viên theo số điện thoại (`BL-TV1`)

- *Lý do & tần suất:* `BL-TV1` chạy `1.400` lần/ngày (đỉnh `190`/giờ khi lập hóa đơn). Chủ động *không* dùng `INCLUDE (HoTen, HangHoiVien, DiemHienCo)` vì đo thực nghiệm (`D2`) chứng minh `INCLUDE` làm tăng gấp đôi trang đọc khi `KB7` cập nhật điểm/hạng (`6` $arrow$ `12` LR), trong khi 1 Key Lookup chỉ tốn đúng `3` LR.
```sql
-- Lệnh cài đặt I6 (dung lượng: 2,51 MB; thời gian tạo: 120 ms)
CREATE NONCLUSTERED INDEX IX_HOI_VIEN_SDT ON dbo.HOI_VIEN (SDT);

-- Truy vấn mẫu BL-TV1
SELECT MaHV, HoTen, HangHoiVien, DiemHienCo FROM dbo.HOI_VIEN WHERE SDT = @SDT;
```
#plan-compare(
  "I6 trên BL-TV1 (C0_Baseline_TV1_SDT.sqlplan vs C2_Nhom1_KB8moi_TV1_SDT.sqlplan)",
  "Clustered Index Scan [HOI_VIEN].[PK_HOI_VIEN]",
  "Index Seek [IX_HOI_VIEN_SDT] + Key Lookup [PK_HOI_VIEN]",
  "80.000 dòng",
  "1 dòng",
  "1.750 LR",
  "6 LR (3 seek + 3 lookup)",
  "1,39531",
  "0,00657",
  "13,03 ms (cold: 24,8–29,0 ms)",
  "0,061 ms (cold: 0–4,1 ms)",
  "Giảm 12,97 ms (warm) và ~25 ms (cold) cho tra cứu quầy lễ tân, đồng thời giữ +0 LR write penalty cho UPDATE điểm/hạng của KB7."
)

#ssms-pair("figures/plan_tv1_truoc.png", "figures/plan_tv1_sau.png", [Baseline: Clustered Index Scan trên `PK_HOI_VIEN`, đọc `80.000` dòng, `1.750` logical reads], [Có `I6`: Index Seek trên `IX_HOI_VIEN_SDT` (`3` logical reads) và một Key Lookup], [Execution plan trên SSMS của `BL-TV1`], width: 72%)

==== Các ứng viên chỉ mục đã khảo sát và chủ động loại bỏ (tránh over-indexing)

#set text(size: 8.5pt)
#table(
  columns: (1.85fr, 0.78fr, 3.25fr),
  align: (left, right, left),
  table.header([*Ứng viên đã đo / khảo sát*], [*Kích thước*], [*Lý do loại bỏ & bằng chứng thực nghiệm*]),
  [`CHECK_IN (MaGoiDaMua)`], [199,39 MB], [Tạo mất `8,57 s`, tăng chi phí ghi cho `20.000` check-in/ngày và thêm 1 non-aligned index chỉ cho `KB8` (`15` lần/ngày). Thay bằng tối ưu câu lệnh `KB8`: thêm `c.ThoiGianVao >= @KichHoatSomNhat` để seek `CX_CHECK_IN_ThoiGianVao` (`C0_Baseline_KB8_CHECKIN.sqlplan` đọc `6.423.103` dòng / `60.217` LR / `1.436 ms` $arrow$ `C2_Nhom1_KB8moi_KB8_CHECKIN_TuNgayTT.sqlplan` đọc `57.892` dòng / `546` LR / `12,26 ms`).],
  [`LICH_HEN_PT (MaGoiDaMua)`], [8,77 MB], [Chỉ phục vụ `KB8` hiếm gặp (quét hiện tại chỉ mất `25–29 ms`), nhưng làm tăng chi phí ghi cho mọi lượt đặt/hủy lịch PT (`KB3.1`/`KB3.2`).],
  [`LICH_HEN_PT (MaCN, NgayGioTap) INCLUDE (4 cột)` (`H3`)], [Không tạo], [Không lọc `TrangThai`, chịu *write penalty* trên mọi `INSERT` (`KB3.1`), `UPDATE TrangThai` (`KB3.2`) và `UPDATE DanhGia` (`PT-TVP3`). Đo đối chứng mục `[6]` `FL-17` (`PT-TVP5` tại `CN02` không có `H3`) quét `160.061` dòng / `2.140` LR chỉ mất `19–29 ms` cho tần suất `8` lần/ngày nên loại bỏ trước khi cài đặt.],
  [`HOI_VIEN (SDT) INCLUDE (HoTen, HangHoiVien, DiemHienCo)`], [5,66 MB], [Đo thực tế trên `D2`: `BL-TV1` không nhanh hơn (`0,02` vs `0,04 ms`), nhưng `UPDATE` điểm/hạng của `KB7` tăng gấp đôi trang đọc (`6` $arrow$ `12` LR).],
  [`TH_CHI_TIEU_NGAY (Ngay) INCLUDE (TongChiTieuHopLe)`], [4,50 MB], [Đo thực tế trên `D2`: câu tổng 12 tháng của `KB9` *chậm hơn* (`63,99 ms` $arrow$ `79,14 ms`) vì mất thứ tự `MaHV` và phải chuyển sang Hash Aggregate.],
  [`HOA_DON (NgayThanhToan, MaCN)` & `(NgayHuy, MaCN)`], [12,92 MB], [Đo thực tế trên `D2`: `usp_DoiSoatHangTuHoaDon` *không nhanh hơn* (`178 ms` $arrow$ `199 ms`), làm tăng chi phí ghi `KB7`, trong khi `KB6` đã đọc từ `TH_DOANH_THU_NGAY` (`0–19 ms`).],
  [`GOI_DA_MUA (MaHD) INCLUDE` & `TH_DOANH_THU_NGAY (MaCN, Ngay)`], [—], [`GOI_DA_MUA` đã có `UQ (MaHD, MaDong)` (`3` LR); `TH_DOANH_THU_NGAY` chỉ `0,24 MB`, lọc theo cột 2 `MaCN` vẫn chỉ tốn `5` LR và `0 ms`.],
)
#set text(size: 10.5pt)

==== Đo tổn thất bảo trì chỉ mục trên các thao tác ghi CRUD (Write Penalty vs. Read Gain)

Để định lượng trực tiếp chi phí phải trả khi gán bộ `6` chỉ mục (`I1`–`I6`), hệ thống tích hợp bài đo tương tác `POST /api/system/compare-crud-overhead` (mục 4 trên tab *Benchmark Lab*): chạy cùng lô `500` dòng `INSERT` / `UPDATE` / `DELETE` trong `BEGIN TRAN ... ROLLBACK` (không làm bẩn dữ liệu) trên `FitLifeHub` (Baseline, `0 IX_*`) và `FitLifeHubPartitioned` (Tuned, `6 IX_*` + Partition), dùng `logical_reads` từ `sys.dm_exec_requests` làm thước đo định lượng chính xác (do `SYSDATETIME()` trên SQL Server Linux/Docker lượng tử theo nhịp `~4 ms`):

#set text(size: 8.3pt)
#table(
  columns: (0.65fr, 1.55fr, 1.15fr, 0.85fr, 0.85fr, 1.35fr),
  align: (center, left, left, right, right, right),
  table.header([*CRUD*], [*Thao tác (lô `500` dòng)*], [*Index chịu tác động*], [*Baseline LR*], [*Tuned LR*], [*Tổn thất (`+Δ LR` / dòng)*]),
  [`INSERT`], [`CHECK_IN` (12 CN, 6,42M dòng)], [`I2` (Aligned)], [`5.262`], [`7.951`], [`+2.689` (`+51,1%` · `+5,38`)],
  [`UPDATE`], [`CHECK_IN.ThoiGianRa` (lô 500)], [`I2` (`INCLUDE`)], [`1.613`], [`7.064`], [`+5.451` (`+337,9%` · `+10,90`)],
  [`INSERT`], [`LICH_SU_DIEM`], [`I4` + `I5` (2 index)], [`6.546`], [`11.017`], [`+4.471` (`+68,3%` · `+8,94`)],
  [`DELETE`], [`LICH_SU_DIEM`], [`I4` + `I5` (2 index)], [`3.137`], [`6.169`], [`+3.032` (`+96,7%` · `+6,06`)],
  [`UPDATE`], [`HOA_DON.TrangThai`], [`I1` (cột Key)], [`1.614`], [`4.647`], [`+3.033` (`+187,9%` · `+6,07`)],
  [`INSERT`], [`LICH_HEN_PT` (`Đã đặt`)], [`I3` (Filtered)], [`5.475`], [`5.483`], [*`+8` (`+0,1%` · `+0,02`)*],
  [`UPDATE`], [`LICH_HEN_PT` $arrow$ `Hoàn thành`], [`I3` (Filtered)], [`4.112`], [`5.633`], [`+1.521` (`+37,0%` · `+3,04`)],
  [`UPDATE`], [`HOI_VIEN` (điểm/chi tiêu)], [`I6` (0 `INCLUDE`)], [`3.120`], [`3.127`], [*`+7` (`+0,2%` · `+0,01`)*],
  [`INSERT`], [`HOI_VIEN` (đăng ký mới)], [`I6` (`SDT`)], [`1.697`], [`3.370`], [`+1.673` (`+98,6%` · `+3,35`)],
)
#set text(size: 10.5pt)

- *Xác nhận cơ chế bảo trì B-tree:* Thay đổi cột khóa `HOA_DON.TrangThai` trên `1` chỉ mục `I1` tốn `+6,07` LR/dòng (tương đương xóa khóa khỏi cả `2` chỉ mục `I4`+`I5`: `+6,06` LR/dòng) vì SQL Server phải xóa khóa cũ và chèn khóa mới. Ngược lại, thiết kế lọc (`I3`) và thu hẹp không `INCLUDE` (`I6`) giữ tổn thất xấp xỉ *`0` LR/dòng* trên 2 luồng ghi nóng (`INSERT` đặt lịch PT và `UPDATE` điểm/chi tiêu `KB7`).
- *Phân tách lô `500` dòng vs. OLTP `1` dòng trên `CHECK_IN.ThoiGianRa` (`I2`):* Kiểm tra chi tiết bằng `SET STATISTICS IO ON` cho thấy trên lô `500` dòng, `Baseline` chạy *Narrow Update Plan* (`0` Worktable) còn `Tuned` chuyển sang *Wide (per-index) Update Plan* phát sinh thêm `2.053` LR cho `Worktable` (Table Spool + Sort theo 12 chi nhánh), đẩy mức chênh lô lên `+10,90` LR/dòng. Ngược lại, khi chạy đúng thao tác check-out OLTP từng lượt (`1` dòng), `Baseline` đọc `3` LR và `Tuned` đọc *`6` LR* (*`+3` LR/lượt*, `0` Worktable) — xác nhận cột `INCLUDE` trên `I2` chỉ cộng thêm đúng `1` lần duyệt B-tree 3 tầng trong vận hành thực tế.
- *Điểm hòa vốn Đọc vs. Ghi:* Cùng bài đo ghi nhận lợi ích đọc tức thì trên 1 lượt `SELECT`: `I1` (`KB1`) tiết kiệm `-2.729` LR (`2.732` $arrow$ `3`), `I6` (`BL-TV1`) tiết kiệm `-1.755` LR (`1.758` $arrow$ `3`), `I5` (`BL-TV5`) tiết kiệm `-2.215` LR (`2.218` $arrow$ `3`) và `I3` (`KB4.3*`) tiết kiệm `-2.078` LR (`2.152` $arrow$ `74`). Như vậy chỉ cần *`1` lượt đọc* đã bù trọn chi phí ghi cho `250`–`680` dòng cập nhật tương ứng.

=== Cài đặt Phân vùng dữ liệu (`Partitioning` — `db/05_partition.sql`)

*Lý do chỉ phân vùng bảng `CHECK_IN`:* Mỗi ngày hệ thống ghi nhận khoảng `20.000` lượt check-in (trên `600.000` dòng/tháng; `6.423.103` dòng/năm, `472,30 MB`). Các bảng khác như `HOA_DON` (`21,34 MB`) và `LICH_HEN_PT` (`16,72 MB`) quá nhỏ để hưởng lợi từ phân vùng nên giữ nguyên khối.

*Yêu cầu xử lý và tần suất liên quan đến bảng `CHECK_IN`:*
#set text(size: 8.8pt)
#table(
  columns: (auto, 2.5fr, 1.4fr, 1.5fr),
  align: (center, left, left, left),
  table.header([*STT*], [*Tên xử lý / truy vấn*], [*Tần suất*], [*Tác động phân vùng*]),
  [1], [Check-in vào cổng & Check-out (`KB1`, `KB2`)], [20.000 lượt/ngày], [Seek toàn cục `UX_CHECK_IN_LuotMo`, không loại bỏ phân vùng theo ngày.],
  [2], [Danh sách check-in theo khung giờ ngày (`CN-TVP2` / `KB5b`)], [48 lần/ngày], [Cận dưới + trên trên `ThoiGianVao` $arrow$ cắt xuống đúng `1`–`2` phân vùng.],
  [3], [Báo cáo lấp đầy theo giờ giữ lượt qua đêm (`KB5`)], [18 lần/ngày], [Chỉ có cận trên `ThoiGianVao <= @Moc` $arrow$ chỉ loại bỏ phân vùng tương lai.],
  [4], [Lịch sử ra vào hội viên theo khoảng ngày (`HV-TVP6`)], [100–300 lần/ngày], [Cắt phân vùng theo khoảng `[Từ, Đến)` truyền bằng `DATETIME2(0)`.],
)
#set text(size: 10.5pt)

*Lệnh cài đặt phân vùng theo tháng (`RANGE RIGHT`, 15 phân vùng — `db/05_partition.sql`):*
- *Aligned (`ON ps_CheckIn_Thang(ThoiGianVao)`):* `CX_CHECK_IN_ThoiGianVao (ThoiGianVao, MaCheckIn)` và `I2` (`IX_CHECK_IN_MaCN_ThoiGianVao`).
- *Non-aligned toàn cục (`ON [PRIMARY]`):* `PK_CHECK_IN (MaCheckIn)` (`224,57 MB`) và `UX_CHECK_IN_LuotMo (MaHV) WHERE ThoiGianRa IS NULL` (`0,02 MB`).

```sql
CREATE PARTITION FUNCTION pf_CheckIn_Thang (datetime2(0))
AS RANGE RIGHT FOR VALUES (
    '2025-12-01', '2026-01-01', '2026-02-01', '2026-03-01', '2026-04-01',
    '2026-05-01', '2026-06-01', '2026-07-01', '2026-08-01', '2026-09-01',
    '2026-10-01', '2026-11-01', '2026-12-01', '2027-01-01'
);

CREATE PARTITION SCHEME ps_CheckIn_Thang
AS PARTITION pf_CheckIn_Thang ALL TO ([PRIMARY]);

CREATE UNIQUE CLUSTERED INDEX CX_CHECK_IN_ThoiGianVao
    ON dbo.CHECK_IN (ThoiGianVao, MaCheckIn)
    WITH (DROP_EXISTING = ON)
    ON ps_CheckIn_Thang (ThoiGianVao);
```

*Phân bố thực tế trên 15 phân vùng (`FitLifeHubPartitioned`):*
#set text(size: 8.6pt)
#table(
  columns: (auto, 1fr, auto, auto, 1fr, auto, auto, 1fr, auto),
  align: (right, left, right, right, left, right, right, left, right),
  table.header([*P\#*], [*Mốc*], [*Số dòng*], [*P\#*], [*Mốc*], [*Số dòng*], [*P\#*], [*Mốc*], [*Số dòng*]),
  [1], [`< 2025-12`], [0], [6], [`2026-04`], [601.679], [11], [`2026-09`], [601.680],
  [2], [`2025-12`], [47.435], [7], [`2026-05`], [621.736], [12], [`2026-10`], [621.735],
  [3], [`2026-01`], [247.980], [8], [`2026-06`], [601.678], [13], [`2026-11`], [601.344],
  [4], [`2026-02`], [406.271], [9], [`2026-07`], [621.735], [14], [`2026-12`], [220.029],
  [5], [`2026-03`], [608.066], [10], [`2026-08`], [621.735], [15], [`>= 2027-01`], [0],
)
#set text(size: 10.5pt)

*Truy vấn ví dụ kiểm chứng Partition Elimination (1 ngày giữa tháng & qua biên tháng 11 $arrow$ 12):*
```sql
SELECT COUNT(*) AS SoLuot
FROM dbo.CHECK_IN AS ci
WHERE ci.MaCN = 'CN01'
  AND ci.ThoiGianVao >= CAST('2026-11-30T00:00:00' AS DATETIME2(0))
  AND ci.ThoiGianVao <  CAST('2026-12-02T00:00:00' AS DATETIME2(0));
```
#plan-compare(
  "Partition + Aligned I2 (PartitionElim_1_SingleDay_P13.sqlplan & PartitionElim_2_MonthBoundary_P13_P14.sqlplan)",
  "Baseline CX_CHECK_IN (1 ngày / biên tháng)",
  "Aligned Index Seek I2 trên ps_CheckIn_Thang",
  "Đọc trộn 12 chi nhánh trong khoảng ngày",
  "1.563 dòng (1 ngày, P13) / 3.346 dòng (biên tháng, P13..P14)",
  "192 LR (1 ngày) / 382 LR (biên tháng)",
  "12 LR (1 ngày, 1 phân vùng) / 24 LR (biên tháng, 2 phân vùng)",
  "Quét rộng trên CX",
  "0,0345 (Actual Partition Count = 1 và 2)",
  "4 ms (1 ngày) / 8 ms (biên tháng)",
  "1 ms (1 ngày) / 2 ms (biên tháng)",
  "Phát hiện quan trọng: nếu truyền hằng chuỗi trần không ép kiểu DATETIME2(0), SQL Server không loại bỏ phân vùng (Actual Partition Count = 15, reads tăng từ 12 lên 59)."
)

#ssms-pair("figures/kb5_elim_1day_p13.png", "figures/kb5_elim_boundary_p13_p14.png", [1 ngày giữa tháng (`CN01`, `2026-11-15`): `Actual Partition Count = 1` (`P13`), `12` LR, `1.563` dòng đọc], [2 ngày qua biên tháng (`CN01`, `2026-11-30..12-01`): `Actual Partition Count = 2` (`P13..P14`), `24` LR, `3.346` dòng đọc], [Actual Execution Plan SSMS kiểm chứng *Partition Elimination* trên `ps_CheckIn_Thang` khi có cận dưới ép kiểu `DATETIME2(0)`])

- *Filegroup & vận hành dài hạn:* Trong Docker một đĩa, 15 phân vùng đặt trên `[PRIMARY]` để kiểm chứng *partition elimination* và tính *aligned* của `I2`. Khi chạy sản xuất nhiều năm, mỗi phân vùng đặt trên `FILEGROUP` riêng giúp: (1) lưu trữ dữ liệu cũ trong vài mili-giây bằng `SWITCH OUT` + `TRUNCATE` thay vì `DELETE` làm phình log; (2) bảo trì chỉ mục cục bộ từng tháng; và (3) đặt `FILEGROUP` cũ sang `READ_ONLY` để sao lưu từng phần.

=== Hạ chuẩn có kiểm soát, tối ưu thủ tục, hàm người dùng (UDF), bảo mật và Trigger

- *Hạ chuẩn có kiểm soát:* Hai bảng tổng hợp (`TH_DOANH_THU_NGAY`, `TH_CHI_TIEU_NGAY`) và cột lưu sẵn (`DiemHienCo`, `ChiTieu12Thang`, `HangHoiVien`) được cập nhật trong cùng giao dịch ACID với hóa đơn. Kèm theo là 3 thủ tục đối soát (`usp_DoiSoat_DoanhThuNgay`, `usp_DoiSoatHangTuHoaDon`, `usp_PT_DoiSoatLichSuCongTac`) và job hằng đêm lúc `02:00` (`db/06_jobs_banle.sql`).
- *Hàm người dùng (`UDF` — `db/03_functions.sql` & `db/proc_FL-05-06-07.sql`):* Cài đặt 3 hàm tránh xử lý từng dòng (*RBAR*) trên SQL Server 2022, nạp tự động qua `docker/init-db.sh`:
  + `dbo.fn_FL06_NguonDoanhThuNgay` (*Inline TVF*): tính doanh thu ròng có dấu từ `HOA_DON` + `CHI_TIET_HOA_DON`, dùng chung cho `KB6 (SOURCE)` và đối soát.
  + `dbo.fn_GoiHopLeVaoCong` (*Inline TVF*): lọc gói hợp lệ vào cổng (`RB08`/`RB09`) và ưu tiên gói thường trước vé Spa lẻ; Optimizer bung trực tiếp vào kế hoạch truy vấn.
  + `dbo.fn_TinhHangHoiVien` (*Scalar UDF `WITH SCHEMABINDING`*): quy đổi chi tiêu 12 tháng sang `Platinum`/`Gold`/`Silver` (`RB05`), đủ điều kiện *Scalar UDF Inlining*.
- *Tối ưu `KB8` (`db/02_procs_banle.sql`):* Dùng `@KichHoatSomNhat = MIN(NgayKichHoat)` để lọc `c.ThoiGianVao >= @KichHoatSomNhat` khi kiểm tra `CHECK_IN`. Nhờ đó `KB8` seek thẳng trên `CX_CHECK_IN_ThoiGianVao` (`0/6,42M` dòng vi phạm; ca `K16` an toàn cả khi giờ check-in trước giờ thanh toán).
- *Vòng đời hết hạn `GOI_DA_MUA` & tránh lock escalation (`FL-07`):*
  + *Chuyển `'Hết hạn'`:* Vé Spa lẻ chuyển ngay khi `SoBuoiConLai` giảm `1` $arrow$ `0` (`usp_CheckIn_VaoCong`). Gói PT chỉ chuyển trong `usp_LichHenPT_ChuyenTrangThai` sau khi hoàn thành/hủy mất buổi với `SoBuoiConLai = 0` và hết lịch `'Đã đặt'` (để giữ quyền hoàn buổi khi hủy sớm $gt.eq 2$ giờ). Gói quá hạn thời gian được quét lô `2.000` dòng/giao dịch bởi `usp_CapNhatGoiHetHan` lúc `02:00`.
  + *Kiểm tra hiệu lực thực tế & bỏ khóa quét rộng (`db/proc_FL-05-06-07.sql`):* `usp_ChiNhanh_CapNhatThongTinVaDichVu` (`REMOVE`) và `usp_ChiNhanh_DoiTrangThai` kiểm tra cả gói `'Đang hiệu lực'` lẫn `'Chưa kích hoạt'` còn hạn và còn buổi. Các câu `EXISTS` chưa có index trên `GOI_DA_MUA`, `CHECK_IN` và `LICH_HEN_PT` đọc bằng ảnh chụp RCSI (chỉ giữ `UPDLOCK, HOLDLOCK` trên khóa chính `CHI_NHANH`, `CHI_NHANH_DICH_VU`, `CONG_QUET`), tránh *lock escalation* khóa toàn bảng cả 12 chi nhánh.
- *Bảo mật mức CSDL (khuyến nghị Least Privilege RBAC khi triển khai sản xuất):* Kiến trúc định tuyến toàn bộ thao tác nghiệp vụ qua 21 thủ tục `dbo.usp_*` (kèm kiểm tra phân quyền chi nhánh trong thủ tục như `#50608`, `#51023`), cho phép khi triển khai thực tế chỉ cấp tối thiểu `GRANT EXECUTE` trên `dbo.usp_*` cho tài khoản ứng dụng và không cấp quyền `INSERT`/`UPDATE`/`DELETE` trực tiếp lên bảng gốc. Trong môi trường Docker lab/demo hiện tại (`api/`), ứng dụng kết nối bằng tài khoản `sa` nhằm phục vụ các tiện ích đặt lại fixture, kiểm thử chèn trực tiếp (`Case C`) và đo chi phí CRUD qua `sys.dm_exec_requests`.
- *Đánh giá Trigger (`docs/trigger-design.md`):* Nhóm *không* dùng trigger để cập nhật bảng tổng hợp vì: (1) dễ phá vỡ thứ tự khóa chống deadlock giữa `KB7`/`KB8` và `KB3.2`; (2) trùng lặp logic đã có trong 21 thủ tục và 5 Filtered Unique Index; (3) cộng thêm chi phí ẩn lên bảng nóng `CHECK_IN`. Mặc định hệ thống chạy *`0` trigger*; 3 *guard trigger* (`#54001`–`#54003`) được tách vào `db/03_triggers.sql` làm lớp bảo vệ tùy chọn chống sửa trực tiếp ngoài thủ tục.

== Phân tích kết quả đo hiệu năng và kiểm thử đồng thời

Số liệu dưới đây đo trực tiếp trên *SQL Server 2022* với bộ `benchmark` (`6.423.103` dòng `CHECK_IN`), lưu kèm `.sqlplan` và log `STATISTICS IO/TIME` trong `bench/`. Mọi bảng so sánh ghi rõ *thời gian Trước $arrow$ Sau*, *mức giảm* và *Logical Reads (`LR`)*.

=== Bảng tổng hợp cải thiện hiệu năng toàn hệ thống

#set text(size: 8.5pt)
#table(
  columns: (0.7fr, 1.75fr, 1.25fr, 1.15fr, 1.15fr),
  align: (left, left, right, right, right),
  table.header([*Kịch bản*], [*Nghiệp vụ đo*], [*Thời gian Trước $arrow$ Sau*], [*Giảm thực tế*], [*Logical Reads*]),
  [*KB1*], [Check-in vào cổng (warm, 1 lượt)], [`28–30 ms` $arrow$ *`3 ms`*], [`-25–27 ms`], [`HOA_DON`: `2.731` $arrow$ `3`],
  [*KB1+KB2*], [Trọn vòng Check-in + Check-out], [`66–69 ms` $arrow$ *`10 ms`*], [`-56–59 ms`], [`HOA_DON`: `2.734` $arrow$ `6`],
  [*KB2*], [Tra lượt mở theo `MaHV` (`UX`)], [*`0–2 ms`* (ổn định)], [—], [`CHECK_IN`: `4–11` LR],
  [*KB3.1*], [Kiểm trùng đặt lịch PT (`2×UX`)], [*`0 ms`* (ổn định)], [—], [`LICH_HEN_PT`: `2` LR],
  [*KB4.1*], [Hoa hồng tháng PT (`EXEC SP`)], [`168 ms` $arrow$ *`166 ms`* (warm)], [`-2 ms`], [`LH_PT`: `2.140` $arrow$ `73` (`-96,6%`)],
  [*KB4.3\**], [Đối soát công tác tháng (`SELECT` / `SP`)], [`28–32 ms` $arrow$ *`15–21 ms`*], [`-11–13 ms`], [`2.146` $arrow$ `79` (`-96,3%`)],
  [*KB5*], [Lấp đầy giờ `CN01` biên tháng (`SP`)], [`16.089 ms` $arrow$ *`200 ms`*], [`-15,89 s`], [`700.116` $arrow$ `31.332`],
  [*KB5a*], [Lấp đầy giờ `CN01` `2026-11-15`], [`4.372 ms` $arrow$ *`179 ms`*], [`-4,19 s`], [`55.652` $arrow$ `2.476`],
  [*KB6*], [Doanh thu 12 tháng toàn chuỗi (`SRC` $arrow$ `SUM`)], [`2.796 ms` $arrow$ *`19 ms`*], [`-2,78 s`], [`8.987` $arrow$ `55`],
  [*KB7*], [Thanh toán hóa đơn (`KB7a`–`KB7d`)], [`26,3–28,2 ms` $arrow$ *`0,4–5,4 ms`*], [`-21,1–26,1 ms`], [`2.225–2.406` $arrow$ `12–201`],
  [*KB8a*], [Hủy hóa đơn có gói chưa dùng], [`1.589 ms` $arrow$ *`85,3 ms`*], [`-1,50 s`], [`66.821` $arrow$ `4.922`],
  [*KB8b*], [Hủy hóa đơn chỉ có sản phẩm], [`28,4 ms` $arrow$ *`3,2 ms`*], [`-25,2 ms`], [`2.296` $arrow$ `94`],
  [*KB9*], [Xét hạng cả thủ tục (80.000 HV, 16 lô)], [`484 ms` $arrow$ `544 ms` (dao động giữa các lượt)], [— (không index nào giúp)], [Bước cộng chi tiêu: `901` LR, `63 ms`],
  [*BL-TV1*], [Tra hội viên theo SĐT (warm / cold)], [`13,0 ms` $arrow$ *`0,06 ms`* (`29` $arrow$ `4 ms`)], [`-13,0 ms` (`-25 ms`)], [`1.750` $arrow$ `6`],
  [*BL-TV5*], [20 giao dịch điểm gần nhất (warm / cold)], [`25,8 ms` $arrow$ *`0,08 ms`* (`50` $arrow$ `4–8 ms`)], [`-25,7 ms` (`-42 ms`)], [`2.218` $arrow$ `6`],
)
#set text(size: 10.5pt)

=== Phân tích phân hệ Check-in & Phân vùng `CHECK_IN` (`FL-13` / `FL-16` / `FL-19`)

==== Hiệu quả của `I1` cho `KB1` và đường truy cập toàn cục `KB2`

#set text(size: 8.6pt)
#table(
  columns: (1.4fr, 1.75fr, auto, auto, auto, auto, auto),
  align: (left, left, right, right, right, right, center),
  table.header([*Cấu hình*], [*Database*], [*KB1+KB2*], [*CPU*], [*`HOA_DON` LR*], [*`CHECK_IN` LR*], [*Đạt `< 50 ms`*]),
  [Baseline (chưa có `I1`)], [`FitLifeHub`], [66 ms], [56 ms], [2.734], [45], [Không],
  [Baseline (chưa có `I1`)], [`FitLifeHubPartitioned`], [69 ms], [63 ms], [2.734], [42], [Không],
  [Tuned (`+ I1`, `+ I2`)], [`FitLifeHub`], [*10 ms*], [*2 ms*], [*6*], [45], [*Đạt*],
  [Tuned (`+ I1`, `+ I2`)], [`FitLifeHubPartitioned`], [*10 ms*], [*4 ms*], [*6*], [42], [*Đạt*],
)
#set text(size: 10.5pt)

- *Đạt ngưỡng `< 50 ms`:* `I1` cắt `HOA_DON` từ `2.734` xuống `6` logical reads, kéo trọn vòng `KB1 + KB2` từ `66–69 ms` xuống *`10 ms`* (giảm `56–59 ms`). Việc thêm `I2` trên `CHECK_IN` giữ nguyên `42–45` LR khi check-in/check-out vì `ThoiGianRa` đặt ở `INCLUDE`.
- *Đường truy cập lượt mở (`KB2` / `KB1`):* Actual Execution Plan (`KB2_OpenVisit_GlobalSeek_Part.sqlplan`, `Subtree Cost = 0,6307`) xác nhận `KB2` seek chỉ mục toàn cục `UX_CHECK_IN_LuotMo` (`Partitioned = False`, `12` dòng) rồi Key Lookup đúng 1 dòng vào phân vùng `P14` (`11` LR, `0–2 ms`); khi không có lượt mở chỉ tốn `4` LR. Điều kiện lọc `MaHV` *không có partition elimination theo ngày*.

#ssms-pair(
  "figures/KB2_global_seek.jpg",
  "figures/KB2_key_lookup.jpg",
  [Global Seek trên `UX_CHECK_IN_LuotMo` (`ON [PRIMARY]`): đọc đúng `1` dòng (`I/O Cost = 0,003125`, `Elapsed: 0 ms`)],
  [Key Lookup vào `CX_CHECK_IN_ThoiGianVao`: `Partitioned = True`, `Actual Partition Count = 1` (seek thẳng `PtnId1000`, đọc `1` dòng, `0 ms`)],
  [Actual Execution Plan của `KB2` trên `FitLifeHubPartitioned` (`KB2_OpenVisit_GlobalSeek_Part.sqlplan`): seek chỉ mục lọc toàn cục rồi Key Lookup đúng 1 phân vùng],
  width: 94%,
)

#figure(
  image("figures/chart_load_test.png", width: 96%),
  caption: [Độ trễ `p95` và thông lượng (`req/s`) của `KB1` (`usp_CheckIn_VaoCong`) dưới tải đồng thời (`c = 1, 20, 50` phiên song song trên 12 chi nhánh): Tuned (`+ I1`) giữ `p95 = 40,9 ms` ($< 50$ ms) ngay cả ở `c = 50`, so với `290,6 ms` ở Baseline.],
)

==== So sánh 4 cấu hình (`C1`–`C4`): tách biệt tác động của Phân vùng so với Index `I2` trên `KB5`

#set text(size: 8.3pt)
#table(
  columns: (1.75fr, 1.15fr, 1.15fr, auto, auto, auto, auto),
  align: (left, left, left, right, right, right, right),
  table.header([*Truy vấn kiểm thử*], [*Cấu hình*], [*Index*], [*Partitions*], [*`CHECK_IN` LR*], [*CPU*], [*Elapsed*]),
  [`KB5` SP biên tháng (`2026-12-01`)], [`C1` Base Unpart], [`CX_CHECK_IN`], [N/A], [700.116], [—], [16.089 ms],
  [`KB5` SP biên tháng (`2026-12-01`)], [`C2` Base Part], [`CX_CHECK_IN`], [14 (`P1..P14`)], [702.876], [—], [5.826 ms],
  [`KB5` SP biên tháng (`2026-12-01`)], [`C3` Tuned Unpart], [`I2` Covering], [N/A], [*31.332*], [—], [*200 ms*],
  [`KB5` SP biên tháng (`2026-12-01`)], [`C4` Tuned Part], [`I2` Aligned], [14 (`P1..P14`)], [*31.716*], [—], [*216 ms*],
  [`KB5a` (`2026-11-15`, không cận dưới)], [`C1` $arrow$ `C3`], [`CX` $arrow$ `I2`], [N/A], [55.652 $arrow$ *2.476*], [17.535 $arrow$ *112 ms*], [4.372 $arrow$ *179 ms*],
  [`KB5a` (`2026-11-15`, không cận dưới)], [`C2` $arrow$ `C4`], [`CX` $arrow$ `I2`], [13 (`P1..P13`)], [55.555 $arrow$ *2.506*], [15.857 $arrow$ *281 ms*], [3.827 $arrow$ *435 ms*],
  [Lọc 1 ngày (`2026-11-15`, `1.563` dòng)], [`C2` $arrow$ `C4`], [`CX` $arrow$ `I2`], [*1 (`P13`)*], [192 $arrow$ *12*], [48 $arrow$ *4 ms*], [4 $arrow$ *1 ms*],
  [Lọc biên tháng (`11-30..12-02`, `3.346`)], [`C2` $arrow$ `C4`], [`CX` $arrow$ `I2`], [*2 (`P13..P14`)*], [382 $arrow$ *24*], [54 $arrow$ *3 ms*], [8 $arrow$ *2 ms*],
)
#set text(size: 10.5pt)

*Ba phát hiện thực nghiệm quan trọng:*
1. *Phần giảm thời gian chủ lực của `KB5` đến từ Covering Index `I2` (`16.089 ms` $arrow$ `200 ms`, giảm `15,89 s`):* Do `KB5` giữ lượt mở từ hôm trước (`ThoiGianVao <= @MocCuoi`, không có cận dưới ngày), `C2`/`C4` vẫn phải truy cập `13–14` phân vùng (`P1..P14`). Vì `MaCN` đứng đầu `I2` còn bảng phân vùng theo `ThoiGianVao`, `C4` phải seek lặp qua `13–14` phân vùng (`scan count = 13..14` so với `1` ở `C3`), khiến `C4` tăng nhẹ `+30..+32` LR (`179 ms` vs `435 ms` trên `KB5a` warm cache).
2. *Partition Elimination chính xác khi có cận dưới thời gian (`KB5b`, `CN-TVP2`):* Truy vấn 1 ngày đọc đúng *1 phân vùng (`P13`)* (`12` LR, `1 ms`); truy vấn qua biên tháng đọc đúng *2 phân vùng (`P13..P14`)* (`24` LR, `2 ms`).
3. *Khuyến nghị tối ưu thêm cho `usp_BaoCao_LapDayTheoGio`:* Khi chạy song song `DOP = 8`, `Index Seek` trong CTE `LuotLienQuan` bị lặp 8 lần (`19.808 = 8 × 2.476` LR) kèm `Table Spool` (`Worktable = 25.360` LR). Tách bảng tạm `#LuotLienQuan` hoặc thêm `OPTION (MAXDOP 1)` sẽ triệt tiêu toàn bộ `25.360` Worktable reads và giảm thêm `17.332` reads trên `CHECK_IN`.

#ssms-pair("figures/kb5_c4_part_covering.png", "figures/kb5_sp_dop8_spool.png", [C4 Tuned Partitioned + Aligned `I2` (`KB5_3_Part_CoveringIdx.sqlplan`): truy cập `14` phân vùng (`1..14`), `Actual Scans = 168` (`12 × 14`), `31.716` LR], [KB5-SP chạy song song `DOP = 8` (`C3_KB5_SP_2026-11-15.sqlplan`): `Index Seek` bị lặp `Number of Executions = 8` kèm `Table Spool` (`25.360` Worktable LR)], [Actual Execution Plan SSMS — Phân tích chuyên sâu `C4` (không cận dưới ngày) và điểm tối ưu `DOP = 8` trong `usp_BaoCao_LapDayTheoGio` (`FL-19` / `FL-27`)])

=== Phân tích phân hệ Chi nhánh & Báo cáo doanh thu (`KB6` — `FL-19` / `FL-27`)

Đối soát trên toàn bộ 12 chi nhánh xác nhận `MismatchRowCount = 0` giữa `TH_DOANH_THU_NGAY` và hóa đơn gốc (`1.945` hóa đơn hủy sau thanh toán và `636` hóa đơn hủy trước thanh toán):

#set text(size: 8.6pt)
#table(
  columns: (1.65fr, 1.5fr, 1.75fr, 1.15fr),
  align: (left, right, right, right),
  table.header([*Phạm vi báo cáo `KB6`*], [*`SUMMARY` (`TH_DOANH_THU_NGAY`)*], [*`SOURCE` (`HOA_DON` + `CTHD`)*], [*Giảm thời gian*]),
  [1 ngày, `CN01` (`2026-12-09`)], [`2` LR \| `0 ms`], [`7.588` LR \| `178 ms`], [`-178 ms`],
  [1 tháng, `CN01` (`2026-11`)], [`5` LR \| `1 ms`], [`7.588` LR \| `192 ms`], [`-191 ms`],
  [1 tháng, toàn hệ thống (12 CN)], [`29` LR \| `2 ms` (`Cost 0,038`)], [`8.944` LR \| `662 ms`], [`-660 ms`],
  [12 tháng, toàn hệ thống (12 CN)], [`55` LR \| `19 ms`], [`8.987` LR \| `2.796 ms` (`Cost 10,73`)], [`-2.777 ms` (`-2,78 s`)],
  [`EXEC usp_BaoCao_DoanhThuNgay` (`CN01`, `11/2026`)], [`9` LR \| `2 ms`], [`7.592` LR \| `415 ms`], [`-413 ms`],
)
#set text(size: 10.5pt)

#ssms-pair("figures/kb6_source_12m.png", "figures/kb6_summary_1m_all.png", [Đường `SOURCE` 12 tháng toàn chuỗi (`C3_KB6_Source_12m_All.sqlplan`): 2 nhánh scan `HOA_DON` + `CHI_TIET_HOA_DON`, 2 `Merge Join` + 2 `Hash Match`, tổng `8.987` LR (`2.796 ms`)], [Đường `SUMMARY` (`C3_KB6_Summary_1m_All_PK.sqlplan`, ca `3C` 1 tháng toàn chuỗi): `Clustered Index Seek PK_TH_DOANH_THU_NGAY`, `5` LR (`2 ms` tổng cả truy vấn); ca `3D` 12 tháng cùng dạng Seek chỉ tốn `55` LR (`19 ms`)], [Actual Execution Plan SSMS — So sánh `KB6` giữa hóa đơn gốc có dấu (`SOURCE`) và bảng tổng hợp `TH_DOANH_THU_NGAY` (`SUMMARY`)])

==== Quy trình đối soát bảo vệ không deadlock (`dbo.usp_DoiSoat_DoanhThuNgay`)

Để sửa sai lệch trên `TH_DOANH_THU_NGAY` mà không deadlock với `KB7`/`KB8` và không gây *lost update*, thủ tục chạy theo 4 bước:
1. *Phân quyền (`#50608`):* nếu có `@MaNVThucHien`, chỉ cho phép `Quản lý chi nhánh` đang làm tại đúng `@MaCN` (`NULL` dành cho Ban giám đốc / job).
2. *Khóa trước dòng đích:* khóa `TH_DOANH_THU_NGAY (Ngay, MaCN)` bằng `UPDLOCK, HOLDLOCK`. Do bảng này nằm *cuối* thứ tự khóa của `KB7`/`KB8` và đối soát không khóa `HOA_DON`, deadlock không thể xảy ra; `HOLDLOCK` đồng thời chặn chèn trùng dòng mới.
3. *Đọc nguồn RCSI một lần:* gọi `dbo.fn_FL06_NguonDoanhThuNgay` trong một câu `SELECT` duy nhất (gom theo từng hóa đơn trước khi cộng ngày để không đếm lặp `SoHoaDon`).
4. *Ghi idempotent:* chỉ `UPDATE`/`INSERT` khi lệch giá trị (`UPDATED`/`INSERTED`); chạy lại cho kết quả `NO_CHANGE` (`MismatchRowCount = 0`).

=== Phân tích phân hệ Lịch hẹn PT & Nhân sự (`KB3`, `KB4` — `FL-17`)

Thử nghiệm `FL-17` được chạy tự động qua `bench/run_FL17_benchmark.ps1` (`bench/FL17_pt_qlns_index_benchmark.sql`) trên SQL Server cục bộ (`FitLifeHub`, `160.061` dòng `LICH_HEN_PT`), gồm 1 lượt warm-up và ghi nhận lượt 2 (warm cache; do chỉ đo 1 lượt sau warm-up, sai khác vài mili-giây ở các truy vấn không chịu tác động của `I3` là nhiễu đo tự nhiên) kèm 2 tệp Actual Execution Plan xuất từ SSMS (`bench/plans/FL17_Baseline_All.sqlplan` và `bench/plans/FL17_Tuned_All.sqlplan`). Vì tải cao điểm đặt lịch PT chỉ `67` lượt/giờ (rất thấp so với `3.500` lượt/giờ của `KB1`), phân hệ tập trung đo I/O, *write penalty* (`FL-17` & lô `500` dòng ở Mục 5.5.2.8) và kiểm thử tranh chấp đồng thời (`FL-09`/`FL-10`) thay vì đường cong tải `c = 50`:

#set text(size: 8.3pt)
#table(
  columns: (2.35fr, 1.45fr, auto, auto, auto),
  align: (left, left, right, right, right),
  table.header([*Kịch bản / Phép đo*], [*Toán tử trên `LICH_HEN_PT`*], [*`LH_PT` LR*], [*Tổng LR*], [*Elapsed*]),
  [`KB3.1` kiểm trùng HLV / HV], [Seek `UX_CaHLV` / `UX_CaHV`], [`2` $arrow$ `2`], [`2` $arrow$ `2`], [`0 ms` $arrow$ `0 ms`],
  [`KB4.1` Hoa hồng tháng (`SELECT`)], [Scan `PK` $arrow$ *Covering Seek `I3`*], [`2.140` $arrow$ *`73`*], [`5.585` $arrow$ *`3.518`*], [`147` $arrow$ *`145 ms`*],
  [`KB4.1` `EXEC` \ `usp_PT_TinhHoaHongThang`], [Scan `PK` $arrow$ *Covering Seek `I3`*], [`2.140` $arrow$ *`73`*], [`5.789` $arrow$ *`3.722`*], [`168` $arrow$ *`166 ms`*],
  [`KB4.3*` Đối soát công tác (`SELECT`)], [Scan `PK` $arrow$ *Covering Seek `I3`*], [`2.140` $arrow$ *`73`*], [`2.146` $arrow$ *`79`*], [`28` $arrow$ *`15 ms`*],
  [`KB4.3*` `EXEC` \ `usp_PT_DoiSoatLichSuCongTac`], [Scan `PK` $arrow$ *Covering Seek `I3`*], [`2.140` $arrow$ *`73`*], [`2.146` $arrow$ *`79`*], [`32` $arrow$ *`21 ms`*],
  [`KB4.2` Kiểm lịch tồn đọng HLV (1 lượt)], [Clustered Scan (`155.020` dòng)], [`2.075` $arrow$ `2.075`], [`2.075` $arrow$ `2.075`], [`14` $arrow$ `35 ms`],
  [Write Penalty — `KB3.1` `INSERT` (`Đã đặt`)], [Không chạm `I3`], [`7` $arrow$ *`7`* (`+0`)], [`17` $arrow$ `17`], [`2` $arrow$ `0 ms`],
  [Write Penalty — `KB3.2` `UPDATE` $arrow$ `Hủy`], [Không chạm `I3`], [`7` $arrow$ *`7`* (`+0`)], [`7` $arrow$ `7`], [`0` $arrow$ `0 ms`],
  [Write Penalty — `PT-TVP3` `UPDATE DanhGia`], [Không chạm `I3`], [`3` $arrow$ *`3`* (`+0`)], [`3` $arrow$ `3`], [`0` $arrow$ `0 ms`],
  [Write Penalty — `KB3.2` `UPDATE` $arrow$ `Hoàn thành`], [Chèn 1 dòng vào `I3`], [`7` $arrow$ `10` (`+3`)], [`7` $arrow$ `10`], [`0` $arrow$ `0 ms`],
  [Đối chứng `PT-TVP5` — Hiệu suất HLV `CN02`], [Clustered Scan (cần `DanhGia`)], [`2.140` $arrow$ `2.140`], [`2.158` $arrow$ `2.158`], [`19` $arrow$ `29 ms`],
  [Đối chứng `KB8` — Tra theo `MaGoiDaMua`], [Clustered Scan `PK_LICH_HEN_PT`], [`2.140` $arrow$ `2.140`], [`2.140` $arrow$ `2.140`], [`25` $arrow$ `29 ms`],
)
#set text(size: 10.5pt)

==== Phân tích `I3`, chi phí ghi và truy vấn đối chứng

- *Hiệu quả trên `KB4.1` và `KB4.3*`:* Cả 4 phép đo chuyển từ `Clustered Index Scan` (`160.061` dòng, `2.140` LR) sang `Filtered Covering Index Seek` trên `I3` (`12.708` dòng, *`73` LR, `-96,6%`*, `0` Key Lookup). Với `KB4.3*`, tổng reads giảm `2.146` $arrow$ *`79`* (`-96,3%`), thời gian giảm `28` $arrow$ *`15 ms`* (`SELECT`) và `32` $arrow$ *`21 ms`* (`SP`), xác nhận `0` dòng lệch.
- *Phần I/O còn lại của `KB4.1`:* Tổng `3.722` LR còn lại nằm ở bước join sang `GOI_DA_MUA` (`1.725` LR) và `CHI_TIET_HOA_DON` (`1.718` LR). Do đó trên warm cache, `I3` chủ yếu cải thiện I/O và CPU ở nhánh đọc `LICH_HEN_PT` (`2.140` $arrow$ `73` LR; CPU nhánh đọc giảm từ `26 ms` xuống `2 ms`), còn tổng thời gian thực thi giảm nhẹ (`168` $arrow$ `166 ms`); để giảm sâu thêm thời gian tổng cần chốt bảng tổng hợp hoa hồng tháng (xem Mục 5.6.4.3).
- *Write Penalty bằng `0` trên 3 luồng ghi nóng:* `KB3.1` `INSERT` (`7` $arrow$ `7`), `KB3.2` `Hủy` (`7` $arrow$ `7`) và `PT-TVP3` `UPDATE DanhGia` (`3` $arrow$ `3`) đều tăng *`+0` LR* nhờ lọc `WHERE TrangThai = N'Đã hoàn thành'` và không `INCLUDE (DanhGia)`. Riêng `KB3.2` chuyển `Đã hoàn thành` chỉ tăng `+3` LR (`0 ms`).
- *Các truy vấn đối chứng (`KB4.2`, `PT-TVP5`, `KB8`):* Cả ba chạy rất hiếm và chỉ mất vài chục mili-giây (`KB4.2`: `2.075` LR, chênh `14` vs `35 ms` là nhiễu đo 1 lượt vì `I3` không tác động). Riêng trên `KB4.2` (`FL17_Baseline_All.sqlplan`, Stmt 15), SQL Server chọn `Clustered Index Scan` (`155.020` dòng) thay vì seek `UX_LICH_HEN_PT_CaHLV` do 3 tham số `@KB42_MaPT`, `@KB42_MaCN`, `@KB42_Moc` là biến cục bộ (không *parameter sniffing*), `UX_CaHLV` không chứa `MaCN` (phải *Key Lookup*) và `EXISTS` áp dụng mục tiêu dừng sớm (`EstRows = 1`). Vì `KB4.2` chỉ chạy `5–10` lần/tháng, nhóm chủ động không thêm chỉ mục phụ để bảo vệ tốc độ đặt lịch `KB3.1`.

==== Danh mục 6 Stored Procedures, thứ tự khóa và dải mã lỗi `520xx` (`db/02_procs_pt_qlns.sql`)

Toàn bộ 6 thủ tục phân hệ PT & Nhân sự dùng dải mã lỗi chuẩn hóa `52001–52092` (tách biệt với các phân hệ khác) và 2 `SEQUENCE` (`SEQ_LICH_HEN_PT` từ `90000000`, `SEQ_LICH_SU_CONG_TAC` từ `900000`):

#set text(size: 8.3pt)
#table(
  columns: (1.85fr, 1.4fr, 2.75fr),
  align: (left, left, left),
  table.header([*Thủ tục (`dbo.*`)*], [*Kịch bản & Dải lỗi*], [*Thứ tự khóa & Bất biến nghiệp vụ chính*]),
  [`usp_LichHenPT_DatLich`], [`KB3.1` \ (`52001–52025`)], [Khóa `NHAN_VIEN` $arrow$ `HOI_VIEN` $arrow$ `GOI_DA_MUA` $arrow$ `LICH_HEN_PT` (`UPDLOCK, HOLDLOCK`); kiểm giờ tập > giờ đặt (`#52003`), trong giờ mở cửa (`#52012`), đợt công tác (`#52022`), chặn trùng HLV (`#52023`) và hội viên (`#52024`), trừ 1 buổi & kích hoạt gói lần đầu.],
  [`usp_LichHenPT_ChuyenTrangThai`], [`KB3.2` \ (`52030–52040`)], [Đọc `MaGoiDaMua` bằng RCSI, khóa `GOI_DA_MUA` *trước* `LICH_HEN_PT` chống deadlock với `KB8`; chặn gói đã hủy (`#52035`), chặn hoàn thành sớm `< 60p` (`#52038`), hoàn 1 buổi đúng biên `2h00m00s` (giữ mốc hạn dùng), và tự chuyển gói PT sang `'Hết hạn'` khi `SoBuoiConLai = 0` và hết lịch `'Đã đặt'` (bước 6b).],
  [`usp_LichHenPT_ChuyenGiaoPT`], [`KB3.3*` \ (`52050–52059`)], [Khóa `NHAN_VIEN (@MaPTMoi)` $arrow$ `LICH_HEN_PT`; chặn trùng HLV cũ (`#52056`), sai đợt công tác (`#52057`), PT mới trùng ca (`#52058`); không trừ thêm buổi (`RB11`/`RB12`).],
  [`usp_PT_TinhHoaHongThang`], [`KB4.1` \ (`52070–52071`)], [Chỉ đọc RCSI, tận dụng `I3` (lọc hằng literal), gom `#HoaHongCN` xuất 2 tập kết quả: chi tiết `(MaPT, MaCN)` và tổng thu nhập tháng không cộng lặp `LuongCoBan` (giữ HLV `0` buổi qua `LEFT JOIN` và NV đổi chức vụ có buổi dạy — `RB24`).],
  [`usp_PT_DoiSoatLichSuCongTac`], [`KB4.3*` \ (`52075–52076`)], [Chỉ đọc RCSI, tận dụng `I3`, đối chiếu `LICH_HEN_PT.MaCN` với đợt công tác `[TuLuc, DenLuc)` trên `LICH_SU_CONG_TAC`; kỳ vọng trả về `0` dòng lệch.],
  [`usp_NhanVien_DieuChuyenChiNhanh`], [`KB4.2` \ (`52080–52092`)], [Khóa `NHAN_VIEN` $arrow$ `LICH_SU_CONG_TAC` $arrow$ `CHI_NHANH`; chặn HLV còn lịch `Đã đặt` tại CN cũ (`#52086`), chặn chồng khoảng (`#52087`, `#52090`), đóng đợt cũ/mở đợt mới, cập nhật `ChiNhanhHienTai` và tự gỡ `CHI_NHANH.MaNVQuanLy = NULL`.],
)
#set text(size: 10.5pt)

==== Hạn chế và đánh đổi kỹ thuật phân hệ PT & Nhân sự

- *Yêu cầu bắt buộc của Filtered Index:* Mọi kết nối ứng dụng và script cập nhật `LICH_HEN_PT` / `LICH_SU_CONG_TAC` bắt buộc bật đủ 7 tùy chọn `SET` chuẩn (tránh lỗi `1934`), và các câu truy vấn đọc `KB4.1`/`KB4.3*` phải giữ hằng literal `TrangThai = N'Đã hoàn thành'` để Optimizer khớp `I3`.
- *Phân vùng & chi phí join của `KB4.1`:* Toàn bảng `LICH_HEN_PT` chỉ `16,72 MB` nên giữ nguyên khối; nếu chuỗi vận hành nhiều năm ở quy mô hàng triệu buổi PT, có thể cân nhắc lưu trữ lịch sử theo năm hoặc chốt bảng hoa hồng tháng kèm thủ tục đối soát `KB4.3*` để cắt thêm phần đọc `GOI_DA_MUA` và `CHI_TIET_HOA_DON`.

=== Phân tích phân hệ Bán lẻ, Hóa đơn & Điểm thưởng (`KB7`, `KB8`, `KB9`, `BL-TV1..6`)

#set text(size: 8.4pt)
#table(
  columns: (2.0fr, 1.35fr, 1.35fr, 1.25fr),
  align: (left, right, right, right),
  table.header([*Ca kiểm thử (Warm cache, trung vị 5 lượt)*], [*Baseline (`C0`)*], [*Tuned (`C2`: `I4`–`I6` + sửa `KB8`)*], [*Giảm thực tế*]),
  [`KB7a` Thanh toán HĐ có SP + gói], [`26,52 ms` \| `2.406` LR], [*`5,42 ms`* \| *`201`* LR], [`-21,10 ms`],
  [`KB7b` Thanh toán HĐ dùng 5 điểm], [`28,16 ms` \| `2.392` LR], [*`3,40 ms`* \| *`182`* LR], [`-24,76 ms`],
  [`KB7c` Thanh toán khách vãng lai], [`28,14 ms` \| `2.299` LR], [*`2,08 ms`* \| *`62`* LR], [`-26,06 ms`],
  [`KB7d` Gọi lặp HĐ đã thanh toán], [`26,32 ms` \| `2.225` LR], [*`0,415 ms`* \| *`12`* LR], [`-25,91 ms`],
  [`KB8a` Hủy HĐ có gói chưa dùng], [`1.589 ms` \| `66.821` LR], [*`85,27 ms`* \| *`4.922`* LR], [`-1.503,7 ms` (`-1,50 s`)],
  [`KB8b` Hủy HĐ chỉ có sản phẩm], [`28,44 ms` \| `2.296` LR], [*`3,24 ms`* \| *`94`* LR], [`-25,20 ms`],
  [`KB9` Xét hạng hằng đêm (80k HV, 16 lô)], [`484 ms` \| `329.193` LR], [`544 ms` \| `327.756` LR], [0,5 s (tối ưu sẵn)],
  [`BL-TV1` Tìm hội viên theo SĐT], [`13,03 ms` \| `1.750` LR], [*`0,061 ms`* \| *`6`* LR], [`-12,97 ms`],
  [`BL-TV5` 20 giao dịch điểm gần nhất], [`25,79 ms` \| `2.218` LR], [*`0,082 ms`* \| *`6`* LR], [`-25,71 ms`],
)
#set text(size: 10.5pt)

- *Đo cache lạnh (`CHECKPOINT; DBCC DROPCLEANBUFFERS`, 3 lượt độc lập):* `BL-TV1`: `24,8–29,0 ms` (`1.736` read-ahead) $arrow$ *`0–4,1 ms`* (`6` physical, `0` read-ahead); `BL-TV5`: `41,4–50,1 ms` (`2.206` read-ahead) $arrow$ *`4,2–8,4 ms`* (`6` physical); `KB8_DIEM`: `93,0–130,4 ms` (`2.206` read-ahead) $arrow$ *`0–4,1 ms`* (`3` physical).
- *Chi phí ghi (`D0` $arrow$ `D1`):* Bộ 3 chỉ mục bán lẻ (`I4`–`I6`) chiếm `23,20 MB` (tạo mất `397 ms`); `INSERT` 1 bút toán `LICH_SU_DIEM` tăng `+0,06 ms` (`+8` LR khi commit); `UPDATE HOI_VIEN` điểm/hạng tăng `+0` LR; `INSERT` 1 hội viên mới tăng `+8` LR.

==== Giải pháp cho vấn đề 4 của đề: chi phí tính lại hạng hội viên

Đề nêu hiện trạng mỗi lần thanh toán đều cộng lại hóa đơn 12 tháng để xét hạng và tính điểm, làm chậm thao tác in hóa đơn. Phân hệ tách việc này thành hai phần:

- *Lúc thanh toán (`KB7`):* `HOI_VIEN` lưu sẵn `ChiTieu12Thang`, `HangHoiVien` và `DiemHienCo`. Thủ tục chỉ cộng thêm giá trị hóa đơn vừa trả rồi so với ngưỡng `20` và `50` triệu đồng để nâng hạng.
- *Ban đêm (`KB9`):* tổng 12 tháng thay đổi theo ngày dù hội viên không mua thêm, vì hóa đơn cũ rơi khỏi cửa sổ. Việc tính lại và hạ hạng được dồn vào một lần chạy lúc 02:00, đọc từ `TH_CHI_TIEU_NGAY` thay vì hóa đơn gốc.

#set text(size: 8.6pt)
#table(
  columns: (2.3fr, 1.25fr, 1.25fr, 1.9fr),
  align: (left, right, right, left),
  table.header([*Cách lấy chi tiêu 12 tháng của một hội viên*], [*Logical reads*], [*Thời gian*], [*Ghi chú*]),
  [Cộng lại từ `HOA_DON`, Baseline], [`2.732`], [`28,0 ms`], [Quét toàn bộ `163.872` hóa đơn],
  [Cộng lại từ `HOA_DON`, Tuned (có `I1`)], [`12`], [`0,04 ms`], [Hội viên trong phép đo có 3 hóa đơn; số trang đọc tăng theo số hóa đơn],
  [*Đọc cột lưu sẵn `ChiTieu12Thang`*], [*`3`*], [—], [Dòng `HOI_VIEN` này `KB7` vẫn phải đọc để khóa, nên không tốn thêm lượt đọc],
)
#set text(size: 10.5pt)

Số liệu đo ngày 28/12/2026 trên bộ `benchmark`, thời gian là trung bình 100 lần gọi. Chỉ mục `I1` cũng làm phép cộng lại nhanh lên, nhưng cách lưu sẵn vẫn được chọn vì chi phí không phụ thuộc số hóa đơn của hội viên, và cùng một giá trị phục vụ cả thanh toán, tra cứu lẫn báo cáo hạng. Đổi lại, dữ liệu lưu sẵn có thể lệch với hóa đơn gốc, nên phân hệ có thêm `usp_DoiSoatHangTuHoaDon` để đối soát.

==== Thanh toán nguyên tử và chống xử lý lặp (`KB7`)

`usp_ThanhToanHoaDon` chạy trong một giao dịch với `XACT_ABORT ON`; một bước lỗi thì toàn bộ được hoàn tác. Các bước chính:

+ Xin khóa ứng dụng `FitLife_XetHangHangDem` ở chế độ *Shared*, chờ tối đa 5 giây (`#51011`). Các quầy không chặn nhau, nhưng không quầy nào thanh toán xen vào lúc `KB9` đang chạy.
+ Khóa dòng `HOA_DON` bằng `UPDLOCK, HOLDLOCK` rồi đọc trạng thái. Hóa đơn đã thanh toán thì trả kết quả cũ và dừng.
+ Khóa dòng `HOI_VIEN`, kiểm tra trạng thái hội viên và số điểm dùng. Nhờ khóa này, hai quầy không thể cùng tiêu một số điểm.
+ Tính ưu đãi hạng, phân bổ tiền giảm do điểm vào từng dòng và ghi `GiamGiaDong`.
+ Trừ tồn bằng một câu `UPDATE ... WHERE SoLuongTon >= @SL` theo thứ tự `MaSP` tăng dần. Kiểm tra và trừ nằm trong cùng một câu lệnh nên tồn không thể âm.
+ Cấp gói, ghi bút toán điểm, cập nhật hội viên, cộng `TH_CHI_TIEU_NGAY`, sau đó mới tới `TH_DOANH_THU_NGAY` và chốt hóa đơn. Dòng doanh thu `(Ngay, MaCN)` bị mọi quầy của chi nhánh cùng ghi, nên được đặt gần cuối để giữ khóa ngắn nhất.

==== Tách riêng tác động của chỉ mục và của việc sửa câu lệnh (`KB8`)

#set text(size: 8.6pt)
#table(
  columns: (1.9fr, 1.35fr, 1.35fr, 1.35fr, 1.35fr),
  align: (left, right, right, right, right),
  table.header([*`KB8a`: hủy hóa đơn có gói chưa dùng*], [*Baseline*], [*Chỉ thêm `I4`–`I6`*], [*Thêm index và sửa câu lệnh*], [*Thêm index trên `CHECK_IN`, `LICH_HEN_PT`*]),
  [Thời gian cả thủ tục], [`1.589 ms`], [`1.649 ms`], [*`85,27 ms`*], [`2,08 ms`],
  [Logical reads cả thủ tục], [`66.821`], [`64.597`], [*`4.922`*], [`105`],
  [Trong đó `CHECK_IN`], [`60.217`], [`60.217`], [*`546`*], [`3`],
  [Trong đó `LICH_SU_DIEM`], [`2.222`], [`16`], [*`15`*], [`15`],
)
#set text(size: 10.5pt)

- Chỉ thêm chỉ mục không làm `KB8a` nhanh hơn, vì gần như toàn bộ thời gian nằm ở bước quét `6,42` triệu dòng `CHECK_IN`. Phần cải thiện đến từ điều kiện `c.ThoiGianVao >= @KichHoatSomNhat`: gói chỉ có lượt vào kể từ lúc kích hoạt, nên SQL Server tìm thẳng tới mốc đó trên clustered index theo `ThoiGianVao`. Số `546` đo ở bản sửa đầu, lấy mốc là ngày thanh toán; bản cuối lấy mốc kích hoạt để không sót lượt vào nào, đọc `547` trang nếu gói đã kích hoạt và `0` trang nếu chưa.
- Cột cuối nhanh nhất nhưng không được chọn. Chỉ mục `CHECK_IN (MaGoiDaMua)` nặng `199,39 MB` và phải cập nhật ở mỗi lượt quét thẻ, trong khi `KB8` chỉ chạy khoảng `15` lần mỗi ngày.
- `KB8` vẫn cần được tối ưu dù ít chạy, vì trong lúc xử lý nó giữ khóa trên hóa đơn, hội viên và các gói. Giao dịch kéo dài `1,6` giây thì thanh toán hoặc check-in cần đúng những dòng đó phải chờ theo.

#ssms-pair("figures/plan_kb8_truoc.png", "figures/plan_kb8_sau.png", [Trước khi sửa: Clustered Index Scan trên `CHECK_IN`, đọc `6.423.103` dòng, `60.217` logical reads], [Sau khi thêm điều kiện thời gian: Clustered Index Seek, đọc `57.892` dòng, `546` logical reads], [Execution plan trên SSMS của câu kiểm tra lượt check-in trong `KB8`. Ảnh (b) là bản sửa đầu, lấy mốc ngày thanh toán; bản cuối dùng `@KichHoatSomNhat`, cũng tìm theo khoảng thời gian và đọc `547` trang])

==== Xét hạng hằng đêm (`KB9`)

- `usp_XetHangHangDem` cộng chi tiêu trong khoảng `(D − 12 tháng, D]` vào bảng tạm, rồi cập nhật `HOI_VIEN` theo lô `5.000` người, mỗi lô một giao dịch. Chỉ những dòng có chi tiêu hoặc hạng thay đổi mới bị ghi.
- Cả lần chạy cho `80.000` hội viên mất khoảng `0,5` giây (`484`–`586 ms` ở các cấu hình), không chỉ mục nào giúp nhanh hơn. Khoảng `320.000` trong `329.193` logical reads nằm ở bảng tạm.
- Thủ tục giữ khóa ứng dụng ở chế độ *Exclusive* suốt lần chạy, nên phải chờ các giao dịch bán lẻ đang mở kết thúc. Chạy lại cùng ngày cho cùng kết quả (ca `X02`), vì mỗi lần đều cộng lại từ bảng tổng hợp chứ không cộng dồn.
- *Lịch chạy tự động (`db/06_jobs_banle.sql`):* SQL Server Agent job `FitLife_KB9_XetHang_<tên CSDL>` chạy lúc `02:00` mỗi ngày (ngoài giờ mở cửa) gồm 2 bước nối tiếp: Bước 1 gọi `usp_XetHangHangDem`, Bước 2 gọi `usp_CapNhatGoiHetHan` (quét lô `2.000` dòng/giao dịch chuyển gói `GOI_DA_MUA` quá hạn sang `'Hết hạn'`). Nếu một bước lỗi (ví dụ không xin được khóa ứng dụng), job thử lại tối đa `3` lần, mỗi lần cách `5` phút. Script cài đặt xóa job cùng tên trước khi tạo nên chạy lại nhiều lần được.

*So sánh nguồn dữ liệu của `KB9`.* Bước cộng chi tiêu 12 tháng có thể đọc từ bảng tổng hợp `TH_CHI_TIEU_NGAY` hoặc cộng lại từ hóa đơn gốc. Hai câu dưới đây làm cùng một việc và cho cùng kết quả: `79.999` hội viên có chi tiêu, tổng `1.287.105.864.500` đ.

#set text(size: 8.6pt)
#table(
  columns: (1.7fr, 1.7fr, 1.7fr),
  align: (left, right, right),
  table.header([*Chỉ tiêu (`D = 2026-12-12`, warm cache)*], [*Cộng từ `HOA_DON`*], [*Cộng từ `TH_CHI_TIEU_NGAY`*]),
  [Thời gian, trung vị 5 lượt (khoảng)], [`143 ms` (`123`–`255`)], [*`60 ms`* (`57`–`117`)],
  [Logical reads], [`2.731`], [*`904`*],
  [Số dòng đọc], [`163.872`], [`159.964`],
  [Toán tử đọc bảng], [Clustered Index Scan], [Clustered Index Scan],
  [Toán tử gom nhóm theo `MaHV`], [Hash Match (Aggregate)], [*Stream Aggregate*],
)
#set text(size: 10.5pt)

#ssms-pair("figures/plan_kb9_hoadon.png", "figures/plan_kb9_tonghop.png", [Cộng từ `HOA_DON`: gom nhóm bằng Hash Match, `2.731` logical reads], [Cộng từ `TH_CHI_TIEU_NGAY`: gom nhóm bằng Stream Aggregate, `904` logical reads], [Execution plan trên SSMS của bước cộng chi tiêu 12 tháng trong `KB9`])

- Đo ngày 29/12/2026, hai câu chạy xen kẽ. Bảng tổng hợp giúp giảm khoảng `83 ms` và `1.827` trang đọc.
- Cả hai đều quét toàn bảng với số dòng gần bằng nhau, nên lợi ích không đến từ việc đọc ít dòng hơn. Dòng của `TH_CHI_TIEU_NGAY` ngắn hơn nên chiếm ít trang hơn, và khóa chính `(MaHV, Ngay)` đã sắp sẵn theo hội viên nên không cần bảng băm.
- So sánh này chỉ tính bước cộng. Cả thủ tục vẫn mất khoảng `0,5` giây vì phần lớn thời gian dùng để đối chiếu và ghi hạng. Nhóm giữ hóa đơn gốc làm nguồn đối chứng trong `usp_DoiSoatHangTuHoaDon`.

==== Kiểm thử đồng thời của phân hệ Bán lẻ

Mỗi ca dùng hai phiên `sqlcmd` chạy song song trên `FitLifeHubPartitioned` (bộ `benchmark`, ngày 28/12/2026). Phiên A cố ý giữ giao dịch bằng `WAITFOR DELAY`, nên thời gian chờ dưới đây chỉ chứng minh phiên B có bị chặn, không phải số đo hiệu năng.

#set text(size: 8.6pt)
#table(
  columns: (1.75fr, 1.75fr, 2.5fr, 0.6fr),
  align: (left, left, left, center),
  table.header([*Tình huống*], [*Cách chạy (`tests/banle/`)*], [*Kết quả quan sát*], [*Đạt*]),
  [Hai quầy cùng thanh toán một hóa đơn], [`race_FL03_phien_A.sql` \ `race_FL03_phien_B.sql`], [Phiên B chờ `8.225 ms`, rồi nhận lại kết quả cũ (`RETURN 1`). Hóa đơn có đúng `1` bút toán tích điểm và `1` gói được cấp.], [*PASS*],
  [Hai quầy tranh món hàng cuối cùng], [`race_ton_kho_phien_A.sql` \ `race_ton_kho_phien_B.sql`], [Phiên B chờ `4.001 ms`, rồi bị từ chối với `#51008`. Tồn kho bằng `0`, không âm; hóa đơn của phiên B vẫn chờ thanh toán.], [*PASS*],
  [Xét hạng chạy khi quầy đang thanh toán], [`race_FL12_phien_A.sql` \ `race_FL12_phien_B.sql`], [`KB9` chờ giao dịch thanh toán xong mới chạy, tổng cộng `8.735 ms`, không lỗi.], [*PASS*],
  [Hủy hóa đơn khi HLV đang chốt buổi tập], [`FL-10`, phối hợp với phân hệ PT], [Hai thứ tự đều chỉ một bên thành công, không deadlock (xem bảng ở mục kế tiếp).], [*PASS*],
)
#set text(size: 10.5pt)

==== Hạn chế

- `KB8a` còn `85 ms`, phần lớn do quét `LICH_HEN_PT` (`4.280` logical reads). Nhóm chấp nhận mức này để không thêm chi phí ghi cho luồng đặt lịch PT.
- Khi `KB9` chạy, quầy thanh toán phải chờ. Lịch 02:00 nằm ngoài giờ mở cửa và mỗi lần chạy khoảng `0,5` giây nên ảnh hưởng không đáng kể.
- Dòng doanh thu ngày của mỗi chi nhánh vẫn là điểm ghi chung. Với cao điểm `200` hóa đơn mỗi giờ trên toàn chuỗi, nhóm chưa thấy cần tách nhỏ dòng này.

=== Tổng hợp kết quả kiểm thử chức năng và đồng thời (`FL-08` – `FL-14`)

#set text(size: 8.6pt)
#table(
  columns: (0.95fr, 1.85fr, 2.55fr, 0.85fr),
  align: (left, left, left, center),
  table.header([*Bộ test*], [*Kịch bản kiểm chứng*], [*Kết quả thực tế quan sát được*], [*Trạng thái*]),
  [`FL-08`], [Check-in biên & tranh chấp 2 chi nhánh (`CN01` vs `CN02`)], [Tự kích hoạt gói `GYM12`, chặn hội viên khóa (`#53002`), chặn ngoài giờ mở cửa (`#53006`), chặn Spa sai chi nhánh (`#53008`), đóng lượt qua đêm (`#53020` nếu lặp); 2 cổng quét cùng 1 hội viên cùng lúc: đúng 1 cổng thành công, cổng còn lại bị chặn (`#53007`/`#2601`).], [*PASS*],
  [`FL-09`], [Đặt lịch PT tranh chấp 3 phiên (`Case A/B/C`)], [Case A (2 HV tranh 1 HLV): Phiên 2 chờ `4.020 ms` $arrow$ `#52023`, gói thua giữ nguyên `10` buổi. Case B (1 HV đặt 2 HLV cùng giờ): Phiên 2 chờ `3.962 ms` $arrow$ `#52024`. Case C (3 `INSERT` song song): lỗi `2601` từ `UX_CaHLV` và `UX_CaHoiVien`. Hủy & đặt lại: `4/4` PASS.], [*PASS*],
  [`FL-10`], [Tranh chấp chéo `KB3.2` (hoàn thành PT) vs `KB8` (hủy hóa đơn)], [Order 1 (`KB3.2` trước) $arrow$ `KB8` chờ `3.965 ms`, bị chặn `#51026`, `Deadlock = NO`. Order 2 (`KB8` trước) $arrow$ `KB3.2` chờ `3.974 ms`, bị chặn `#52035`, `Deadlock = NO`. Đối soát điểm/chi tiêu/doanh thu/buổi: `6/6` PASS (`0` sai lệch).], [*PASS*],
  [`FL-14`], [Bộ fixture tái lập phân hệ PT & QLNS (22 ca)], [`22/22` ca SQL (`A1–A7`, `B1–B6`, `C1–C9`) đạt tuyệt đối; chạy 2 lần liên tiếp sau reset cho bảng hoa hồng trùng khớp từng đồng (`NV89001 = 10.600.000`, `NV89004 = 9.000.000`, `NV89005 = 8.300.000`).], [*PASS*],
  [`FL-03`/`04`/`12`], [Bán lẻ, hủy hóa đơn 7 ngày & xét hạng hằng đêm], [`test_FL03_thanh_toan.sql`: *`19/19`* PASS; `test_FL04_huy_hoa_don.sql`: *`20/20`* PASS (gồm `K16` chặn hủy khi check-in ghi trước giờ TT); `test_FL12_xet_hang.sql`: *`8/8`* PASS.], [*PASS*],
)
#set text(size: 8.5pt)
*Ghi chú:* Trong `FL-09` và `FL-10`, phiên giữ khóa cố ý chèn `WAITFOR DELAY '00:00:04'`, nên thời gian chờ `~4.000 ms` ở phiên đối ứng chỉ nhằm chứng minh cơ chế chặn tranh chấp và chống deadlock, không phải độ trễ hiệu năng của thủ tục.
#set text(size: 10.5pt)
