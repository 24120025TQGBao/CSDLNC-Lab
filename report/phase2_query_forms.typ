// ============================================================================
// MẪU PHÂN TÍCH TRUY VẤN (Transaction Analysis Form — Chương 7 CSDLNC)
// 16 mẫu chuẩn cho 13 kịch bản lõi (KB1–KB9) và 3 truy vấn phụ trọng yếu
// (BL-TV1, BL-TV5, CN-TVP2), phân tích tải nền trước khi đề xuất tối ưu vật lý.
// ============================================================================

#let form-border = 0.75pt + rgb("#1f3a3a")

#let qform(
  code: "",
  date: "26/12/2026",
  title: "",
  freq-avg: "",
  freq-peak: "",
  sql: [],
  dieu-kien: [Không],
  ket: [Không],
  sx: [Không],
  gom-nhom: [Không],
  ham: [Không],
  cap-nhat: [Không],
  graph: "",
  graph-height: auto,
  avg-col: "Trung bình/h",
  peak-col: "Cao điểm/h",
  rows: (),
  tot-q: "",
  tot-avg: "",
  tot-peak: "",
  total-label: "Tổng cộng truy xuất",
  compact: false,
  note: [],
) = {
  let cell-inset = if compact { 2.6pt } else { 3.8pt }
  let body-size = if compact { 7.7pt } else { 8.3pt }
  let sql-size = if compact { 6.3pt } else { 6.9pt }
  let meta-size = if compact { 7.4pt } else { 7.9pt }
  let hdr-pad = if compact { 3.5pt } else { 4.8pt }
  block(width: 100%, breakable: false, below: 0.8em)[
    #set text(size: body-size)
    #set par(leading: 0.45em, justify: false)
    #table(
      columns: (0.62fr, 2.05fr, 0.78fr, 1.05fr, 1.25fr, 1.25fr),
      stroke: form-border,
      inset: cell-inset,
      align: (center, left, center, right, right, right),

      // 1. Tiêu đề mẫu phân tích truy vấn
      table.cell(colspan: 6, align: center, fill: rgb("#f2f6f6"), inset: (y: hdr-pad))[
        #text(size: 9.5pt, weight: "bold")[MẪU PHÂN TÍCH TRUY VẤN] \
        #v(1pt)
        #text(size: 8.4pt, weight: "bold")[#date]
      ],

      // 2. Truy vấn
      table.cell(colspan: 6, align: left, inset: (x: 6pt, y: hdr-pad))[
        *Truy vấn:* (#code) #title
      ],

      // 3. Tần suất TV
      table.cell(colspan: 6, align: left, inset: (x: 6pt, y: hdr-pad))[
        #grid(
          columns: (auto, 1fr),
          column-gutter: 6pt,
          row-gutter: 2pt,
          [*Tần suất TV:*], [#freq-avg],
          [], [#freq-peak],
        )
      ],

      // 4. SQL (trái 58%) | Thuộc tính phân tích (phải 42%)
      table.cell(colspan: 6, inset: 0pt, align: left)[
        #grid(
          columns: (58%, 42%),
          stroke: (x, y) => if x == 1 { (left: form-border) } else { none },
          inset: (x: 6pt, y: hdr-pad),
          [
            #show raw.where(block: true): it => {
              set text(font: "Liberation Mono", size: sql-size)
              set par(leading: 0.36em)
              for line in it.lines {
                line.body
                linebreak()
              }
            }
            #sql
          ],
          [
            #set text(size: meta-size)
            #set par(leading: 0.42em)
            *Điều kiện:* #dieu-kien \
            #v(2pt)
            *Thuộc tính kết:* #ket \
            #v(2pt)
            *Thuộc tính sx:* #sx \
            #v(2pt)
            *Thuộc tính gom nhóm:* #gom-nhom \
            #v(2pt)
            *Các hàm xây dựng:* #ham \
            #v(2pt)
            *Thuộc tính cập nhật:* #cap-nhat
          ],
        )
      ],

      // 5. Đồ thị con đường truy xuất dữ liệu
      table.cell(colspan: 6, align: left, inset: (x: 6pt, y: 4pt))[
        *Đồ thị con đường truy xuất dữ liệu:*
        #v(2pt)
        #align(center)[
          #if graph-height == auto {
            image(graph, width: 97%)
          } else {
            image(graph, height: graph-height)
          }
        ]
      ],

      // 6. Bảng thông số về truy xuất (Header 2 tầng)
      table.cell(rowspan: 2, align: center + horizon, fill: rgb("#f2f6f6"))[*Truy xuất*],
      table.cell(rowspan: 2, align: center + horizon, fill: rgb("#f2f6f6"))[*Quan hệ*],
      table.cell(rowspan: 2, align: center + horizon, fill: rgb("#f2f6f6"))[*Loại truy xuất*],
      table.cell(colspan: 3, align: center + horizon, fill: rgb("#f2f6f6"))[*Thông số về truy xuất*],
      table.cell(align: center + horizon, fill: rgb("#f7fafa"))[*Trên truy vấn*],
      table.cell(align: center + horizon, fill: rgb("#f7fafa"))[*#avg-col*],
      table.cell(align: center + horizon, fill: rgb("#f7fafa"))[*#peak-col*],

      // 7. Các dòng truy xuất
      ..rows.map(r => (
        [#r.at(0)],
        align(left)[#r.at(1)],
        [#r.at(2)],
        [#r.at(3)],
        [#r.at(4)],
        [#r.at(5)],
      )).flatten(),

      // 8. Tổng cộng truy xuất
      table.cell(colspan: 3, align: left, fill: rgb("#f2f6f6"))[*#total-label*],
      table.cell(fill: rgb("#f2f6f6"))[*#tot-q*],
      table.cell(fill: rgb("#f2f6f6"))[*#tot-avg*],
      table.cell(fill: rgb("#f2f6f6"))[*#tot-peak*],
    )
    #v(3pt)
    #text(size: 8.7pt)[*Nhận xét (#code):* #note]
  ]
}

// ============================================================================
// 1. KB1 — Check-in tại cổng
// ============================================================================
#qform(
  code: "KB1",
  title: [Check-in tại cổng, xác thực quyền gói, kích hoạt lần đầu / trừ vé Spa lẻ (`dbo.usp_CheckIn_VaoCong`)],
  freq-avg: [Trung bình: 1.250 lần/giờ (20.000 lượt/ngày trên 16 giờ mở cửa)],
  freq-peak: [Cao điểm: 3.500 lần/giờ (từ 17h–20h, Thứ 2 đến Chủ nhật; yêu cầu phản hồi `< 50 ms`)],
  sql: ```sql
SELECT c.MaDV
FROM CONG_QUET c
JOIN CHI_NHANH n ON n.MaCN = c.MaCN
JOIN HOI_VIEN v  ON v.MaHV = @MaHV
WHERE c.MaCN = @MaCN AND c.MaThietBi = @MaTB
  AND v.TrangThai = N'Đang hoạt động'
  AND n.TrangThai = N'Đang hoạt động'
  AND CAST(@t AS time) >= n.GioMoCua
  AND CAST(@t AS time) <  n.GioDongCua
  AND NOT EXISTS (SELECT 1 FROM CHECK_IN
      WHERE MaHV = @MaHV AND ThoiGianRa IS NULL);

SELECT TOP (1) g.MaGoiDaMua, d.ThoiHanThang, d.SoBuoi
FROM GOI_DA_MUA g
JOIN HOA_DON h     ON h.MaHD  = g.MaHD
JOIN GOI_DICH_VU d ON d.MaGoi = g.MaGoi
WHERE h.MaHV = @MaHV AND h.TrangThai = N'Đã thanh toán'
  AND d.MaDV = @MaDV AND d.MaDV <> 'PT'
  AND (g.MaCNApDung IS NULL OR g.MaCNApDung = @MaCN)
ORDER BY CASE WHEN d.SoBuoi IS NULL THEN 0 ELSE 1 END,
         g.NgayHetHan, g.MaGoiDaMua;

UPDATE GOI_DA_MUA
SET NgayKichHoat = COALESCE(NgayKichHoat, @t),
    NgayHetHan   = COALESCE(NgayHetHan, DATEADD(month,@th,@t)),
    TrangThai    = N'Đang hiệu lực',
    SoBuoiConLai = SoBuoiConLai - @VeLe
WHERE MaGoiDaMua = @MaGDM;
INSERT INTO CHECK_IN VALUES (@Id,@MaHV,@MaCN,@MaGDM,@MaTB,@t,NULL);
```,
  dieu-kien: [`c.MaCN`, `c.MaThietBi`, `v.MaHV`, `v/n.TrangThai`, `GioMoCua`, `GioDongCua`, `CHECK_IN.(MaHV, ThoiGianRa IS NULL)`, `h.MaHV`, `h.TrangThai`, `d.MaDV`, `g.MaCNApDung`, hạn & số buổi],
  ket: [`c.MaCN = n.MaCN`; `g.MaHD = h.MaHD`; `g.MaGoi = d.MaGoi`],
  sx: [Ưu tiên `d.SoBuoi IS NULL`, `g.NgayHetHan ASC`, `g.MaGoiDaMua`],
  gom-nhom: [Không],
  ham: [`NOT EXISTS`, `TOP (1)`, `COALESCE()`, `DATEADD()`, `CAST()`],
  cap-nhat: [`GOI_DA_MUA` (`NgayKichHoat`, `NgayHetHan`, `TrangThai`, `SoBuoiConLai`); chèn `CHECK_IN`],
  graph: "figures/ap_kb1.svg",
  rows: (
    ("1", [`HOI_VIEN` *(tìm theo PK + khóa)*], "R", "1", "1.250", "3.500"),
    ("2", [`CHI_NHANH` *(tìm theo PK, giờ mở cửa)*], "R", "1", "1.250", "3.500"),
    ("3", [`CONG_QUET` *(tìm theo PK, dịch vụ cổng)*], "R", "1", "1.250", "3.500"),
    ("4", [`CHECK_IN` *(kiểm tra lượt mở theo `MaHV`)*], "R", "6.423.103", "8.028.878.750", "22.480.860.500"),
    ("5", [`HOA_DON` *(tìm hóa đơn đã trả của `MaHV`)*], "R", "163.872", "204.840.000", "573.552.000"),
    ("6", [`GOI_DA_MUA` *(tìm theo `(MaHD, MaDong)`)*], "R", "2", "2.500", "7.000"),
    ("7", [`GOI_DICH_VU` *(tìm theo PK)*], "R", "2", "2.500", "7.000"),
    ("8", [`GOI_DA_MUA` *(kích hoạt / trừ vé Spa)*], "U", "1", "1.250", "3.500"),
    ("9", [`CHECK_IN` *(chèn lượt vào mới)*], "I", "1", "1.250", "3.500"),
  ),
  tot-q: "6.586.984",
  tot-avg: "8.233.730.000",
  tot-peak: "23.054.444.000",
  note: [Tần suất rất cao (`3.500` lượt/giờ cao điểm) với yêu cầu phản hồi `< 50 ms`. Trên lược đồ quan hệ thuần có hai điểm nghẽn quét toàn bảng: bước 4 quét `6,42 triệu` dòng `CHECK_IN` để kiểm tra lượt mở (`MaHV`, `ThoiGianRa IS NULL` — đã được giải quyết ngay từ tầng DDL Baseline bằng `UX_CHECK_IN_LuotMo` ở Mục 5.5.1) và bước 5 quét `163.872` dòng `HOA_DON` theo `(MaHV, TrangThai)` (được giải quyết bằng `I1` ở Mục 5.5.2.1), đồng thời cần giữ nhẹ thao tác ghi trên `CHECK_IN` và `GOI_DA_MUA`.],
)

// ============================================================================
// 2. KB2 — Tra lượt đang mở và Check-out
// ============================================================================
#qform(
  code: "KB2",
  title: [Tra cứu lượt check-in đang mở toàn chuỗi và ghi nhận Check-out (`usp_CheckIn_TraLuotMo`, `usp_CheckIn_CheckOut`)],
  freq-avg: [Trung bình: 1.875 lần tra/giờ & 1.250 lần đóng/giờ (30.000 tra + 20.000 đóng/ngày)],
  freq-peak: [Cao điểm: 5.250 lần tra/giờ & 3.500 lần đóng/giờ (từ 17h–20h, Thứ 2 đến Chủ nhật)],
  sql: ```sql
-- Bước 1 (KB2a): Tra lượt đang mở trên toàn hệ thống
SELECT MaCheckIn, MaCN, ThoiGianVao
FROM dbo.CHECK_IN
WHERE MaHV = @MaHV AND ThoiGianRa IS NULL;

-- Bước 2 (KB2b): Đóng lượt chống ghi lặp
UPDATE dbo.CHECK_IN
SET ThoiGianRa = @ThoiGianRa
WHERE MaCheckIn = @MaCheckIn
  AND MaHV = @MaHV
  AND ThoiGianRa IS NULL
  AND ThoiGianVao <= @ThoiGianRa;
```,
  dieu-kien: [`MaHV = @MaHV`, `ThoiGianRa IS NULL`, `MaCheckIn = @MaCheckIn`, `ThoiGianVao <= @ThoiGianRa`],
  ket: [Không],
  sx: [Không],
  gom-nhom: [Không],
  ham: [Không],
  cap-nhat: [`CHECK_IN.ThoiGianRa`],
  graph: "figures/ap_kb2.svg",
  rows: (
    ("1", [`CHECK_IN` *(tra lượt mở toàn chuỗi theo `MaHV`)*], "R", "6.423.103", "12.043.318.125", "33.721.290.750"),
    ("2", [`CHECK_IN` *(cập nhật `ThoiGianRa` theo PK `MaCheckIn`)*], "U", "1", "1.250", "3.500"),
  ),
  tot-q: "6.423.104",
  tot-avg: "12.043.319.375",
  tot-peak: "33.721.294.250",
  note: [Truy vấn có tần suất lớn nhất hệ thống (`5.250` lượt tra/giờ cao điểm) và chỉ lọc theo `(MaHV, ThoiGianRa IS NULL)`, không chứa điều kiện ngày `ThoiGianVao`. Số lượt đang mở tại một thời điểm rất nhỏ so với `6,42 triệu` dòng lịch sử. Do đó cần truy xuất nhanh riêng tập lượt mở (đã cài sẵn `UX_CHECK_IN_LuotMo` từ DDL Baseline ở Mục 5.5.1, giảm còn `4–11` LR ở Mục 5.6), đồng thời giữ nhẹ thao tác cập nhật `ThoiGianRa` khi check-out.],
)

// ============================================================================
// 3. KB3.1 — Đặt lịch hẹn PT 1-1
// ============================================================================
#qform(
  code: "KB3.1",
  title: [Đặt lịch hẹn PT 1-1 mới, kiểm tra công tác, chống đặt trùng và trừ 1 buổi (`dbo.usp_LichHenPT_DatLich`)],
  freq-avg: [Trung bình: 25 lần/giờ (400 lượt/ngày trên 16 giờ mở cửa)],
  freq-peak: [Cao điểm: 67 lần/giờ (từ 17h–20h, Thứ 2 đến Chủ nhật)],
  sql: ```sql
-- SQL rút gọn từ dbo.usp_LichHenPT_DatLich (kiểm @NgayGioTap > @Now, đúng đầu giờ)
SELECT ChucVu, TrangThaiLamViec
FROM NHAN_VIEN WITH (UPDLOCK, HOLDLOCK) WHERE MaNV = @MaPT;
SELECT TrangThai FROM HOI_VIEN WITH (UPDLOCK, HOLDLOCK) WHERE MaHV = @MaHV;
SELECT TrangThai, GioMoCua, GioDongCua FROM CHI_NHANH WHERE MaCN = @MaCN;
IF NOT EXISTS (SELECT 1 FROM CHI_NHANH_DICH_VU WHERE MaCN = @MaCN AND MaDV = 'PT')
  THROW 52011, N'CN không có dịch vụ PT', 1;
-- Kiểm ca 60p nằm trọn trong [GioMoCua, GioDongCua] (#52012)
SELECT gdm.SoBuoiConLai, gdm.NgayHetHan, gdv.ThoiHanThang, hd.MaHV
FROM GOI_DA_MUA gdm WITH (UPDLOCK, HOLDLOCK)
JOIN HOA_DON hd      ON hd.MaHD  = gdm.MaHD
JOIN GOI_DICH_VU gdv ON gdv.MaGoi = gdm.MaGoi
WHERE gdm.MaGoiDaMua = @MaGDM AND hd.MaHV = @MaHV AND gdv.MaDV = 'PT'
  AND gdm.SoBuoiConLai > 0 AND @NgayGioTap < COALESCE(gdm.NgayHetHan, ...);
SELECT 1 FROM LICH_SU_CONG_TAC
WHERE MaNV = @MaPT AND MaCN = @MaCN
  AND TuLuc <= @NgayGioTap AND (DenLuc IS NULL OR @NgayGioTap < DenLuc);
-- 2 câu EXISTS kiểm trùng HLV & Hội viên (TrangThai = N'Đã đặt')
INSERT INTO LICH_HEN_PT VALUES (@MaLH,@MaHV,@MaPT,@MaCN,@MaGDM,@Gio,N'Đã đặt',NULL,NULL);
UPDATE gdm SET SoBuoiConLai = SoBuoiConLai - 1, TrangThai = N'Đang hiệu lực',
  NgayKichHoat = COALESCE(NgayKichHoat, @Now), NgayHetHan = COALESCE(NgayHetHan, ...)
FROM GOI_DA_MUA gdm JOIN GOI_DICH_VU gdv ON gdv.MaGoi = gdm.MaGoi
WHERE gdm.MaGoiDaMua = @MaGDM AND gdm.SoBuoiConLai > 0;
```,
  dieu-kien: [`MaNV = @MaPT`, `MaHV`, `MaCN`, `(MaCN, 'PT')`, `MaGoiDaMua`, `SoBuoiConLai > 0`, `@NgayGioTap > @Now`, giờ mở cửa, `TuLuc <= @Gio < DenLuc`, `TrangThai = N'Đã đặt'`],
  ket: [`GOI_DA_MUA → HOA_DON`; `GOI_DA_MUA → GOI_DICH_VU` *(các bảng còn lại tra theo PK/EXISTS, không đọc `DICH_VU`)*],
  sx: [Không],
  gom-nhom: [Không],
  ham: [`COALESCE()`, `DATEADD()`, `DATEDIFF()`, `CAST()`, `EXISTS`, `@@ROWCOUNT`],
  cap-nhat: [Chèn `LICH_HEN_PT`; cập nhật `GOI_DA_MUA` (`SoBuoiConLai`, `TrangThai`, `NgayKichHoat`, `NgayHetHan`)],
  graph: "figures/ap_kb31.svg",
  rows: (
    ("1–7", [7 bảng nền (`NHAN_VIEN`, `HOI_VIEN`, `CHI_NHANH`, `CHI_NHANH_DICH_VU`, `GOI_DA_MUA`, `HOA_DON`, `GOI_DICH_VU`)], "R", "7", "175", "469"),
    ("8", [`LICH_SU_CONG_TAC` *(tìm theo `(MaNV, TuLuc)`)*], "R", "1 – 4", "25 – 100", "67 – 268"),
    ("9", [`LICH_HEN_PT` *(2 câu `EXISTS` kiểm trùng HLV & HV)*], "R", "320.122", "8.003.050", "21.448.174"),
    ("10", [`LICH_HEN_PT` *(chèn lịch hẹn mới)*], "I", "1", "25", "67"),
    ("11", [`GOI_DA_MUA` *(trừ 1 buổi & kích hoạt gói)*], "U", "1", "25", "67"),
  ),
  tot-q: "320.132 – 320.135",
  tot-avg: "8.003.300 – 8.003.375",
  tot-peak: "21.448.844 – 21.449.045",
  note: [Trên lược đồ quan hệ thuần, điểm nghẽn tập trung ở bước 9: hai câu `EXISTS` phải quét `160.061` dòng `LICH_HEN_PT` mỗi câu để kiểm trùng lịch `Đã đặt` cho HLV và hội viên, đồng thời có rủi ro đặt trùng (*overbooking*) khi chạy song song. Giải pháp là 2 Filtered Unique Index trên `(MaPT, NgayGioTap)` và `(MaHV, NgayGioTap)` lọc `TrangThai = N'Đã đặt'` — đã cài sẵn ngay từ DDL Baseline (`db/01_schema.sql`, Mục 5.5.1), đưa chi phí kiểm trùng thực đo xuống `2` LR / `0 ms` ở Mục 5.6.4.],
)

// ============================================================================
// 4. KB3.2 — Hoàn thành / Hủy lịch hẹn PT
// ============================================================================
#qform(
  code: "KB3.2",
  title: [Chuyển trạng thái lịch hẹn PT (Hoàn thành / Hủy), hoàn 1 buổi nếu thỏa `RB13` và đóng gói hết buổi (`dbo.usp_LichHenPT_ChuyenTrangThai`)],
  freq-avg: [Trung bình: 25 lần/giờ (400 lượt/ngày; ước tính ~15% hủy hoàn buổi; ~10% là buổi cuối của gói)],
  freq-peak: [Cao điểm: 67 lần/giờ (từ 17h–20h, Thứ 2 đến Chủ nhật)],
  sql: ```sql
-- SQL rút gọn từ dbo.usp_LichHenPT_ChuyenTrangThai
SELECT @MaGDM = MaGoiDaMua FROM dbo.LICH_HEN_PT WHERE MaLichHen = @MaLichHen;
-- Khóa GOI_DA_MUA trước LICH_HEN_PT (tránh deadlock với KB8)
SELECT TrangThai FROM dbo.GOI_DA_MUA WITH (UPDLOCK, HOLDLOCK)
WHERE MaGoiDaMua = @MaGDM AND TrangThai <> N'Đã hủy';
SELECT NgayGioTap, TrangThai FROM dbo.LICH_HEN_PT WITH (UPDLOCK, HOLDLOCK)
WHERE MaLichHen = @MaLichHen AND MaGoiDaMua = @MaGDM;
UPDATE dbo.LICH_HEN_PT
SET TrangThai   = @TrangThaiMoi,
    ThoiDiemHuy = CASE WHEN @TrangThaiMoi = N'Hủy' THEN @Now ELSE NULL END
WHERE MaLichHen = @MaLichHen AND TrangThai = N'Đã đặt';
IF @@ROWCOUNT = 1 AND @DuDieuKienHoanBuoi = 1
  UPDATE gdm SET gdm.SoBuoiConLai = gdm.SoBuoiConLai + 1
  FROM dbo.GOI_DA_MUA gdm JOIN dbo.GOI_DICH_VU gdv ON gdv.MaGoi = gdm.MaGoi
  WHERE gdm.MaGoiDaMua = @MaGDM AND gdm.SoBuoiConLai < gdv.SoBuoi;
ELSE IF @@ROWCOUNT = 1 AND @DuDieuKienHoanBuoi = 0 -- Bước 6b: buổi cuối hết lịch đặt
  UPDATE dbo.GOI_DA_MUA SET TrangThai = N'Hết hạn'
  WHERE MaGoiDaMua = @MaGDM AND TrangThai = N'Đang hiệu lực' AND SoBuoiConLai = 0
    AND NOT EXISTS (SELECT 1 FROM dbo.LICH_HEN_PT
                    WHERE MaGoiDaMua = @MaGDM AND TrangThai = N'Đã đặt');
```,
  dieu-kien: [`MaLichHen`, `MaGoiDaMua`, `TrangThai = N'Đã đặt'`, `TrangThai <> N'Đã hủy'`, `SoBuoiConLai < gdv.SoBuoi`, `SoBuoiConLai = 0` (bước 6b)],
  ket: [`GOI_DA_MUA.MaGoi = GOI_DICH_VU.MaGoi` *(khi hoàn buổi)*],
  sx: [Không],
  gom-nhom: [Không],
  ham: [`CASE WHEN`, `DATEADD()`, `NOT EXISTS`, `@@ROWCOUNT`],
  cap-nhat: [`LICH_HEN_PT` (`TrangThai`, `ThoiDiemHuy`); `GOI_DA_MUA` (`SoBuoiConLai`, `TrangThai`)],
  graph: "figures/ap_kb32.svg",
  compact: true,
  rows: (
    ("1", [`LICH_HEN_PT` *(PK seek + khóa cập nhật)*], "R", "1", "25", "67"),
    ("2", [`GOI_DA_MUA` *(PK seek khóa gói trước lịch)*], "R", "1", "25", "67"),
    ("3", [`LICH_HEN_PT` *(cập nhật `TrangThai`, `ThoiDiemHuy`)*], "U", "1", "25", "67"),
    ("4", [`GOI_DICH_VU` *(PK seek lấy `SoBuoi` khi hoàn buổi)*], "R", "0 – 1", "0 – 25", "0 – 67"),
    ("5", [`GOI_DA_MUA` *(hoàn 1 buổi khi thỏa `RB13`)*], "U", "0 – 1", "0 – 25", "0 – 67"),
    ("6", [`GOI_DA_MUA` + `LICH_HEN_PT` *(bước 6b: `NOT EXISTS` theo `MaGoiDaMua` khi `SoBuoiConLai = 0`)*], "R, U*", "0 – 160.062*", [*(buổi cuối)*], [*(buổi cuối)*]),
  ),
  total-label: "Tổng cộng truy xuất (Nhánh thường)",
  tot-q: "3 – 5",
  tot-avg: "75 – 125",
  tot-peak: "201 – 335",
  note: [Ở nhánh thông thường (`SoBuoiConLai > 0`), toàn bộ thao tác đi trực tiếp qua khóa chính (`3–5` dòng/lần). Riêng ở buổi cuối của gói (`SoBuoiConLai = 0`), bước 6b đánh giá `NOT EXISTS` trên `LICH_HEN_PT` theo `(MaGoiDaMua, TrangThai = N'Đã đặt')`; do không đánh index `MaGoiDaMua` (tránh *write penalty* cho `KB3.1`), nhánh phụ này quét `LICH_HEN_PT` (~`2.140` LR theo phép đo đối chứng `KB8` ở Mục 5.6.4, chưa tách đo riêng trong `FL-17`). Trọng tâm vẫn là thứ tự khóa `GOI_DA_MUA → LICH_HEN_PT` chống deadlock với `KB8`.],
)

// ============================================================================
// 5. KB3.3* — Chuyển giao lịch hẹn PT sang HLV khác
// ============================================================================
#qform(
  code: "KB3.3*",
  title: [Chuyển giao lịch hẹn PT đang ở trạng thái Đã đặt sang HLV khác cùng chi nhánh (`dbo.usp_LichHenPT_ChuyenGiaoPT`)],
  freq-avg: [Trung bình: 60 lần/tháng (50–80 lần/tháng khi điều chuyển hoặc nghỉ việc PT)],
  freq-peak: [Cao điểm: 80 lần/tháng (đợt thay đổi nhân sự đầu/cuối tháng)],
  sql: ```sql
SELECT ChucVu, TrangThaiLamViec
FROM dbo.NHAN_VIEN WITH (UPDLOCK, HOLDLOCK)
WHERE MaNV = @PTMoi AND ChucVu = N'HLV' AND TrangThaiLamViec = N'Đang làm';

SELECT MaCN, MaPT, NgayGioTap, TrangThai
FROM dbo.LICH_HEN_PT WHERE MaLichHen = @MaLichHen;

SELECT 1 FROM dbo.LICH_SU_CONG_TAC
WHERE MaNV = @PTMoi AND MaCN = @MaCN
  AND TuLuc <= @NgayGioTap AND (DenLuc IS NULL OR @NgayGioTap < DenLuc);

IF EXISTS (SELECT 1 FROM dbo.LICH_HEN_PT
           WHERE MaPT = @PTMoi AND NgayGioTap = @NgayGioTap
             AND TrangThai = N'Đã đặt') THROW 52058, N'Trùng lịch', 1;

UPDATE dbo.LICH_HEN_PT SET MaPT = @PTMoi
WHERE MaLichHen = @MaLichHen AND TrangThai = N'Đã đặt';
```,
  dieu-kien: [`MaNV = @PTMoi`, `ChucVu = N'HLV'`, `TrangThaiLamViec = N'Đang làm'`, `MaLichHen`, `MaCN`, `TuLuc <= @Gio < DenLuc`, `MaPT = @PTMoi`, `TrangThai = N'Đã đặt'`],
  ket: [Không *(truy xuất tuần tự theo khóa và điều kiện)*],
  sx: [Không],
  gom-nhom: [Không],
  ham: [`EXISTS`],
  cap-nhat: [`LICH_HEN_PT.MaPT` *(không trừ thêm buổi — `RB11`/`RB12`)*],
  graph: "figures/ap_kb33.svg",
  avg-col: "TB/tháng",
  peak-col: "CĐ/tháng",
  rows: (
    ("1", [`NHAN_VIEN` *(tìm theo PK + khóa PT mới)*], "R", "1", "60", "80"),
    ("2", [`LICH_HEN_PT` *(tìm theo PK lịch cần chuyển)*], "R", "1", "60", "80"),
    ("3", [`LICH_SU_CONG_TAC` *(tìm theo `(MaNV, TuLuc)`)*], "R", "1 – 4", "60 – 240", "80 – 320"),
    ("4", [`LICH_HEN_PT` *(kiểm trùng ca của PT mới)*], "R", "160.061", "9.603.660", "12.804.880"),
    ("5", [`LICH_HEN_PT` *(cập nhật `MaPT` mới)*], "U", "1", "60", "80"),
  ),
  tot-q: "160.065 – 160.068",
  tot-avg: "9.603.900 – 9.604.080",
  tot-peak: "12.805.200 – 12.805.440",
  note: [Tương tự `KB3.1`, trên lược đồ quan hệ thuần bước 4 quét toàn bảng `LICH_HEN_PT` theo `(MaPT, NgayGioTap, TrangThai = N'Đã đặt')`. Trên thực tế, kịch bản này hưởng lợi trực tiếp từ `UX_LICH_HEN_PT_CaHLV` đã cài sẵn ở DDL Baseline (Mục 5.5.1) mà không cần cấu trúc bổ sung riêng.],
)

// ============================================================================
// 6. KB4.1 — Tính hoa hồng & tổng thu nhập tháng PT
// ============================================================================
#qform(
  code: "KB4.1",
  title: [Tổng hợp số buổi dạy, hoa hồng PT theo chi nhánh và tổng thu nhập tháng (`dbo.usp_PT_TinhHoaHongThang`)],
  freq-avg: [Trung bình: 1 lần/tháng (chốt lương cuối tháng, ngoài giờ cao điểm)],
  freq-peak: [Cao điểm: 1 lần/tháng (bộ benchmark tháng 11/2026: `12.708` buổi hoàn thành trên `97` HLV đang làm, `49` HLV có buổi dạy)],
  sql: ```sql
-- SQL rút gọn từ dbo.usp_PT_TinhHoaHongThang (khai báo #HoaHongCN PK (MaPT, MaCN))
INSERT INTO #HoaHongCN (MaPT, MaCN, SoBuoiCN, HoaHongCN)
SELECT lh.MaPT, lh.MaCN, COUNT(*) AS SoBuoiCN,
       SUM(CAST(0.30 * (CAST(ct.SoLuong AS BIGINT) * ct.DonGiaChot - ct.GiamGiaDong)
                / gdv.SoBuoi AS DECIMAL(19,2))) AS HoaHongCN
FROM dbo.LICH_HEN_PT lh
JOIN dbo.GOI_DA_MUA gdm      ON gdm.MaGoiDaMua = lh.MaGoiDaMua
JOIN dbo.GOI_DICH_VU gdv     ON gdv.MaGoi = gdm.MaGoi
JOIN dbo.CHI_TIET_HOA_DON ct ON ct.MaHD = gdm.MaHD AND ct.MaDong = gdm.MaDong
WHERE lh.TrangThai = N'Đã hoàn thành'
  AND lh.NgayGioTap >= @DauThang AND lh.NgayGioTap < @DauThangSau
GROUP BY lh.MaPT, lh.MaCN;

SELECT nv.MaNV, nv.HoTen, nv.LuongCoBan,
       COALESCE(SUM(hh.SoBuoiCN), 0) AS TongBuoiThang,
       CAST(nv.LuongCoBan AS DECIMAL(19,2)) + COALESCE(SUM(hh.HoaHongCN), 0) AS TongThuNhapThang
FROM dbo.NHAN_VIEN nv LEFT JOIN #HoaHongCN hh ON hh.MaPT = nv.MaNV
WHERE (nv.ChucVu = N'HLV' AND nv.TrangThaiLamViec = N'Đang làm')
   OR hh.MaPT IS NOT NULL
GROUP BY nv.MaNV, nv.HoTen, nv.LuongCoBan ORDER BY nv.MaNV;
```,
  dieu-kien: [`lh.TrangThai = N'Đã hoàn thành'`, `lh.NgayGioTap ∈ [@DauThang, @DauThangSau)`, `nv.ChucVu = N'HLV'` hoặc có buổi],
  ket: [`lh → gdm → (gdv, ct)`; `#HoaHongCN → (CHI_NHANH, NHAN_VIEN)`],
  sx: [`hh.MaPT, hh.MaCN` (Tầng 1); `nv.MaNV` (Tầng 2)],
  gom-nhom: [`(lh.MaPT, lh.MaCN)`; `(nv.MaNV, nv.HoTen, nv.LuongCoBan)`],
  ham: [`COUNT(*)`, `SUM()`, `COALESCE()`, `CAST()`],
  cap-nhat: [Không *(chỉ ghi bảng tạm cục bộ `#HoaHongCN`)*],
  graph: "figures/ap_kb41.svg",
  avg-col: "TB/tháng",
  peak-col: "CĐ/tháng",
  rows: (
    ("1", [`LICH_HEN_PT` *(quét toàn bảng lọc 1 tháng hoàn thành)*], "R", "160.061", "160.061", "160.061"),
    ("2", [`GOI_DA_MUA` *(PK seek cho 12.708 buổi hoàn thành)*], "R", "12.708", "12.708", "12.708"),
    ("3", [`GOI_DICH_VU` *(Hash Join danh mục gói)*], "R", "8", "8", "8"),
    ("4", [`CHI_TIET_HOA_DON` *(PK seek đơn giá/giảm giá)*], "R", "12.708", "12.708", "12.708"),
    ("5", [`NHAN_VIEN` *(quét lọc HLV & lương cơ bản)*], "R", "135", "135", "135"),
    ("6", [`CHI_NHANH` *(lấy `TenCN` cho bảng chi tiết)*], "R", "12", "12", "12"),
  ),
  tot-q: "185.632",
  tot-avg: "185.632",
  tot-peak: "185.632",
  note: [Bước 1 quét toàn bộ `160.061` dòng `LICH_HEN_PT` dù chỉ cần `12.708` buổi `Đã hoàn thành` trong 1 tháng (`~7,9%` bảng). Ngoài `NgayGioTap` và `MaPT`, truy vấn chỉ cần thêm `MaCN` và `MaGoiDaMua` để nối sang gói mua. Cần đường truy xuất theo khoảng thời gian riêng cho tập `Đã hoàn thành` để không ảnh hưởng luồng đặt lịch mới `KB3.1`.],
)

// ============================================================================
// 7. KB4.2 — Điều chuyển nhân sự
// ============================================================================
#qform(
  code: "KB4.2",
  title: [Điều chuyển nhân sự giữa các chi nhánh, kiểm lịch tồn đọng và đóng/mở đợt công tác (`dbo.usp_NhanVien_DieuChuyenChiNhanh`)],
  freq-avg: [Trung bình: 8 lần/tháng (5–10 lần/tháng trên toàn hệ thống)],
  freq-peak: [Cao điểm: 10 lần/tháng (gồm ~2–3 lượt điều chuyển HLV/tháng)],
  sql: ```sql
SELECT ChucVu, ChiNhanhHienTai, TrangThaiLamViec
FROM dbo.NHAN_VIEN WITH (UPDLOCK, HOLDLOCK) WHERE MaNV = @MaNV;
SELECT TrangThai FROM dbo.CHI_NHANH WHERE MaCN = @MaCNMoi;

-- Chặn nếu HLV còn lịch Đã đặt tại chi nhánh cũ từ @ThoiDiemChuyen
SELECT TOP (1) 1 FROM dbo.LICH_HEN_PT
WHERE MaPT = @MaNV AND MaCN = @MaCNCu
  AND TrangThai = N'Đã đặt' AND NgayGioTap >= @ThoiDiemChuyen;

SELECT TOP (1) 1 FROM dbo.LICH_SU_CONG_TAC
WHERE MaNV = @MaNV AND DenLuc IS NOT NULL AND DenLuc > @ThoiDiemChuyen;

UPDATE dbo.LICH_SU_CONG_TAC SET DenLuc = @ThoiDiemChuyen
WHERE MaNV = @MaNV AND DenLuc IS NULL AND TuLuc < @ThoiDiemChuyen;
INSERT INTO dbo.LICH_SU_CONG_TAC VALUES (@MaDot,@MaNV,@MaCNMoi,@ThoiDiemChuyen,NULL);
UPDATE dbo.NHAN_VIEN SET ChiNhanhHienTai = @MaCNMoi WHERE MaNV = @MaNV;
UPDATE dbo.CHI_NHANH SET MaNVQuanLy = NULL WHERE MaCN = @MaCNCu AND MaNVQuanLy = @MaNV;
```,
  dieu-kien: [`MaNV`, `MaCN`, `MaPT = @MaNV`, `TrangThai = N'Đã đặt'`, `NgayGioTap >= @ThoiDiemChuyen`, `DenLuc IS NULL / > @ThoiDiemChuyen`],
  ket: [Không],
  sx: [Không],
  gom-nhom: [Không],
  ham: [`TOP (1)`, `@@ROWCOUNT`],
  cap-nhat: [`LICH_SU_CONG_TAC` (đóng cũ + mở mới); `NHAN_VIEN.ChiNhanhHienTai`; `CHI_NHANH.MaNVQuanLy`],
  graph: "figures/ap_kb42.svg",
  avg-col: "TB/tháng",
  peak-col: "CĐ/tháng",
  rows: (
    ("1", [`NHAN_VIEN` *(tìm theo PK + khóa)*], "R", "1", "8", "10"),
    ("2", [`CHI_NHANH` *(tìm theo PK chi nhánh mới)*], "R", "1", "8", "10"),
    ("3", [`LICH_HEN_PT` *(kiểm lịch `Đã đặt` tồn đọng tại CN cũ)*], "R", "160.061", "1.280.488", "1.600.610"),
    ("4", [`LICH_SU_CONG_TAC` *(tìm theo `(MaNV, TuLuc)`)*], "R", "1 – 4", "8 – 32", "10 – 40"),
    ("5", [`LICH_SU_CONG_TAC` *(đóng đợt cũ + chèn đợt mới)*], "U, I", "2", "16", "20"),
    ("6", [`NHAN_VIEN` *(cập nhật `ChiNhanhHienTai`)*], "U", "1", "8", "10"),
    ("7", [`CHI_NHANH` *(gỡ `MaNVQuanLy` nếu là QL CN cũ)*], "U", "0 – 1", "0 – 8", "0 – 10"),
  ),
  tot-q: "160.067 – 160.071",
  tot-avg: "1.280.536 – 1.280.568",
  tot-peak: "1.600.670 – 1.600.710",
  note: [Tần suất rất thấp (`5–10` lần/tháng). Bước 3 quét `LICH_HEN_PT` để kiểm tra lịch tồn đọng theo `(MaPT, MaCN, TrangThai, NgayGioTap)` (trên thực đo `FL-17`, truy vấn vẫn chạy `Clustered Index Scan` `155.020` dòng / `2.075` LR như phân tích ở Mục 5.6.4.1), nhưng chi phí rất nhỏ so với tải hệ thống nên không nên đánh chỉ mục riêng gây chậm cho `KB3.1`. Trọng tâm của kịch bản là bảo đảm mỗi nhân viên chỉ có tối đa một đợt công tác đang mở (`DenLuc IS NULL`, bảo vệ bởi `UX_LICH_SU_CONG_TAC_DotMo`).],
)

// ============================================================================
// 8. KB4.3* — Đối soát lịch sử công tác & chi nhánh buổi tập PT
// ============================================================================
#qform(
  code: "KB4.3*",
  title: [Đối soát định kỳ giữa chi nhánh tổ chức buổi tập PT và đợt công tác lịch sử (`dbo.usp_PT_DoiSoatLichSuCongTac`)],
  freq-avg: [Trung bình: 1 lần/tháng (chạy kiểm toán trước `KB4.1`, ngoài giờ cao điểm)],
  freq-peak: [Cao điểm: 1 lần/tháng (kỳ vọng trả về 0 dòng lệch)],
  sql: ```sql
SELECT lh.MaLichHen, lh.MaPT, nv.HoTen, lh.NgayGioTap,
       lh.MaCN AS MaCN_LichHen, ls.MaCN AS MaCN_CongTac,
       ls.TuLuc, ls.DenLuc
FROM dbo.LICH_HEN_PT lh
JOIN dbo.NHAN_VIEN nv ON nv.MaNV = lh.MaPT
LEFT JOIN dbo.LICH_SU_CONG_TAC ls
  ON ls.MaNV = lh.MaPT
 AND lh.NgayGioTap >= ls.TuLuc
 AND (ls.DenLuc IS NULL OR lh.NgayGioTap < ls.DenLuc)
WHERE lh.TrangThai = N'Đã hoàn thành'
  AND lh.NgayGioTap >= @DauThang
  AND lh.NgayGioTap <  @DauThangSau
  AND (ls.MaCN IS NULL OR ls.MaCN <> lh.MaCN)
ORDER BY lh.MaPT, lh.NgayGioTap;
```,
  dieu-kien: [`lh.TrangThai = N'Đã hoàn thành'`, `lh.NgayGioTap ∈ [@DauThang, @DauThangSau)`, `ls.MaCN IS NULL OR ls.MaCN <> lh.MaCN`],
  ket: [`lh.MaPT = nv.MaNV`; `lh.MaPT = ls.MaNV` và `lh.NgayGioTap ∈ [ls.TuLuc, ls.DenLuc)`],
  sx: [`lh.MaPT`, `lh.NgayGioTap`],
  gom-nhom: [Không],
  ham: [Không],
  cap-nhat: [Không],
  graph: "figures/ap_kb43.svg",
  avg-col: "TB/tháng",
  peak-col: "CĐ/tháng",
  rows: (
    ("1", [`LICH_HEN_PT` *(quét toàn bảng lọc 1 tháng hoàn thành)*], "R", "160.061", "160.061", "160.061"),
    ("2", [`NHAN_VIEN` *(Hash Join lấy `HoTen`)*], "R", "135", "135", "135"),
    ("3", [`LICH_SU_CONG_TAC` *(Hash Join đối chiếu khoảng công tác)*], "R", "148", "148", "148"),
  ),
  tot-q: "160.344",
  tot-avg: "160.344",
  tot-peak: "160.344",
  note: [Truy vấn có cùng điều kiện lọc trên `LICH_HEN_PT` với `KB4.1` (`TrangThai = N'Đã hoàn thành'` và `NgayGioTap` trong 1 tháng). Hai bảng nối `NHAN_VIEN` (`135` dòng) và `LICH_SU_CONG_TAC` (`148` dòng) rất nhỏ, nên chỉ cần dùng chung giải pháp truy xuất theo tháng cho `LICH_HEN_PT` với `KB4.1`.],
)

// ============================================================================
// 9. KB5 — Báo cáo tỷ lệ lấp đầy theo giờ
// ============================================================================
#qform(
  code: "KB5",
  title: [Báo cáo số hội viên hiện diện và tỷ lệ lấp đầy phòng tập tại đầu mỗi giờ mở cửa (`dbo.usp_BaoCao_LapDayTheoGio`)],
  freq-avg: [Trung bình: 1,1 lần/giờ (18 lượt/ngày trên 12 chi nhánh)],
  freq-peak: [Cao điểm: 3 lần/giờ (từ 17h–20h, Thứ 2 đến Chủ nhật)],
  sql: ```sql
WITH KhungGio AS (
  SELECT 6 AS Gio UNION ALL SELECT 7 UNION ALL ... UNION ALL SELECT 21
)
SELECT kg.Gio,
       COUNT(DISTINCT ci.MaHV) AS SoHoiVienHienDien,
       cn.SucChua,
       CAST(COUNT(DISTINCT ci.MaHV) * 100.0 / NULLIF(cn.SucChua, 0)
            AS DECIMAL(5,2)) AS TyLeLapDayPhanTram
FROM KhungGio kg
CROSS JOIN dbo.CHI_NHANH cn
LEFT JOIN dbo.CHECK_IN ci
  ON ci.MaCN = cn.MaCN
 AND ci.ThoiGianVao <= DATEADD(HOUR, kg.Gio, CAST(@NgayBaoCao AS DATETIME2(0)))
 AND (ci.ThoiGianRa IS NULL
      OR ci.ThoiGianRa > DATEADD(HOUR, kg.Gio, CAST(@NgayBaoCao AS DATETIME2(0))))
WHERE cn.MaCN = @MaCN
  AND kg.Gio >= DATEPART(HOUR, cn.GioMoCua)
  AND kg.Gio <  DATEPART(HOUR, cn.GioDongCua)
GROUP BY kg.Gio, cn.SucChua
ORDER BY kg.Gio ASC;
```,
  dieu-kien: [`cn.MaCN = @MaCN`, `ci.MaCN = cn.MaCN`, `ci.ThoiGianVao <= @MocGio`, `ci.ThoiGianRa IS NULL OR > @MocGio`, `kg.Gio ∈ [GioMoCua, GioDongCua)`],
  ket: [`KhungGio CROSS JOIN CHI_NHANH LEFT JOIN CHECK_IN`],
  sx: [`kg.Gio ASC`],
  gom-nhom: [`kg.Gio`, `cn.SucChua`],
  ham: [`COUNT(DISTINCT)`, `DATEADD()`, `DATEPART()`, `CAST()`, `NULLIF()`],
  cap-nhat: [Không],
  graph: "figures/ap_kb5.svg",
  rows: (
    ("1", [`CHI_NHANH` *(tìm theo PK lấy `SucChua`, giờ mở/đóng)*], "R", "1", "1,1", "3"),
    ("2", [`CHECK_IN` *(quét toàn kỳ trộn cả 12 chi nhánh)*], "R", "6.423.103", "7.065.413,3", "19.269.309"),
  ),
  tot-q: "6.423.104",
  tot-avg: "7.065.414,4",
  tot-peak: "19.269.312",
  note: [Đây là truy vấn đọc nặng nhất: điều kiện giữ cả lượt qua đêm (`ThoiGianVao <= @MocGio`, không có cận dưới) và chỉ cần dữ liệu của `1/12` chi nhánh. Khóa gom cụm theo thời gian không tách riêng chi nhánh nên buộc quét trộn cả `6,42 triệu` dòng qua 16 khung giờ. Cần đường truy xuất dẫn đầu theo `(MaCN, ThoiGianVao)` kèm sẵn `ThoiGianRa` và `MaHV` để tránh tra ngược bảng chính.],
)

