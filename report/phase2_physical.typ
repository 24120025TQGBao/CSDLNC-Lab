// ============================================================================
// CHƯƠNG 5: THIẾT KẾ MỨC VẬT LÝ (GIAI ĐOẠN 2)
// Giữ thống nhất khổ giấy A4 dọc như Báo cáo Giai đoạn 1; đối chiếu cấu trúc
// minh họa Kế hoạch thực thi Trước/Sau tham khảo từ báo cáo mẫu CSDLNC.
// ============================================================================

#let qcard(code, title, kind, freq-str, proc-str, body) = block(
  width: 100%,
  stroke: 0.6pt + luma(160),
  radius: 3pt,
  inset: 7pt,
  below: 0.8em,
  breakable: true,
)[
  #block(fill: luma(236), inset: 5pt, width: 100%, radius: 2pt, below: 5pt)[
    *#code — #title* \
    #text(size: 8.8pt)[*Loại:* #kind #h(0.8em) | #h(0.8em) *Tần suất:* #freq-str #h(0.8em) | #h(0.8em) *Thủ tục:* #raw(proc-str)]
  ]
  #body
]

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

= Thiết kế mức vật lý

Chương này trình bày đầy đủ quá trình chuyển đổi từ lược đồ luận lý 18 quan hệ (Chương 4) sang thiết kế mức vật lý trên *Microsoft SQL Server 2022 Developer*, bám sát đủ các hạng mục yêu cầu của Giai đoạn 2: (1) môi trường, bộ dữ liệu chuẩn và tối ưu lược đồ vật lý; (2) xác định kịch bản gồm cả đọc và ghi dữ liệu; (3) ma trận tham chiếu truy vấn – quan hệ và nhận xét; (4) mẫu phân tích truy vấn và nhận xét; (5) đề xuất giải pháp và cài đặt *Index* và *Partition* kèm đối chiếu Kế hoạch thực thi (*Actual Execution Plan*) trước – sau trên từng kịch bản; và (6) phân tích kết quả đo hiệu năng cùng kiểm thử đồng thời.

== Môi trường cài đặt, quy mô dữ liệu và tối ưu lược đồ vật lý

=== Môi trường thử nghiệm và cơ chế điều khiển đồng thời

Toàn bộ lược đồ, thủ tục, kiểm thử đồng thời và đo hiệu năng được thực thi trên *SQL Server 2022 Developer Edition* (`16.0`, Docker container `fitlife-sql` và SQL Server cục bộ cho nhánh `FL-17`), với cấu hình chuẩn hóa:

- *Collation:* `Vietnamese_100_CI_AS`, mức tương thích `160`.
- *Cô lập giao dịch:* bật `READ_COMMITTED_SNAPSHOT ON` (`RCSI`) trên cả hai cơ sở dữ liệu đối chứng (`FitLifeHub` không phân vùng và `FitLifeHubPartitioned` có phân vùng tháng trên `CHECK_IN`). Các lượt đọc thông thường chạy dưới phiên bản dòng (không chặn ghi), còn các bước đọc để quyết định ghi lấy khóa tường minh (`UPDLOCK, HOLDLOCK`) và xác thực lại sau khi giữ khóa.
- *Thứ tự khóa cập nhật dùng chung chống deadlock* (`docs/demo-contract.md`):
  `NHAN_VIEN` $arrow$ `HOA_DON` $arrow$ `HOI_VIEN` $arrow$ `TON_KHO` $arrow$ `GOI_DA_MUA` $arrow$ `CHECK_IN` $arrow$ `LICH_HEN_PT` $arrow$ `LICH_SU_DIEM` $arrow$ `TH_CHI_TIEU_NGAY` $arrow$ `TH_DOANH_THU_NGAY`.
  Mọi thủ tục tuân thủ cùng thứ tự (bỏ qua bảng không dùng), khóa nhiều dòng theo khóa chính tăng dần (riêng `TON_KHO` theo `(MaCN, MaSP)`). Tác vụ xét hạng hằng đêm `KB9` dùng khóa ứng dụng `sp_getapplock` (`FitLife_XetHangHangDem`) phối hợp với luồng bán lẻ.

=== Quy mô dữ liệu benchmark tất định (`seed = 262701`)

Bộ sinh Python (`data-gen/generate.py`, cấu hình `data-gen/volume.json`) phát sinh dữ liệu tất định cho kỳ lịch sử 12 tháng (`12/12/2025` – `11/12/2026`, mốc chốt `2026-12-12 00:00`, lịch PT tương lai đến `25/12/2026`), nạp qua `BULK INSERT` với đầy đủ `FK`/`CHECK` và được kiểm chứng toàn vẹn bởi `data-gen/verify.sql` (*Seed verification passed*):

#table(
  columns: (1.5fr, auto, 1.9fr, 2.2fr),
  align: (left, right, left, left),
  table.header([*Quan hệ*], [*Số dòng*], [*Clustered Key (Baseline)*], [*Vai trò & nhận xét quy mô*]),
  [`CHECK_IN`], [6.423.103], [`CX (ThoiGianVao, MaCheckIn)`], [Bảng lớn nhất (`470,45 MB`), ghi nóng (`20.000` lượt/ngày), phân vùng tháng.],
  [`CHI_TIET_HOA_DON`], [226.690], [`PK (MaHD, MaDong)`], [Dòng chi tiết sản phẩm/gói theo hóa đơn.],
  [`LICH_SU_DIEM`], [174.086], [`PK (MaGD)` + `UQ (MaYeuCau)`], [Sổ cái biến động điểm, đọc nhiều theo `MaHD` và `MaHV`.],
  [`HOA_DON`], [163.872], [`PK (MaHD)`], [Hóa đơn chờ, đã thanh toán và đã hủy (`1.945` hủy sau TT).],
  [`LICH_HEN_PT`], [160.061], [`PK (MaLichHen)`], [Lịch tập 1-1 gồm lịch sử 12 tháng + 14 ngày tương lai.],
  [`TH_CHI_TIEU_NGAY`], [159.964], [`PK (MaHV, Ngay)`], [Tổng hợp chi tiêu hợp lệ phục vụ `KB9` (Stream Aggregate).],
  [`GOI_DA_MUA`], [141.369], [`PK (MaGoiDaMua)` + `UQ (MaHD, MaDong)`], [Ghi nóng nhất về số kịch bản ghi (5 kịch bản).],
  [`HOI_VIEN`], [80.000], [`PK (MaHV)` + `UX (CCCD)`], [Hồ sơ dùng chung 12 chi nhánh, lưu sẵn điểm/hạng/chi tiêu.],
  [`TH_DOANH_THU_NGAY`], [4.380], [`PK (Ngay, MaCN)`], [12 CN $times$ 365 ngày (`0,24 MB`), phục vụ `KB6`.],
  [9 bảng danh mục khác], [5 – 148], [`PK` tự nhiên / khóa ghép], [`LICH_SU_CONG_TAC` (148), `NHAN_VIEN` (135), `TON_KHO` (72), `CHI_NHANH_DICH_VU` (60), `CONG_QUET` (48), `CHI_NHANH` (12), `GOI_DICH_VU` (8), `SAN_PHAM` (6), `DICH_VU` (5).],
)