// ============================================================================
// 10. KB6 — Báo cáo doanh thu ngày & Đối soát cuối ngày
// ============================================================================
#qform(
  code: "KB6",
  title: [Báo cáo doanh thu ngày từ bảng tổng hợp & Đối soát cuối ngày (`usp_BaoCao_DoanhThuNgay`, `usp_DoiSoat_DoanhThuNgay`)],
  freq-avg: [Trung bình: 1,5 lần/giờ đọc cấp CN (24 lượt/ngày) + 5 lượt/tuần toàn chuỗi],
  freq-peak: [Cao điểm: 3 lần/giờ (17h–20h); Đối soát cuối ngày: 1 lần/ngày/CN (22h–23h)],
  sql: ```sql
-- 1. Đọc chính từ bảng tổng hợp (cấp chi nhánh / 30 ngày)
SELECT th.Ngay, cn.TenCN, th.SoHoaDon, th.DoanhThuGoi, th.DoanhThuSP,
       (th.DoanhThuGoi + th.DoanhThuSP) AS TongDoanhThu
FROM dbo.TH_DOANH_THU_NGAY th
JOIN dbo.CHI_NHANH cn ON th.MaCN = cn.MaCN
WHERE th.MaCN = @MaCN AND th.Ngay BETWEEN @TuNgay AND @DenNgay
ORDER BY th.Ngay ASC;

-- 2. Nhánh đối soát cuối ngày từ nguồn (+1 NgayThanhToan, -1 NgayHuy)
WITH SuKien AS (
  SELECT MaHD, CONVERT(date, NgayThanhToan) AS Ngay,  1 AS Dau
  FROM HOA_DON WHERE MaCN=@MaCN AND NgayThanhToan>=@Tu AND NgayThanhToan<@Den
  UNION ALL
  SELECT MaHD, CONVERT(date, NgayHuy), -1
  FROM HOA_DON WHERE MaCN=@MaCN AND NgayThanhToan IS NOT NULL
                 AND NgayHuy>=@Tu AND NgayHuy<@Den
)
SELECT s.Ngay, SUM(s.Dau * ...) FROM SuKien s
JOIN CHI_TIET_HOA_DON d ON d.MaHD = s.MaHD GROUP BY s.Ngay;
-- Sau đó khóa PK (Ngay, MaCN) và UPDATE/INSERT TH_DOANH_THU_NGAY
```,
  dieu-kien: [`th.MaCN = @MaCN`, `th.Ngay BETWEEN @TuNgay AND @DenNgay`; đối soát lọc `NgayThanhToan` và `NgayHuy`],
  ket: [`TH_DOANH_THU_NGAY.MaCN = CHI_NHANH.MaCN`; đối soát: `HOA_DON.MaHD = CHI_TIET_HOA_DON.MaHD`],
  sx: [`th.Ngay ASC` (CN); `TongDoanhThu DESC` (toàn chuỗi)],
  gom-nhom: [`(cn.MaCN, cn.TenCN)` (toàn chuỗi); `Ngay` (đối soát)],
  ham: [`SUM()`, `CASE WHEN`, `COALESCE()`, `CONVERT()`],
  cap-nhat: [`TH_DOANH_THU_NGAY` (`DoanhThuSP`, `DoanhThuGoi`, `SoHoaDon` — chỉ khi đối soát cuối ngày)],
  graph: "figures/ap_kb6.svg",
  rows: (
    ("1", [`TH_DOANH_THU_NGAY` *(đọc chính 30 ngày / 1 CN)*], "R", "30", "45", "90"),
    ("2", [`CHI_NHANH` *(PK seek lấy `TenCN`)*], "R", "1", "1,5", "3"),
    ("3", [`HOA_DON` *(chỉ nhánh đối soát cuối ngày / đối chứng)*], "R*", "163.872", [*(cuối ngày)*], [*(cuối ngày)*]),
    ("4", [`CHI_TIET_HOA_DON` *(đối soát ~125 HĐ/ngày/CN)*], "R*", "175", [*(cuối ngày)*], [*(cuối ngày)*]),
    ("5", [`TH_DOANH_THU_NGAY` *(upsert cuối ngày theo PK)*], "I/U*", "1", [*(cuối ngày)*], [*(cuối ngày)*]),
  ),
  total-label: "Tổng cộng truy xuất (Đọc chính)",
  tot-q: "31",
  tot-avg: "46,5",
  tot-peak: "93",
  note: [Báo cáo thường ngày chỉ đọc `30` dòng từ bảng tổng hợp `TH_DOANH_THU_NGAY` (`4.380` dòng) thay vì quét lại `163.872` hóa đơn và `226.690` dòng chi tiết. Nhánh đọc từ `HOA_DON` chỉ chạy khi đối soát cuối ngày, nên không cần thêm chỉ mục ngày trên `HOA_DON` để tránh làm nặng chi phí ghi cho `KB7`.],
)

// ============================================================================
// 11. KB7 — Thanh toán hóa đơn nguyên tử
// ============================================================================
#qform(
  code: "KB7",
  title: [Thanh toán hóa đơn nguyên tử (trừ tồn, cấp gói, điểm, tổng hợp) và chống xử lý lặp (`dbo.usp_ThanhToanHoaDon`)],
  freq-avg: [Trung bình: 94 lần/giờ (1.500 hóa đơn/ngày; TB 2 dòng/HĐ; 90% có hội viên)],
  freq-peak: [Cao điểm: 200 lần/giờ (từ 17h–20h, 3–4 hóa đơn/phút)],
  sql: ```sql
SELECT @MaCN=MaCN, @MaHV=MaHV, @TrangThai=TrangThai
FROM HOA_DON WITH (UPDLOCK, HOLDLOCK) WHERE MaHD = @MaHD;
-- Nếu đã thanh toán: trả kết quả cũ (chống lặp) rồi RETURN
SELECT DiemHienCo, HangHoiVien, ChiTieu12Thang
FROM HOI_VIEN WITH (UPDLOCK, HOLDLOCK) WHERE MaHV = @MaHV;
SELECT MaDong, LoaiDong, MaSP, MaGoi, SoLuong, DonGiaChot, GiamGiaDong
FROM CHI_TIET_HOA_DON WHERE MaHD = @MaHD;
UPDATE CHI_TIET_HOA_DON SET GiamGiaDong = @GiamHang + @GiamDiem
WHERE MaHD = @MaHD AND MaDong = @MaDong;
UPDATE TON_KHO SET SoLuongTon = SoLuongTon - @SL
WHERE MaCN = @MaCN AND MaSP = @MaSP AND SoLuongTon >= @SL;
-- Gói PT/Spa: kiểm CHI_NHANH_DICH_VU(MaCN, MaDV), không có thì lỗi 51009
INSERT GOI_DA_MUA(...) SELECT ... FROM GOI_DICH_VU WHERE MaGoi = @MaGoi;
INSERT LICH_SU_DIEM(...) VALUES (...); -- MaYeuCau = 'TT-' + MaHD + '-DUNG'/'-TICH', UNIQUE
UPDATE HOI_VIEN SET DiemHienCo=..., ChiTieu12Thang+=@CT, HangHoiVien=... WHERE MaHV=@MaHV;
-- Upsert TH_CHI_TIEU_NGAY(MaHV, Ngay) & TH_DOANH_THU_NGAY(Ngay, MaCN)
UPDATE HOA_DON SET TrangThai=N'Đã thanh toán', NgayThanhToan=@Now WHERE MaHD=@MaHD;
-- Trả kết quả tổng hợp kèm biến động điểm của hóa đơn:
SELECT h.*, d.Loai, d.SoDiem FROM HOA_DON h
LEFT JOIN LICH_SU_DIEM d ON d.MaHD = h.MaHD WHERE h.MaHD = @MaHD;
```,
  dieu-kien: [`MaHD`, `TrangThai = N'Chờ thanh toán'`, `MaHV`, `(MaCN, MaSP)`, `SoLuongTon >= @SL`, `MaGoi`, `(MaHV, Ngay)`, `(Ngay, MaCN)`, `d.MaHD = h.MaHD`],
  ket: [`HOA_DON LEFT JOIN LICH_SU_DIEM` theo `MaHD`; các bảng nối tuần tự qua khóa],
  sx: [Duyệt `TON_KHO` theo `(MaCN, MaSP)` tăng dần chống deadlock],
  gom-nhom: [Không],
  ham: [`FLOOR()`, `SUM()`, `CASE WHEN`, `DATEADD()`, `@@ROWCOUNT`],
  cap-nhat: [`CHI_TIET_HOA_DON` (`GiamGiaDong`), `TON_KHO`, `GOI_DA_MUA` (I), `LICH_SU_DIEM` (I), `HOI_VIEN`, `TH_CHI_TIEU_NGAY`, `TH_DOANH_THU_NGAY`, `HOA_DON`],
  graph: "figures/ap_kb7.svg",
  graph-height: 4.0cm,
  compact: true,
  rows: (
    ("1", [`HOA_DON` *(khóa PK `UPDLOCK`, kiểm trạng thái Chờ)*], "R", "1", "94", "200"),
    ("2", [`HOI_VIEN` *(khóa PK, 90% hóa đơn có hội viên)*], "R", "0,9", "84,6", "180"),
    ("3", [`CHI_TIET_HOA_DON` *(seek `PK (MaHD, MaDong)`)*], "R", "2", "188", "400"),
    ("4", [`CHI_TIET_HOA_DON` *(ghi `GiamGiaDong` từng dòng)*], "U", "2", "188", "400"),
    ("5", [`TON_KHO` *(cập nhật trừ tồn nguyên tử)*], "U", "1,33", "125", "266"),
    ("6", [`CHI_NHANH_DICH_VU` *(PK seek, kiểm dịch vụ PT/Spa của gói)*], "R", "0,67", "63", "134"),
    ("7", [`GOI_DICH_VU` *(PK seek thời hạn, số buổi)*], "R", "0,67", "63", "134"),
    ("8", [`GOI_DA_MUA` *(chèn gói mới chưa kích hoạt)*], "I", "0,67", "63", "134"),
    ("9", [`LICH_SU_DIEM` *(chèn bút toán dùng/tích điểm)*], "I", "0,97", "91,2", "194"),
    ("10", [`HOI_VIEN` *(cập nhật điểm, chi tiêu, nâng hạng)*], "U", "0,9", "84,6", "180"),
    ("11", [`TH_CHI_TIEU_NGAY` *(upsert chi tiêu ngày)*], "I/U", "0,9", "84,6", "180"),
    ("12", [`TH_DOANH_THU_NGAY` *(upsert doanh thu ngày — hot row)*], "I/U", "1", "94", "200"),
    ("13", [`HOA_DON` *(chốt trạng thái Đã thanh toán)*], "U", "1", "94", "200"),
    ("14", [`LICH_SU_DIEM` *(đọc biến động điểm của hóa đơn theo `MaHD`)*], "R", "174.086", "16.364.084", "34.817.200"),
  ),
  tot-q: "174.100,01",
  tot-avg: "16.365.401",
  tot-peak: "34.820.002",
  note: [13/14 bước đã đi trực tiếp qua khóa chính, riêng bước 14 quét toàn bộ `174.086` dòng `LICH_SU_DIEM` theo `MaHD` ở mọi lượt thanh toán (`200` lần/giờ cao điểm). Cần đường truy xuất nhanh theo `MaHD` trên `LICH_SU_DIEM`, đồng thời đặt bước cập nhật `TH_DOANH_THU_NGAY` ở cuối giao dịch để rút ngắn thời gian giữ khóa dòng nóng `(Ngay, MaCN)`.],
)