=== Tối ưu kiểu dữ liệu và khóa ở mức vật lý (`db/01_schema.sql`)

Trước khi cài đặt chỉ mục và phân vùng, nhóm tinh gọn kiểu dữ liệu trong `db/01_schema.sql` (`docs/db/schema-changes.md`) nhằm thu nhỏ khóa gom cụm (*clustered key* — được sao chép vào mọi trang lá của tất cả nonclustered index) và loại bỏ chi phí cột độ dài biến thiên (*variable-length offset*):

- *Chuyển khóa chính/ngoại từ `VARCHAR(20)` sang `CHAR(n)` cố định:* `MaCheckIn`, `MaHD`, `MaGoiDaMua`, `MaLichHen`, `MaHV`, `MaGD` dùng `CHAR(10)`; `MaDot` dùng `CHAR(8)`; `MaNV`, `MaSP` dùng `CHAR(7)`; `MaThietBi` dùng `CHAR(6)`; `MaCN` dùng `CHAR(4)`. Riêng `CHECK_IN` có đủ 7 cột cố định (`0` cột biến thiên), khóa gom cụm `(ThoiGianVao, MaCheckIn)` rút gọn còn đúng *16 byte cố định* và payload mỗi dòng còn *52 byte cố định*.
- *Tinh gọn cột tiền tệ và số nguyên miền hẹp:* đơn giá, giảm giá dòng và lương cơ bản đổi từ `DECIMAL(19,2)` (9B) sang `INT` (4B); tổng tiền/chi tiêu/doanh thu dùng `DECIMAL(12,2)`; `ThoiHanThang` và `DanhGia` dùng `TINYINT` (1B); `SoBuoi`, `SoBuoiConLai`, `MaDong`, `SoLuong`, `SucChua` dùng `SMALLINT` (2B).
- *Cứng hóa ràng buộc DDL:* bổ sung `CK_NHAN_VIEN_ChiNhanhHienTai` cưỡng chế nhân viên đang làm phải có chi nhánh hiện tại và nhân viên nghỉ việc có `ChiNhanhHienTai IS NULL`.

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

Trong 15 nhóm kịch bản/truy vấn trọng điểm trên, có *5 nhóm chỉ đọc (`R`)* và *10 nhóm đọc – ghi (`R, I, U, D`)*, bảo đảm bài toán tối ưu vật lý phải cân bằng chặt chẽ giữa tốc độ truy vấn đọc và chi phí bảo trì chỉ mục khi ghi (*write penalty*).

== Ma trận tham chiếu truy vấn – quan hệ và nhận xét

Để giữ đồng nhất toàn bộ tài liệu theo khổ giấy *A4 dọc* như Báo cáo Giai đoạn 1, Ma trận tham chiếu Truy vấn – Quan hệ (18 quan hệ $times$ 12 nhóm kịch bản) được bố trí theo hàng là 18 quan hệ (nhóm theo quy mô dữ liệu) và cột là 12 kịch bản chính kèm cột tổng hợp Đọc/Ghi và giải pháp vật lý tương ứng:

#let mhead(txt) = table.cell(fill: luma(228), align: center)[*#txt*]
#let mcell(txt) = {
  if txt == "" { [] }
  else if txt.contains("I") or txt.contains("U") or txt.contains("D") {
    table.cell(fill: rgb("#FEF3C7"), align: center)[*#txt*]
  } else {
    table.cell(fill: rgb("#DBEAFE"), align: center)[#txt]
  }
}

#set text(size: 7.2pt)
#table(
  columns: (1.75fr, ..range(12).map(_ => 0.56fr), 0.52fr, 0.95fr),
  align: center,
  inset: 2.3pt,
  table.header(
    mhead("Quan hệ (Dòng)"),
    mhead("KB1"), mhead("KB2"), mhead("KB3.1"), mhead("KB3.2"), mhead("KB4.1"), mhead("KB4.2"),
    mhead("KB5"), mhead("KB6"), mhead("KB7"), mhead("KB8"), mhead("KB9"), mhead("CN\nTVP"),
    mhead("R/W"), mhead("Tối ưu vật lý"),
  ),
  table.cell(colspan: 15, fill: luma(240), align: left)[*Nhóm 1: 6 bảng giao dịch lớn ($>= 140.000$ dòng) — Trọng tâm tối ưu Index & Partition*],
  align(left)[`CHECK_IN` (6,42M)], mcell("R,I"), mcell("R,U"), mcell(""), mcell(""), mcell(""), mcell(""), mcell("R"), mcell(""), mcell(""), mcell("R"), mcell(""), mcell("R"), [5/2], [Part, `UX`, `I2`],
  align(left)[`CHI_TIET_HOA_DON` (227k)], mcell(""), mcell(""), mcell(""), mcell(""), mcell("R"), mcell(""), mcell(""), mcell("R"), mcell("R,U"), mcell("R"), mcell("R"), mcell(""), [5/1], [`PK (MaHD)`],
  align(left)[`LICH_SU_DIEM` (174k)], mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell("R,I"), mcell("R,I"), mcell(""), mcell(""), [2/2], [`UQ`, `I4`, `I5`],
  align(left)[`HOA_DON` (164k)], mcell("R"), mcell(""), mcell("R"), mcell(""), mcell(""), mcell(""), mcell(""), mcell("R"), mcell("R,U"), mcell("R,U"), mcell("R"), mcell(""), [6/2], [`PK`, `I1`],
  align(left)[`LICH_HEN_PT` (160k)], mcell(""), mcell(""), mcell("R,I"), mcell("R,U"), mcell("R"), mcell("R"), mcell(""), mcell(""), mcell(""), mcell("R,U"), mcell(""), mcell("R"), [6 / *3*], [`2×UX`, `I3`],
  align(left)[`GOI_DA_MUA` (141k)], mcell("R,U"), mcell(""), mcell("R,U"), mcell("R,U"), mcell("R"), mcell(""), mcell(""), mcell(""), mcell("I"), mcell("R,U"), mcell(""), mcell("R"), [6 / *5*], [`PK`, `UQ`],
  table.cell(colspan: 15, fill: rgb("#DCFCE7"), align: left)[*Nhóm 2: 2 bảng tổng hợp hạ chuẩn*],
  align(left)[`TH_CHI_TIEU_NGAY` (160k)], mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell("I,U"), mcell("U"), mcell("R"), mcell(""), [1/2], [`PK (MaHV,Ng)`],
  align(left)[`TH_DOANH_THU_NGAY` (4,4k)], mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell("R,I,U"), mcell("I,U"), mcell("I,U"), mcell(""), mcell(""), [1 / *3*], [`PK (Ng,MaCN)`],
  table.cell(colspan: 15, fill: luma(240), align: left)[*Nhóm 3: 10 bảng hồ sơ & danh mục cấu hình (`HOI_VIEN` 80k; 9 bảng nhỏ 5–148 dòng)*],
  align(left)[`HOI_VIEN` (80k)], mcell("R"), mcell(""), mcell("R"), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell("R,U"), mcell("R,U"), mcell("R,U"), mcell(""), [5 / *3*], [`PK`, `UX`, `I6`],
  align(left)[`LICH_SU_CONG_TAC` (148)], mcell(""), mcell(""), mcell("R"), mcell(""), mcell(""), mcell("R,I,U"), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), [2/1], [`UQ`, `UX`],
  align(left)[`NHAN_VIEN` (135)], mcell(""), mcell(""), mcell("R"), mcell(""), mcell("R"), mcell("R,U"), mcell(""), mcell("R"), mcell(""), mcell(""), mcell(""), mcell(""), [4/1], [`PK`],
  align(left)[`TON_KHO` (72)], mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell("U"), mcell("U"), mcell(""), mcell("I"), [0 / *3*], [`PK` (Lock)],
  align(left)[`CHI_NHANH_DICH_VU` (60)], mcell(""), mcell(""), mcell("R"), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell("R"), mcell(""), mcell(""), mcell("R,I,D"), [3/1], [`PK`],
  align(left)[`CONG_QUET` (48)], mcell("R"), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell("R"), [2/0], [`PK`],
  align(left)[`CHI_NHANH` (12)], mcell("R"), mcell(""), mcell("R"), mcell(""), mcell("R"), mcell("R,U"), mcell("R"), mcell("R"), mcell(""), mcell(""), mcell(""), mcell("R,I,U"), [7/2], [`PK`],
  align(left)[`GOI_DICH_VU` (8)], mcell("R"), mcell(""), mcell("R"), mcell("R"), mcell("R"), mcell(""), mcell(""), mcell(""), mcell("R"), mcell(""), mcell(""), mcell("R"), [6/0], [`PK`],
  align(left)[`SAN_PHAM` (6)], mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell("R"), [1/0], [`PK`],
  align(left)[`DICH_VU` (5)], mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell(""), mcell("R"), [1/0], [`PK`],
)
#set text(size: 8.5pt)
*Chú giải:* Ô xanh = chỉ đọc (`R`); ô vàng = có ghi (`I`/`U`/`D`); cột `R/W` = tổng số kịch bản Đọc / Ghi (in đậm khi bảng có từ 3 kịch bản ghi trở lên). Ngoài 12 nhóm trên, truy vấn phụ `BL-TV1` đọc `HOI_VIEN` theo `SDT` (phục vụ bởi `I6`) và `BL-TV5` đọc 20 giao dịch điểm gần nhất trên `LICH_SU_DIEM` (phục vụ bởi `I5`).
#set text(size: 10.5pt)