// ============================================================================
// 12. KB8 — Hủy hóa đơn đã thanh toán trong 7 ngày
// ============================================================================
#qform(
  code: "KB8",
  title: [Hủy hóa đơn đã thanh toán trong vòng 7 ngày (hoàn tồn, hủy gói & lịch PT, đảo điểm/doanh thu) (`dbo.usp_HuyHoaDonDaThanhToan`)],
  freq-avg: [Trung bình: 1 lần/giờ (15 hóa đơn/ngày ≈ 1% tổng hóa đơn)],
  freq-peak: [Cao điểm: 3 lần/giờ (quản lý chi nhánh xử lý tập trung cuối ca)],
  sql: ```sql
SELECT @MaCN=MaCN, @MaHV=MaHV, @NgayTT=CAST(NgayThanhToan AS date)
FROM HOA_DON WITH (UPDLOCK, HOLDLOCK)
WHERE MaHD=@MaHD AND TrangThai=N'Đã thanh toán'
  AND @Now <= DATEADD(day, 7, NgayThanhToan);
-- Người hủy phải là quản lý đang làm tại chi nhánh của hóa đơn (lỗi 51023)
SELECT 1 FROM NHAN_VIEN WHERE MaNV = @MaNVQuanLy AND ChucVu = N'Quản lý chi nhánh'
  AND TrangThaiLamViec = N'Đang làm' AND ChiNhanhHienTai = @MaCN;
-- Khóa HOI_VIEN, khóa toàn bộ GOI_DA_MUA của HĐ, kiểm gói chưa dùng
IF EXISTS (SELECT 1 FROM CHECK_IN c JOIN GOI_DA_MUA g ON c.MaGoiDaMua=g.MaGoiDaMua
           WHERE g.MaHD = @MaHD)
OR EXISTS (SELECT 1 FROM LICH_HEN_PT l JOIN GOI_DA_MUA g ON l.MaGoiDaMua=g.MaGoiDaMua
           WHERE g.MaHD = @MaHD AND l.TrangThai = N'Đã hoàn thành')
  THROW 51026, N'Gói đã sử dụng, không được hủy', 1;
UPDATE TON_KHO SET SoLuongTon = SoLuongTon + @SL WHERE MaCN = @MaCN AND MaSP = @MaSP;
UPDATE GOI_DA_MUA SET TrangThai = N'Đã hủy' WHERE MaHD = @MaHD;
UPDATE l SET TrangThai = N'Hủy', ThoiDiemHuy = @Now
FROM LICH_HEN_PT l JOIN GOI_DA_MUA g ON l.MaGoiDaMua = g.MaGoiDaMua
WHERE g.MaHD = @MaHD AND l.TrangThai = N'Đã đặt';
-- Đọc LICH_SU_DIEM theo MaHD để hoàn/thu hồi, cập nhật HOI_VIEN,
-- trừ TH_CHI_TIEU_NGAY ngày gốc, ghi giảm TH_DOANH_THU_NGAY ngày hủy, chốt HOA_DON.
```,
  dieu-kien: [`MaHD`, `TrangThai = N'Đã thanh toán'`, hạn 7 ngày, `MaNV`, `ChucVu`, `ChiNhanhHienTai = @MaCN`, `g.MaHD = @MaHD`, `l.TrangThai`, `LICH_SU_DIEM.MaHD`],
  ket: [`CHECK_IN.MaGoiDaMua = GOI_DA_MUA.MaGoiDaMua`; `LICH_HEN_PT.MaGoiDaMua = GOI_DA_MUA.MaGoiDaMua`],
  sx: [Khóa `GOI_DA_MUA` theo PK, rồi `TON_KHO` theo `(MaCN, MaSP)`, đều tăng dần],
  gom-nhom: [Không],
  ham: [`EXISTS`, `DATEADD()`, `SUM()`, `MIN()` *(điểm thu hồi)*],
  cap-nhat: [`TON_KHO`, `GOI_DA_MUA`, `LICH_HEN_PT`, `LICH_SU_DIEM` (I), `HOI_VIEN`, `TH_CHI_TIEU_NGAY`, `TH_DOANH_THU_NGAY`, `HOA_DON`],
  graph: "figures/ap_kb8.svg",
  graph-height: 4.0cm,
  compact: true,
  rows: (
    ("1", [`HOA_DON` *(khóa PK, kiểm trạng thái & hạn 7 ngày)*], "R", "1", "1", "3"),
    ("2", [`NHAN_VIEN` *(PK seek, kiểm quản lý chi nhánh)*], "R", "1", "1", "3"),
    ("3", [`HOI_VIEN` *(khóa PK, đọc điểm hiện có)*], "R", "0,9", "0,9", "2,7"),
    ("4", [`CHI_TIET_HOA_DON` *(seek theo `MaHD`)*], "R", "2", "2", "6"),
    ("5", [`GOI_DA_MUA` *(seek `UQ (MaHD, MaDong)` & khóa)*], "R", "0,67", "0,67", "2"),
    ("6", [`CHECK_IN` *(kiểm tra `EXISTS` theo `MaGoiDaMua`)*], "R", "6.423.103", "6.423.103", "19.269.309"),
    ("7", [`LICH_HEN_PT` *(kiểm tra `EXISTS` buổi hoàn thành)*], "R", "160.061", "160.061", "480.183"),
    ("8", [`TON_KHO` *(hoàn tồn từng sản phẩm)*], "U", "1,33", "1,33", "4"),
    ("9", [`GOI_DA_MUA` *(cập nhật `Đã hủy`)*], "U", "0,67", "0,67", "2"),
    ("10", [`LICH_HEN_PT` *(hủy các lịch PT `Đã đặt`)*], "U", "0,2", "0,2", "0,6"),
    ("11", [`LICH_SU_DIEM` *(đọc điểm theo `MaHD`)*], "R", "174.086", "174.086", "522.258"),
    ("12", [`LICH_SU_DIEM` *(ghi hoàn điểm dùng & thu hồi điểm tích)*], "I", "1", "1", "3"),
    ("13", [4 bảng đích (`HOI_VIEN`, `TH_CHI_TIEU_NGAY`, `TH_DOANH_THU_NGAY`, `HOA_DON`)], "U", "3,8", "3,8", "11,4"),
  ),
  tot-q: "6.757.262,57",
  tot-avg: "6.757.262,57",
  tot-peak: "20.271.787,7",
  note: [Tần suất thấp (`15` lần/ngày) nhưng giao dịch chạm 11 bảng và giữ khóa trong suốt thời gian chạy. Bước 6 quét `6,42 triệu` dòng `CHECK_IN` là điểm nghẽn lớn nhất, nhưng đánh chỉ mục phụ trên `CHECK_IN` cho tác vụ hiếm gặp sẽ làm chậm `20.000` lượt check-in/ngày. Hướng xử lý ưu tiên là giới hạn khoảng thời gian ngay trong câu lệnh `CHECK_IN` (vì hóa đơn chỉ hủy trong 7 ngày), kết hợp đường đọc nhanh theo `MaHD` trên `LICH_SU_DIEM`.],
)