=== Nhận xét từ ma trận tham chiếu truy vấn – quan hệ

1. *Nhóm 6 bảng giao dịch lớn ($>= 140.000$ dòng) — Trọng tâm tối ưu vật lý:*
   - `CHECK_IN` (*6,42 triệu dòng*): vừa ghi liên tục ở giờ cao điểm (`KB1` `INSERT`, `KB2` `UPDATE`, `20.000` lượt/ngày), vừa bị đọc nặng bởi `KB5` và `KB8`. Mọi chỉ mục không thực sự cần thiết trên bảng này đều gây phình dung lượng hàng trăm MB và tăng *write penalty* cho mỗi lượt quẹt thẻ. Vì vậy bảng chỉ giữ khóa gom cụm tăng đơn điệu `(ThoiGianVao, MaCheckIn)`, phân vùng tháng (`pf_CheckIn_Thang`), filtered unique `UX_CHECK_IN_LuotMo` (`0,02 MB`) và đúng 1 covering index `I2 (MaCN, ThoiGianVao) INCLUDE (ThoiGianRa, MaHV)`.
   - `HOA_DON` (*163.872 dòng*): được đọc ở *mọi* lượt check-in `KB1` (vì `GOI_DA_MUA` không lưu `MaHV` để giữ BCNF) và ghi ở `KB7`/`KB8`. Thiếu chỉ mục theo `MaHV` làm `KB1` vượt ngưỡng `< 50 ms`; chỉ cần thêm duy nhất `I1 (MaHV, TrangThai)` mà không đánh thêm chỉ mục ngày (`NgayThanhToan`/`NgayHuy`) để bảo vệ tốc độ ghi `KB7`.
   - `GOI_DA_MUA` (*141.369 dòng*): là bảng *ghi nóng nhất về số kịch bản* (`5/12` kịch bản ghi: `KB1`, `KB3.1`, `KB3.2`, `KB7`, `KB8`), nhưng mọi truy vấn đọc đều đã đi qua `PK (MaGoiDaMua)` hoặc `UQ (MaHD, MaDong)`. Giữ nguyên không thêm nonclustered index giúp triệt tiêu chi phí ghi dư thừa.
   - `LICH_HEN_PT` (*160.061 dòng*): chịu đồng thời ghi nóng (`KB3.1`, `KB3.2`, `KB8`) và đọc báo cáo cuối tháng (`KB4.1`, `KB4.3*`). Hai filtered unique index theo `TrangThai = N'Đã đặt'` bảo vệ chống đặt trùng ở tầng lưu trữ, còn `I3` lọc theo `TrangThai = N'Đã hoàn thành'` giúp tăng tốc báo cáo tháng mà *không* chạm luồng đặt lịch mới (`0` write penalty cho `KB3.1`).
   - `LICH_SU_DIEM` (*174.086 dòng*): chỉ nối đuôi (`INSERT`) ở `KB7`/`KB8` nhưng bị đọc theo `MaHD` ở cuối mỗi lần thanh toán `KB7` và theo `(MaHV, ThoiDiem DESC)` ở `BL-TV5`. Hai chỉ mục gọn `I4` và `I5` giải quyết triệt để hai đường đọc này.
   - `CHI_TIET_HOA_DON` (*226.690 dòng*): đã gom cụm theo `(MaHD, MaDong)` nên mọi truy vấn từ hóa đơn (`KB7`, `KB8`, `KB4.1`, `BL-TV4`) đều là Clustered Index Seek 3 trang; không cần thêm chỉ mục.
2. *Nhóm 2 bảng tổng hợp hạ chuẩn (`TH_DOANH_THU_NGAY`, `TH_CHI_TIEU_NGAY`):*
   - `TH_DOANH_THU_NGAY` (*4.380 dòng*, `0,24 MB`) thay thế việc quét `HOA_DON` + `CHI_TIET_HOA_DON` cho `KB6`; dòng `(Ngay, MaCN)` là điểm tranh chấp ghi (*hot row*) khi nhiều quầy thanh toán cùng lúc nên được đặt ở *cuối* thứ tự khóa.
   - `TH_CHI_TIEU_NGAY` (*159.964 dòng*, `PK (MaHV, Ngay)`) sắp sẵn theo `MaHV` cho phép `KB9` dùng *Stream Aggregate* không cần `Sort`.
3. *Nhóm 10 bảng hồ sơ và danh mục (`HOI_VIEN` `80.000` dòng; 9 bảng nhỏ `5` – `148` dòng):*
   - 9 bảng nhỏ nằm trọn trong 1–3 trang 8 KB của Buffer Pool nên không đánh thêm chỉ mục phụ (trừ `UX_LICH_SU_CONG_TAC_DotMo`). Riêng `TON_KHO` (72 dòng) chịu 3 kịch bản ghi nên xử lý tranh chấp khóa bằng câu `UPDATE ... WHERE SoLuongTon >= @SoLuong` nguyên tử.
   - `HOI_VIEN` có `PK (MaHV)` và `UX_HOI_VIEN_CCCD`; bổ sung `I6 (SDT)` không `INCLUDE` phục vụ lễ tân tra SĐT (`BL-TV1`) mà không làm tăng chi phí ghi `KB7`.

== Mẫu phân tích truy vấn và nhận xét

Dưới đây là tổng hợp *Mẫu phân tích truy vấn* cho 9 nhóm kịch bản chính (`KB1`–`KB9`) kèm các truy vấn phụ trọng yếu trực tiếp dẫn tới quyết định chỉ mục và phân vùng (chi tiết đầy đủ từng câu SQL và 31 truy vấn phụ nằm trong 4 tài liệu đặc tả phân hệ trong `docs/`).

#qcard("KB1", "Check-in vào cổng, kích hoạt gói / trừ vé Spa", "Đọc + Ghi (R, I, U)", "20.000/ngày; TB 1.250/giờ; Đỉnh 3.500/giờ (SLA < 50 ms)", "dbo.usp_CheckIn_VaoCong")[
  - *Nghiệp vụ & thao tác SQL:* Khóa `HOI_VIEN` theo `MaHV`, kiểm tra hội viên và chi nhánh đang hoạt động trong giờ mở cửa (`CONG_QUET`, `CHI_NHANH`), kiểm tra không có lượt mở trên `CHECK_IN` (`WHERE MaHV = @MaHV AND ThoiGianRa IS NULL`), tìm `TOP (1)` gói hợp lệ qua `GOI_DA_MUA JOIN HOA_DON JOIN GOI_DICH_VU` (ưu tiên gói không giới hạn trước vé Spa lẻ), khóa `GOI_DA_MUA`, kích hoạt/trừ 1 lượt nếu cần (`UPDATE`) và chèn lượt mới vào `CHECK_IN` (`INSERT`).
  - *Điều kiện lọc / Kết nối / Sắp xếp:* `WHERE` trên `MaHV`, `(MaCN, MaThietBi)`, `ThoiGianRa IS NULL`, `HOA_DON.TrangThai = N'Đã thanh toán'`, `GOI_DICH_VU.MaDV`, `NgayKichHoat`, `NgayHetHan`, `SoBuoiConLai`; `ORDER BY` ưu tiên `SoBuoi IS NULL`, `NgayHetHan ASC`, `MaGoiDaMua`.
  - *Truy xuất Baseline (chưa có `I1`):* `HOI_VIEN` (1R), `CHI_NHANH` (1R), `CONG_QUET` (1R), `CHECK_IN` (tìm lượt mở qua `UX_CHECK_IN_LuotMo`: 4 reads), `HOA_DON` (*Clustered Index Scan 163.872 dòng / 2.734 logical reads*), `GOI_DA_MUA` (seek `UQ (MaHD, MaDong)` + 1U), `CHECK_IN` (1I).
  - *Nhận xét:* Điểm nghẽn trên Baseline là *quét toàn bộ `HOA_DON` (164k dòng)* ở mỗi lượt quẹt thẻ, khiến tổng độ trễ KB1+KB2 lên tới `66–69 ms` (vượt mục tiêu `< 50 ms`). Cần chỉ mục `I1: IX_HOA_DON_MaHV_TrangThai (MaHV, TrangThai)`.
]

#qcard("KB2", "Tra lượt đang mở toàn chuỗi và Check-out", "Đọc + Ghi (R, U)", "20.000–40.000/ngày; TB 1.875/giờ; Đỉnh 5.250/giờ", "dbo.usp_CheckIn_TraLuotMo / usp_CheckIn_CheckOut")[
  - *Nghiệp vụ & thao tác SQL:* Tìm lượt chưa đóng theo `MaHV` trên toàn chuỗi (kể cả lượt mở qua đêm từ ngày trước): `SELECT ... FROM CHECK_IN WHERE MaHV = @MaHV AND ThoiGianRa IS NULL`, sau đó `UPDATE CHECK_IN SET ThoiGianRa = @ThoiGianRa WHERE MaCheckIn = @MaCheckIn AND MaHV = @MaHV AND ThoiGianRa IS NULL AND ThoiGianVao <= @ThoiGianRa`. Không kiểm tra lại hạn gói khi check-out.
  - *Truy xuất Baseline:* Seek toàn cục trên `UX_CHECK_IN_LuotMo` (`12` dòng đang mở, `0,02 MB`) + 1 Key Lookup vào `CX_CHECK_IN_ThoiGianVao` (`11` reads, `0–2 ms`) + 1 `UPDATE` theo `PK`/`CX`.
  - *Nhận xét:* Đường truy cập lọc theo `MaHV` *không có bộ lọc ngày* nên không tạo *partition elimination* trên `CHECK_IN` phân vùng; hiệu năng phụ thuộc hoàn toàn vào chỉ mục toàn cục `UX_CHECK_IN_LuotMo` đặt trên `[PRIMARY]`.
]

#qcard("KB3.1 & KB3.2", "Đặt lịch hẹn PT chống trùng & Hoàn thành / Hủy lịch PT", "Đọc + Ghi (R, I, U)", "300–500/ngày mỗi luồng; TB 25/giờ; Đỉnh 67/giờ", "dbo.usp_LichHenPT_DatLich / usp_LichHenPT_ChuyenTrangThai")[
  - *Nghiệp vụ & thao tác SQL:*
    - `KB3.1`: Khóa tuần tự `NHAN_VIEN` (`@MaPT`) $arrow$ `HOI_VIEN` $arrow$ `GOI_DA_MUA`; kiểm tra 7 bảng nền và đợt công tác `LICH_SU_CONG_TAC` tại `@NgayGioTap`; chạy 2 câu `EXISTS` tách riêng kiểm trùng HLV và hội viên (`TrangThai = N'Đã đặt'`); chèn `LICH_HEN_PT` và trừ 1 buổi trên `GOI_DA_MUA`.
    - `KB3.2`: Đọc `MaGoiDaMua` dưới RCSI, khóa `GOI_DA_MUA` trước rồi khóa `LICH_HEN_PT` (tránh deadlock với `KB8`), cập nhật `TrangThai` sang `Đã hoàn thành` hoặc `Hủy` và hoàn 1 buổi nếu thỏa BR56 (`@@ROWCOUNT = 1`).
  - *Truy xuất Baseline:* `KB3.1` có 8 PK seek bảng nền, 1 seek `UQ (MaNV, TuLuc)` trên `LICH_SU_CONG_TAC`, 2 Index Seek `2` reads trên `UX_LICH_HEN_PT_CaHLV` và `UX_LICH_HEN_PT_CaHoiVien`, 1I + 1U. `KB3.2` chỉ đọc/cập nhật 2–4 dòng theo PK.
  - *Nhận xét:* Hai filtered unique index `TrangThai = N'Đã đặt'` (`0,09 MB`/index, `1.295` dòng) vừa chặn tuyệt đối *overbooking* (lỗi `2601`) vừa giúp kiểm trùng trong `0 ms`. Các chỉ mục bổ sung trên `LICH_HEN_PT` phải tránh gây *write penalty* cho 300–500 lượt đặt/hủy mỗi ngày.
]