// ============================================================================
// 13. KB9 — Xét lại hạng hội viên hằng đêm
// ============================================================================
#qform(
  code: "KB9",
  title: [Xét lại tổng chi tiêu 12 tháng trượt và cập nhật/hạ hạng hội viên hằng đêm (`dbo.usp_XetHangHangDem`)],
  freq-avg: [Trung bình: 1 lần/đêm (chạy tự động qua SQL Server Agent lúc 02:00, ngoài giờ mở cửa)],
  freq-peak: [Cao điểm: Không phát sinh trong giờ mở cửa (xử lý 80.000 hội viên theo 16 lô × 5.000)],
  sql: ```sql
WITH CT AS (
  SELECT MaHV, SUM(TongChiTieuHopLe) AS ChiTieu
  FROM dbo.TH_CHI_TIEU_NGAY
  WHERE Ngay > DATEADD(month, -12, @Ngay) AND Ngay <= @Ngay
  GROUP BY MaHV
)
UPDATE h
SET ChiTieu12Thang = ISNULL(ct.ChiTieu, 0),
    HangHoiVien = CASE
      WHEN ISNULL(ct.ChiTieu, 0) >= 50000000 THEN 'Platinum'
      WHEN ISNULL(ct.ChiTieu, 0) >= 20000000 THEN 'Gold'
      ELSE 'Silver' END
FROM dbo.HOI_VIEN h
LEFT JOIN CT ct ON ct.MaHV = h.MaHV
WHERE h.MaHV BETWEEN @LoBatDau AND @LoKetThuc
  AND (h.ChiTieu12Thang <> ISNULL(ct.ChiTieu, 0)
       OR h.HangHoiVien <> CASE ... END);
```,
  dieu-kien: [`Ngay ∈ (@Ngay − 12 tháng, @Ngay]`, `h.ChiTieu12Thang` hoặc `h.HangHoiVien` khác giá trị mới],
  ket: [`HOI_VIEN.MaHV = CT.MaHV` *(LEFT JOIN)*],
  sx: [Không *(tận dụng sẵn thứ tự `PK (MaHV, Ngay)`)*],
  gom-nhom: [`TH_CHI_TIEU_NGAY.MaHV`],
  ham: [`SUM()`, `ISNULL()`, `CASE WHEN`, `DATEADD()`],
  cap-nhat: [`HOI_VIEN` (`ChiTieu12Thang`, `HangHoiVien`)],
  graph: "figures/ap_kb9.svg",
  avg-col: "Mỗi đêm",
  peak-col: "Cao điểm/h",
  rows: (
    ("1", [`TH_CHI_TIEU_NGAY` *(quét `PK (MaHV, Ngay)` cửa sổ 12 tháng)*], "R", "159.964", "159.964", "—"),
    ("2", [`HOI_VIEN` *(quét toàn bộ hồ sơ đối chiếu theo 16 lô)*], "R", "80.000", "80.000", "—"),
    ("3", [`HOI_VIEN` *(cập nhật hội viên đổi chi tiêu / hạ hạng)*], "U", "1.500", "1.500", "—"),
  ),
  tot-q: "241.464",
  tot-avg: "241.464",
  tot-peak: "—",
  note: [Tác vụ chạy ngoài giờ mở cửa (`02:00`), đọc toàn bộ `159.964` dòng `TH_CHI_TIEU_NGAY` trong cửa sổ 12 tháng rồi cập nhật theo lô trên `HOI_VIEN`. Do `PK (MaHV, Ngay)` đã sắp sẵn theo `MaHV`, bước gom nhóm không cần sắp xếp lại; đồng thời cần khóa điều phối để tránh xung đột với giao dịch bán lẻ nếu chạy trễ.],
)