#qcard("KB4.1, KB4.2 & KB4.3*", "Hoa hồng tháng PT, Điều chuyển nhân sự & Đối soát công tác", "Đọc (R) & Đọc + Ghi (R, I, U)", "KB4.1/4.3*: 1/tháng; KB4.2: 5–10/tháng", "dbo.usp_PT_TinhHoaHongThang / usp_NhanVien_DieuChuyenChiNhanh / usp_PT_DoiSoatLichSuCongTac")[
  - *Nghiệp vụ & thao tác SQL:*
    - `KB4.1`: Lọc `LICH_HEN_PT` với `TrangThai = N'Đã hoàn thành'` trong khoảng `[@DauThang, @DauThangSau)`, kết nối `GOI_DA_MUA`, `GOI_DICH_VU`, `CHI_TIET_HOA_DON` tính `30% × thành tiền / SoBuoi`, gom nhóm theo `(MaPT, MaCN)` rồi xuất tổng thu nhập (`LuongCoBan + SUM(HoaHong)`).
    - `KB4.2`: Khóa `NHAN_VIEN`, chặn nếu HLV còn lịch `Đã đặt` tại chi nhánh cũ từ mốc chuyển, đóng đợt công tác cũ, mở đợt mới, cập nhật `ChiNhanhHienTai` và gỡ `MaNVQuanLy` nếu là quản lý chi nhánh cũ.
    - `KB4.3*`: Đối soát `LICH_HEN_PT` hoàn thành trong tháng với `LICH_SU_CONG_TAC` theo khoảng `[TuLuc, DenLuc)` để phát hiện lệch chi nhánh (kỳ vọng `0` dòng).
  - *Truy xuất Baseline:* `KB4.1` và `KB4.3*` phải *Clustered Index Scan toàn bộ 160.061 dòng `LICH_HEN_PT`* (`2.140` logical reads) để lấy `12.708` buổi của 1 tháng.
  - *Nhận xét:* Cần chỉ mục lọc bao phủ `I3: IX_LICH_HEN_PT_HoanThanh_NgayGioTap (NgayGioTap, MaPT) INCLUDE (MaCN, MaGoiDaMua) WHERE TrangThai = N'Đã hoàn thành'`, vừa giảm `96,6%` reads trên `LICH_HEN_PT`, vừa đạt *0 write penalty* cho `KB3.1`, `KB3.2 (Hủy)` và `PT-TVP3 (DanhGia)`.
]

#qcard("KB5", "Báo cáo tỷ lệ lấp đầy và hội viên hiện diện theo giờ", "Chỉ đọc (R)", "1–2/ngày/CN (18/ngày); TB 1,1/giờ; Đỉnh 3/giờ", "dbo.usp_BaoCao_LapDayTheoGio")[
  - *Nghiệp vụ & thao tác SQL:* Sinh 16 mốc đầu giờ mở cửa `06:00–21:00` (`KhungGio`), kết hợp `CHI_NHANH` (`SucChua`) và `LEFT JOIN CHECK_IN` với `ci.MaCN = @MaCN AND ci.ThoiGianVao <= @MocGio AND (ci.ThoiGianRa IS NULL OR ci.ThoiGianRa > @MocGio)`, tính `COUNT(DISTINCT ci.MaHV)` và phần trăm lấp đầy.
  - *Truy xuất Baseline:* Vì không có cận dưới `ThoiGianVao` (giữ lượt mở qua đêm từ ngày trước) và `CX_CHECK_IN_ThoiGianVao` không có `MaCN` đứng đầu, SQL Server phải quét trộn lẫn cả 12 chi nhánh từ đầu năm (`55.652`–`60.595` LR cho 1 truy vấn; `442.704`–`700.116` LR khi chạy SP song song, mất `4,4 s` đến `16,1 s`).
  - *Nhận xét:* Cần kết hợp *phân vùng tháng `CHECK_IN`* và *covering index `I2: IX_CHECK_IN_MaCN_ThoiGianVao (MaCN, ThoiGianVao) INCLUDE (ThoiGianRa, MaHV)`* (aligned trên `ps_CheckIn_Thang`).
]

#qcard("KB6", "Báo cáo doanh thu ngày (tổng hợp) và Đối soát cuối ngày", "Đọc + Ghi (R, I, U)", "Đọc: 24/ngày + 5/tuần; Đối soát: 1/ngày/CN", "dbo.usp_BaoCao_DoanhThuNgay / usp_DoiSoat_DoanhThuNgay")[
  - *Nghiệp vụ & thao tác SQL:* Nhánh đọc truy vấn trực tiếp `TH_DOANH_THU_NGAY JOIN CHI_NHANH` theo `(Ngay, MaCN)`. Nhánh đối soát khóa dòng `(Ngay, MaCN)` bằng `UPDLOCK, HOLDLOCK`, tính lại doanh thu ròng từ 2 nhánh sự kiện trên `HOA_DON` + `CHI_TIET_HOA_DON` (`+1` theo `NgayThanhToan`, `-1` theo `NgayHuy` khi `NgayThanhToan IS NOT NULL`) rồi upsert `TH_DOANH_THU_NGAY`.
  - *Truy xuất Baseline:* Đọc `TH_DOANH_THU_NGAY` chỉ tốn `2–55` LR (`0–19 ms`), trong khi truy vấn đối chứng từ hóa đơn gốc tốn `7.588–8.987` LR (`178–2.796 ms`).
  - *Nhận xét:* Bảng tổng hợp `TH_DOANH_THU_NGAY` (`0,24 MB`) giải quyết triệt để hiệu năng báo cáo mà không cần tạo thêm chỉ mục ngày trên `HOA_DON` hay `(MaCN, Ngay)` trên `TH_DOANH_THU_NGAY`.
]