// ============================================================================
// 14. BL-TV1 — Tra cứu hội viên theo SĐT & Lập hóa đơn
// ============================================================================
#qform(
  code: "BL-TV1",
  title: [Lễ tân tra cứu hội viên theo số điện thoại, kiểm tồn sơ bộ và lập hóa đơn chờ thanh toán (Quầy bán lẻ)],
  freq-avg: [Trung bình: 94 lần/giờ (1.500 hóa đơn/ngày; 1.400 lượt tra SĐT/ngày)],
  freq-peak: [Cao điểm: 200 lần/giờ (từ 17h–20h, Thứ 2 đến Chủ nhật)],
  sql: ```sql
SELECT MaHV, HoTen, HangHoiVien, DiemHienCo
FROM dbo.HOI_VIEN WHERE SDT = @SDT;

SELECT s.MaSP, s.GiaBan, t.SoLuongTon
FROM dbo.SAN_PHAM s
JOIN dbo.TON_KHO t ON t.MaSP = s.MaSP AND t.MaCN = @MaCN
WHERE s.MaSP = @MaSP AND s.TrangThai = N'Đang bán';

SELECT GiaTien, TrangThai FROM dbo.GOI_DICH_VU WHERE MaGoi = @MaGoi;

INSERT INTO dbo.HOA_DON (MaHD, MaCN, MaNVLap, MaHV, NgayLap, TrangThai, TongTien, GiamGia)
VALUES (@MaHD, @MaCN, @MaNV, @MaHV, SYSDATETIME(), N'Chờ thanh toán', @Tong, @Giam);
INSERT INTO dbo.CHI_TIET_HOA_DON VALUES (...);
```,
  dieu-kien: [`HOI_VIEN.SDT = @SDT`, `SAN_PHAM.(MaSP, TrangThai)`, `TON_KHO.(MaCN, MaSP)`, `GOI_DICH_VU.MaGoi`],
  ket: [`SAN_PHAM.MaSP = TON_KHO.MaSP`],
  sx: [Không],
  gom-nhom: [Không],
  ham: [`SYSDATETIME()`],
  cap-nhat: [Chèn `HOA_DON` và `CHI_TIET_HOA_DON`],
  graph: "figures/ap_bl_tv1.svg",
  rows: (
    ("1", [`HOI_VIEN` *(quét toàn bảng tìm theo `SDT`)*], "R", "80.000", "7.520.000", "16.000.000"),
    ("2", [`SAN_PHAM` *(tìm theo PK giá bán, trạng thái)*], "R", "1,33", "125", "266"),
    ("3", [`TON_KHO` *(tìm theo PK kiểm tồn tại CN)*], "R", "1,33", "125", "266"),
    ("4", [`GOI_DICH_VU` *(tìm theo PK giá gói, trạng thái)*], "R", "0,67", "63", "134"),
    ("5", [`HOA_DON` *(chèn hóa đơn Chờ thanh toán)*], "I", "1", "94", "200"),
    ("6", [`CHI_TIET_HOA_DON` *(chèn trung bình 2 dòng/HĐ)*], "I", "2", "188", "400"),
  ),
  tot-q: "80.006,33",
  tot-avg: "7.520.595",
  tot-peak: "16.001.266",
  note: [Bước 1 quét toàn bộ `80.000` hồ sơ `HOI_VIEN` theo `SDT` với tần suất cao (`200` lần/giờ cao điểm tại quầy). Cần đường truy xuất nhanh theo `SDT`, nhưng phải cân nhắc không đính kèm các cột điểm/hạng vốn hay bị `KB7` cập nhật để tránh tăng chi phí ghi.],
)

// ============================================================================
// 15. BL-TV5 — Tra cứu điểm, hạng & 20 giao dịch điểm gần nhất
// ============================================================================
#qform(
  code: "BL-TV5",
  title: [Hội viên hoặc lễ tân tra cứu điểm hiện có, hạng thành viên và 20 giao dịch điểm gần nhất (Quầy / App)],
  freq-avg: [Trung bình: 63 lần/giờ (1.000 lượt/ngày trên 16 giờ mở cửa)],
  freq-peak: [Cao điểm: 130 lần/giờ (từ 17h–20h, Thứ 2 đến Chủ nhật)],
  sql: ```sql
SELECT DiemHienCo, HangHoiVien, ChiTieu12Thang
FROM dbo.HOI_VIEN
WHERE MaHV = @MaHV;

SELECT TOP (20) ThoiDiem, Loai, SoDiem, MaHD
FROM dbo.LICH_SU_DIEM
WHERE MaHV = @MaHV
ORDER BY ThoiDiem DESC;
```,
  dieu-kien: [`HOI_VIEN.MaHV = @MaHV`; `LICH_SU_DIEM.MaHV = @MaHV`],
  ket: [Không],
  sx: [`LICH_SU_DIEM.ThoiDiem DESC`],
  gom-nhom: [Không],
  ham: [`TOP (20)`],
  cap-nhat: [Không],
  graph: "figures/ap_bl_tv5.svg",
  rows: (
    ("1", [`HOI_VIEN` *(tìm theo PK lấy điểm, hạng lưu sẵn)*], "R", "1", "63", "130"),
    ("2", [`LICH_SU_DIEM` *(quét toàn bảng + sắp xếp theo `ThoiDiem DESC`)*], "R", "174.086", "10.967.418", "22.631.180"),
  ),
  tot-q: "174.087",
  tot-avg: "10.967.481",
  tot-peak: "22.631.310",
  note: [Truy vấn chạy `1.000` lần/ngày (`130` lần/giờ cao điểm) và phải quét toàn bộ `174.086` dòng `LICH_SU_DIEM` kèm toán tử sắp xếp `ORDER BY ThoiDiem DESC` để lấy 20 dòng đầu. Cần đường truy xuất có thứ tự sẵn theo `(MaHV, ThoiDiem DESC)` để bỏ cả quét bảng lẫn sắp xếp.],
)