#qcard("KB7", "Thanh toán hóa đơn nguyên tử và chống xử lý lặp", "Đọc + Ghi (R, I, U)", "1.500/ngày; TB 94/giờ; Đỉnh 200/giờ", "dbo.usp_ThanhToanHoaDon")[
  - *Nghiệp vụ & thao tác SQL:* Trong một giao dịch ACID theo thứ tự khóa chung: khóa `HOA_DON` (`UPDLOCK, HOLDLOCK`, nếu đã thanh toán thì trả kết quả cũ chống lặp), khóa `HOI_VIEN`, đọc `CHI_TIET_HOA_DON`, trừ `TON_KHO` theo `(MaCN, MaSP)` tăng dần (`SoLuongTon >= @SoLuong`), chèn `GOI_DA_MUA`, ghi `LICH_SU_DIEM` (`UQ MaYeuCau`), cập nhật điểm/chi tiêu/nâng hạng trên `HOI_VIEN`, upsert `TH_CHI_TIEU_NGAY` và `TH_DOANH_THU_NGAY`, chốt `HOA_DON` và `SELECT` kết quả tổng hợp kèm `LEFT JOIN LICH_SU_DIEM ON d.MaHD = h.MaHD`.
  - *Truy xuất Baseline:* 11/12 bước đều là PK Seek (`2–24` LR/bảng), nhưng câu `SELECT` cuối thủ tục *Clustered Index Scan toàn bộ `LICH_SU_DIEM` (174.086 dòng, `2.215–2.252` LR)* ở mọi lần thanh toán (chiếm `92–99%` tổng trang đọc, kéo độ trễ lên `26–28 ms`).
  - *Nhận xét:* Thêm chỉ mục lọc `I4: IX_LICH_SU_DIEM_MaHD (MaHD) INCLUDE (Loai, SoDiem) WHERE MaHD IS NOT NULL` loại bỏ hoàn toàn bước quét bảng này.
]

#qcard("KB8", "Hủy hóa đơn đã thanh toán trong vòng 7 ngày", "Đọc + Ghi (R, I, U)", "15/ngày (1% hóa đơn); Đỉnh 3/giờ", "dbo.usp_HuyHoaDonDaThanhToan")[
  - *Nghiệp vụ & thao tác SQL:* Chạm nhiều bảng nhất (11 bảng): khóa `HOA_DON` (kiểm hạn 7 ngày & chi nhánh quản lý), khóa `HOI_VIEN`, hoàn `TON_KHO`, khóa toàn bộ `GOI_DA_MUA` của hóa đơn rồi kiểm tra `EXISTS` xem gói đã phát sinh `CHECK_IN` hay buổi `LICH_HEN_PT` hoàn thành chưa; nếu hợp lệ thì hủy gói & lịch PT `Đã đặt`, đọc điểm cũ trên `LICH_SU_DIEM` để hoàn/thu hồi, trừ `TH_CHI_TIEU_NGAY` ngày gốc, ghi giảm `TH_DOANH_THU_NGAY` ngày hủy và chốt `HOA_DON`.
  - *Truy xuất Baseline:* Bước kiểm tra `CHECK_IN` theo `MaGoiDaMua` quét toàn bộ *6,42 triệu dòng* (`60.217` LR, `1.436 ms`), kiểm tra `LICH_HEN_PT` tốn `4.280` LR (`50 ms`), đọc `LICH_SU_DIEM` tốn `2.222` LR (`26 ms`) — tổng thời gian `1.589 ms`.
  - *Nhận xét:* Thay vì tạo chỉ mục `CHECK_IN (MaGoiDaMua)` nặng `199,39 MB` gây chậm `20.000` lượt check-in/ngày, nhóm *tối ưu trực tiếp câu lệnh* bằng điều kiện `c.ThoiGianVao >= @KichHoatSomNhat` (seek trên `CX_CHECK_IN_ThoiGianVao`, giảm xuống `546` LR / `12,26 ms`) kết hợp `I4` trên `LICH_SU_DIEM`.
]

#qcard("KB9", "Xét lại hạng hội viên hằng đêm và đối soát từ hóa đơn", "Đọc + Ghi lô (R, U)", "1 lần/đêm lúc 02:00 (quét 80.000 hội viên)", "dbo.usp_XetHangHangDem / usp_DoiSoatHangTuHoaDon")[
  - *Nghiệp vụ & thao tác SQL:* Giữ applock `FitLife_XetHangHangDem`, gom tổng `TH_CHI_TIEU_NGAY` trong cửa sổ trượt 12 tháng vào bảng tạm `#CT`, cập nhật `ChiTieu12Thang` và `HangHoiVien` (gồm hạ hạng) trên `HOI_VIEN` theo từng lô `5.000` hội viên (16 lô). Lên lịch tự động qua SQL Server Agent (`db/06_jobs_banle.sql`).
  - *Truy xuất Baseline:* `TH_CHI_TIEU_NGAY` quét đúng thứ tự `PK (MaHV, Ngay)` (`901` LR, `63,99 ms`, Stream Aggregate, 0 Sort); tổng cả thủ tục 16 lô mất `484–586 ms` (khoảng `0,5 s`). Đối chứng từ `HOA_DON` + `CHI_TIET_HOA_DON` tốn `10.315` LR (`178–240 ms` chỉ tính phần đọc/gom).
  - *Nhận xét:* Thiết kế bảng tổng hợp `TH_CHI_TIEU_NGAY` đã tối ưu sẵn; thực nghiệm chứng minh thêm chỉ mục theo `Ngay` thậm chí làm *chậm hơn* (`63,99 ms` $arrow$ `79,14 ms`) vì mất thứ tự `MaHV` và phải chuyển sang Hash Aggregate.
]

*Truy vấn phụ ảnh hưởng trực tiếp tới bộ chỉ mục cuối cùng:*
- `BL-TV1` *(Lễ tân tìm hội viên theo `SDT` khi lập hóa đơn — `1.400` lần/ngày, đỉnh `190`/giờ)*: Baseline quét toàn bộ `80.000` dòng `HOI_VIEN` (`1.750` LR, `13,03 ms` warm / `29 ms` cold) $arrow$ cần `I6: IX_HOI_VIEN_SDT (SDT)` (không `INCLUDE` để bảo vệ tốc độ cập nhật điểm của `KB7`).
- `BL-TV5` *(Xem 20 giao dịch điểm gần nhất của hội viên — `1.000` lần/ngày, đỉnh `130`/giờ)*: Baseline quét toàn bộ `174.086` dòng `LICH_SU_DIEM` kèm Sort (`2.218` LR, `25,79 ms` warm / `50 ms` cold) $arrow$ cần `I5: IX_LICH_SU_DIEM_MaHV_ThoiDiem (MaHV, ThoiDiem DESC) INCLUDE (Loai, SoDiem, MaHD)`.
- `CN-TVP2` *(Danh sách hội viên check-in theo khung giờ — `48` lần/ngày)*: Hưởng lợi trực tiếp từ `I2` và phân vùng tháng `CHECK_IN` (không cần thêm chỉ mục riêng).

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
1. `UX_HOI_VIEN_CCCD` trên `HOI_VIEN (CCCD) WHERE CCCD IS NOT NULL` (BR 72).
2. `UX_LICH_SU_CONG_TAC_DotMo` trên `LICH_SU_CONG_TAC (MaNV) WHERE DenLuc IS NULL` (BR 63, `133` dòng).
3. `UX_CHECK_IN_LuotMo` trên `CHECK_IN (MaHV) WHERE ThoiGianRa IS NULL ON [PRIMARY]` (BR 48, `12` dòng / `0,02 MB`).
4. `UX_LICH_HEN_PT_CaHLV` trên `LICH_HEN_PT (MaPT, NgayGioTap) WHERE TrangThai = N'Đã đặt'` (BR 54, `1.295` dòng / `0,09 MB`).
5. `UX_LICH_HEN_PT_CaHoiVien` trên `LICH_HEN_PT (MaHV, NgayGioTap) WHERE TrangThai = N'Đã đặt'` (BR 54, `1.295` dòng / `0,09 MB`).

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