// ============================================================================
// 16. CN-TVP2 — Danh sách hội viên check-in trong ngày theo khung giờ
// ============================================================================
#qform(
  code: "CN-TVP2",
  title: [Tra cứu danh sách hội viên đã check-in tại một chi nhánh trong khung giờ xác định trong ngày (Kiểm soát cửa)],
  freq-avg: [Trung bình: 3 lần/giờ (48 lượt/ngày trên 12 chi nhánh)],
  freq-peak: [Cao điểm: 8 lần/giờ (từ 17h–20h, Thứ 2 đến Chủ nhật)],
  sql: ```sql
SELECT ci.MaCheckIn, ci.ThoiGianVao, ci.ThoiGianRa,
       hv.MaHV, hv.HoTen, hv.SDT, hv.HangHoiVien
FROM dbo.CHECK_IN ci
JOIN dbo.HOI_VIEN hv ON ci.MaHV = hv.MaHV
WHERE ci.MaCN = @MaCN
  AND ci.ThoiGianVao >= @TuThoiDiem
  AND ci.ThoiGianVao <  @DenThoiDiem
ORDER BY ci.ThoiGianVao DESC;
```,
  dieu-kien: [`ci.MaCN = @MaCN`, `ci.ThoiGianVao >= @TuThoiDiem`, `ci.ThoiGianVao < @DenThoiDiem`],
  ket: [`CHECK_IN.MaHV = HOI_VIEN.MaHV`],
  sx: [`ci.ThoiGianVao DESC`],
  gom-nhom: [Không],
  ham: [Không],
  cap-nhat: [Không],
  graph: "figures/ap_cn_tvp2.svg",
  rows: (
    ("1", [`CHECK_IN` *(quét lọc theo `MaCN` và khoảng `ThoiGianVao`)*], "R", "6.423.103", "19.269.309", "51.384.824"),
    ("2", [`HOI_VIEN` *(tìm theo PK cho ~150 hội viên kết quả)*], "R", "150", "450", "1.200"),
  ),
  tot-q: "6.423.253",
  tot-avg: "19.269.759",
  tot-peak: "51.386.024",
  note: [Khác với `KB5`, truy vấn có đủ cả cận dưới và cận trên trên `ThoiGianVao`, lọc đúng 1 chi nhánh và sắp xếp giảm dần theo giờ vào. Phạm vi thời gian hẹp (1 khung giờ / 1 ngày) cần cơ chế giới hạn dữ liệu theo khoảng ngày kết hợp truy xuất nhanh theo cặp `(MaCN, ThoiGianVao)`.],
)