==== Các ứng viên chỉ mục đã khảo sát và chủ động loại bỏ (tránh over-indexing)

#set text(size: 8.5pt)
#table(
  columns: (1.85fr, 0.78fr, 3.25fr),
  align: (left, right, left),
  table.header([*Ứng viên đã đo / khảo sát*], [*Kích thước*], [*Lý do loại bỏ & bằng chứng thực nghiệm*]),
  [`CHECK_IN (MaGoiDaMua)`], [199,39 MB], [Tạo mất `8,57 s`, tăng chi phí ghi cho `20.000` check-in/ngày và thêm 1 non-aligned index chỉ cho `KB8` (`15` lần/ngày). Thay bằng tối ưu câu lệnh `KB8`: thêm `c.ThoiGianVao >= @KichHoatSomNhat` để seek `CX_CHECK_IN_ThoiGianVao` (`C0_Baseline_KB8_CHECKIN.sqlplan` đọc `6.423.103` dòng / `60.217` LR / `1.436 ms` $arrow$ `C2_Nhom1_KB8moi_KB8_CHECKIN_TuNgayTT.sqlplan` đọc `57.892` dòng / `546` LR / `12,26 ms`).],
  [`LICH_HEN_PT (MaGoiDaMua)`], [8,77 MB], [Chỉ phục vụ `KB8` hiếm gặp (quét hiện tại chỉ mất `25–29 ms`), nhưng làm tăng chi phí ghi cho mọi lượt đặt/hủy lịch PT (`KB3.1`/`KB3.2`).],
  [`LICH_HEN_PT (MaCN, NgayGioTap) INCLUDE (4 cột)`], [—], [Không lọc `TrangThai`, chịu *write penalty* trên mọi `INSERT` (`KB3.1`), `UPDATE TrangThai` (`KB3.2`) và `UPDATE DanhGia` (`PT-TVP3`).],
  [`HOI_VIEN (SDT) INCLUDE (HoTen, HangHoiVien, DiemHienCo)`], [5,66 MB], [Đo thực tế trên `D2`: `BL-TV1` không nhanh hơn (`0,02` vs `0,04 ms`), nhưng `UPDATE` điểm/hạng của `KB7` tăng gấp đôi trang đọc (`6` $arrow$ `12` LR).],
  [`TH_CHI_TIEU_NGAY (Ngay) INCLUDE (TongChiTieuHopLe)`], [4,50 MB], [Đo thực tế trên `D2`: câu tổng 12 tháng của `KB9` *chậm hơn* (`63,99 ms` $arrow$ `79,14 ms`) vì mất thứ tự `MaHV` và phải chuyển sang Hash Aggregate.],
  [`HOA_DON (NgayThanhToan, MaCN)` & `(NgayHuy, MaCN)`], [12,92 MB], [Đo thực tế trên `D2`: `usp_DoiSoatHangTuHoaDon` *không nhanh hơn* (`178 ms` $arrow$ `199 ms`), làm tăng chi phí ghi `KB7`, trong khi `KB6` đã đọc từ `TH_DOANH_THU_NGAY` (`0–19 ms`).],
  [`GOI_DA_MUA (MaHD) INCLUDE` & `TH_DOANH_THU_NGAY (MaCN, Ngay)`], [—], [`GOI_DA_MUA` đã có `UQ (MaHD, MaDong)` (`3` LR); `TH_DOANH_THU_NGAY` chỉ `0,24 MB`, lọc theo cột 2 `MaCN` vẫn chỉ tốn `5` LR và `0 ms`.],
)
#set text(size: 10.5pt)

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

=== Hạ chuẩn có kiểm soát, tối ưu thủ tục và đánh giá sử dụng Trigger

- *Hạ chuẩn có kiểm soát:* Hai bảng tổng hợp (`TH_DOANH_THU_NGAY`, `TH_CHI_TIEU_NGAY`) và các cột lưu sẵn (`DiemHienCo`, `ChiTieu12Thang`, `HangHoiVien`) được cập nhật đồng bộ trong cùng giao dịch ACID với hóa đơn nguồn, đi kèm 3 thủ tục đối soát (`usp_DoiSoat_DoanhThuNgay`, `usp_DoiSoatHangTuHoaDon`, `usp_PT_DoiSoatLichSuCongTac`) và tác vụ SQL Server Agent hằng đêm lúc `02:00` (`db/06_jobs_banle.sql`).
- *Tối ưu truy vấn trong `KB8` (`db/02_procs_banle.sql`):* Sử dụng `@KichHoatSomNhat = MIN(NgayKichHoat)` của các gói thuộc hóa đơn để ràng buộc `c.ThoiGianVao >= @KichHoatSomNhat` khi kiểm tra `CHECK_IN` (xác minh `0/6.423.103` dòng vi phạm; ca test `K16` chứng minh an toàn cả khi giờ check-in ghi trước giờ thanh toán).
- *Vì sao KHÔNG dùng Trigger cập nhật bảng tổng hợp / hạ chuẩn (`docs/trigger-design.md`):* (1) Trigger kích hoạt ngầm dễ phá vỡ thứ tự khóa tường minh chống deadlock giữa `KB7`/`KB8` và `KB3.2`; (2) trùng lặp logic nguyên tử đã được đóng gói trong Stored Procedure; (3) cộng thêm chi phí ẩn lên bảng nóng `CHECK_IN` và làm nhiễu Execution Plan. Nhóm chỉ đề xuất 3 *guard trigger* kiểm tra toàn vẹn liên bảng trên dữ liệu ít ghi (`TRG_CHI_TIET_HOA_DON_ChanSuaSauChot`, `TRG_CHI_NHANH_KiemTraQuanLy`, `TRG_LICH_SU_CONG_TAC_ChongChongKhoang`) như lớp bảo vệ tùy chọn.

== Phân tích kết quả đo hiệu năng và kiểm thử đồng thời

Toàn bộ kết quả dưới đây là *số đo thực tế trên SQL Server 2022* với bộ dữ liệu `benchmark` (`6.423.103` dòng `CHECK_IN`), lưu đầy đủ file Actual Execution Plan (`.sqlplan`) và log `STATISTICS IO/TIME` trong thư mục `bench/`. Mọi phép so sánh trình bày trực tiếp *thời gian thực thi trước $arrow$ sau (`ms`/`s`)*, *mức giảm thời gian thực tế* và *số trang đọc logic (`Logical Reads` — LR)*.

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
  [*KB8b*], [Hủy hóa đơn chỉ có sản phẩm], [`28,4 ms` $arrow$ *`3,1 ms`*], [`-25,3 ms`], [`2.296` $arrow$ `96`],
  [*KB9*], [Tổng chi tiêu 12 tháng (`HOA_DON` $arrow$ `THCT`)], [`178–240 ms` $arrow$ *`63,0 ms`*], [`-115–177 ms`], [`10.315` $arrow$ `901`],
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

=== Phân tích phân hệ Chi nhánh & Báo cáo doanh thu (`KB6` — `FL-19`)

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

=== Phân tích phân hệ Lịch hẹn PT & Nhân sự (`KB3`, `KB4` — `FL-17`)

#set text(size: 8.3pt)
#table(
  columns: (2.35fr, 1.35fr, auto, auto, auto),
  align: (left, left, right, right, right),
  table.header([*Kịch bản / Phép đo*], [*Toán tử trên `LICH_HEN_PT`*], [*`LH_PT` LR*], [*Tổng LR*], [*Elapsed*]),
  [`KB3.1` kiểm trùng HLV / HV], [Seek `UX_CaHLV` / `UX_CaHV`], [`2` $arrow$ `2`], [`2` $arrow$ `2`], [`0 ms` $arrow$ `0 ms`],
  [`KB4.1` Hoa hồng tháng (`SELECT`)], [Scan `PK` $arrow$ *Covering Seek `I3`*], [`2.140` $arrow$ *`73`*], [`5.585` $arrow$ *`3.518`*], [`147` $arrow$ *`145 ms`*],
  [`KB4.1` `EXEC` \ `usp_PT_TinhHoaHongThang`], [Scan `PK` $arrow$ *Covering Seek `I3`*], [`2.140` $arrow$ *`73`*], [`5.789` $arrow$ *`3.722`*], [`168` $arrow$ *`166 ms`*],
  [`KB4.3*` Đối soát công tác (`SELECT`)], [Scan `PK` $arrow$ *Covering Seek `I3`*], [`2.140` $arrow$ *`73`*], [`2.146` $arrow$ *`79`*], [`28` $arrow$ *`15 ms`*],
  [`KB4.3*` `EXEC` \ `usp_PT_DoiSoatLichSuCongTac`], [Scan `PK` $arrow$ *Covering Seek `I3`*], [`2.140` $arrow$ *`73`*], [`2.146` $arrow$ *`79`*], [`32` $arrow$ *`21 ms`*],
  [Write Penalty — `KB3.1` `INSERT` (`Đã đặt`)], [Không chạm `I3`], [`7` $arrow$ *`7`* (`+0`)], [`17` $arrow$ `17`], [`2` $arrow$ `0 ms`],
  [Write Penalty — `KB3.2` `UPDATE` $arrow$ `Hủy`], [Không chạm `I3`], [`7` $arrow$ *`7`* (`+0`)], [`7` $arrow$ `7`], [`0` $arrow$ `0 ms`],
  [Write Penalty — `PT-TVP3` `UPDATE DanhGia`], [Không chạm `I3`], [`3` $arrow$ *`3`* (`+0`)], [`3` $arrow$ `3`], [`0` $arrow$ `0 ms`],
  [Write Penalty — `KB3.2` `UPDATE` $arrow$ `Hoàn thành`], [Chèn 1 dòng vào `I3`], [`7` $arrow$ `10` (`+3`)], [`7` $arrow$ `10`], [`0` $arrow$ `0 ms`],
)
#set text(size: 10.5pt)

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

=== Tổng hợp kết quả kiểm thử chức năng và đồng thời (`FL-08` – `FL-14`)

#set text(size: 8.6pt)
#table(
  columns: (0.95fr, 1.85fr, 2.55fr, 0.85fr),
  align: (left, left, left, center),
  table.header([*Bộ test*], [*Kịch bản kiểm chứng*], [*Kết quả thực tế quan sát được*], [*Trạng thái*]),
  [`FL-08`], [Check-in biên & tranh chấp 2 chi nhánh (`CN01` vs `CN02`)], [Tự kích hoạt gói `GYM12`, chặn hội viên khóa (`#53003`), chặn Spa sai chi nhánh (`#53010`), đóng lượt qua đêm (`#53020` nếu lặp); 2 cổng quét cùng 1 hội viên cùng lúc: đúng 1 cổng thành công, cổng còn lại bị chặn (`#53006`/`#2601`).], [*PASS*],
  [`FL-09`], [Đặt lịch PT tranh chấp 3 phiên (`Case A/B/C`)], [Case A (2 HV tranh 1 HLV): Phiên 2 chờ `4.020 ms` $arrow$ `#52023`, gói thua giữ nguyên `10` buổi. Case B (1 HV đặt 2 HLV cùng giờ): Phiên 2 chờ `3.962 ms` $arrow$ `#52024`. Case C (3 `INSERT` song song): lỗi `2601` từ `UX_CaHLV` và `UX_CaHoiVien`. Hủy & đặt lại: `4/4` PASS.], [*PASS*],
  [`FL-10`], [Tranh chấp chéo `KB3.2` (hoàn thành PT) vs `KB8` (hủy hóa đơn)], [Order 1 (`KB3.2` trước) $arrow$ `KB8` chờ `3.965 ms`, bị chặn `#51026`, `Deadlock = NO`. Order 2 (`KB8` trước) $arrow$ `KB3.2` chờ `3.974 ms`, bị chặn `#52035`, `Deadlock = NO`. Đối soát điểm/chi tiêu/doanh thu/buổi: `6/6` PASS (`0` sai lệch).], [*PASS*],
  [`FL-14`], [Bộ fixture tái lập phân hệ PT & QLNS (22 ca)], [`22/22` ca SQL (`A1–A7`, `B1–B6`, `C1–C9`) đạt tuyệt đối; chạy 2 lần liên tiếp sau reset cho bảng hoa hồng trùng khớp từng đồng (`NV89001 = 10.600.000`, `NV89004 = 9.000.000`, `NV89005 = 8.300.000`).], [*PASS*],
  [`FL-03`/`04`/`12`], [Bán lẻ, hủy hóa đơn 7 ngày & xét hạng hằng đêm], [`test_FL03_thanh_toan.sql`: *`19/19`* PASS; `test_FL04_huy_hoa_don.sql`: *`20/20`* PASS (gồm `K16` chặn hủy khi check-in ghi trước giờ TT); `test_FL12_xet_hang.sql`: *`8/8`* PASS.], [*PASS*],
)
#set text(size: 10.5pt)
