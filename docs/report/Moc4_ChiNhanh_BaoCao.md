# Mốc 4 — Hoàn thiện Báo cáo GĐ2: Phân hệ Chi nhánh, Dịch vụ & Báo cáo (Đăng)

- **Phân hệ:** Chi nhánh, Dịch vụ & Báo cáo thống kê (`KB5`, `KB6`, `CN-TVP5`, `CN-TVP6`)
- **Người phụ trách:** Đăng — Nhóm 3, CSC12002 (Đồ án `2627.ADB.01`)
- **Môi trường đo:** SQL Server 2022 Developer (`16.0 RTM`, Docker container `fitlife-sql`), collation `Vietnamese_100_CI_AS`, `READ_COMMITTED_SNAPSHOT ON` (RCSI), compatibility level `160`
- **Chế độ cache:** Warm cache (mỗi câu chạy 2 lần liên tiếp, bỏ lần 1, ghi nhận lần 2)
- **Tài liệu gốc đối chiếu:**
  - Lược đồ vật lý chốt: [db/01_schema.sql](../../db/01_schema.sql), [db/constants.sql](../../db/constants.sql), [db/04_indexes.sql](../../db/04_indexes.sql), [db/05_partition.sql](../../db/05_partition.sql)
  - Stored Procedures chốt: [db/proc_FL-05-06-07.sql](../../db/proc_FL-05-06-07.sql)
  - Nhật ký tối ưu kiểu dữ liệu: [docs/db/schema-changes.md](../db/schema-changes.md)
  - Quy ước khóa & đối soát: [docs/demo-contract.md](../demo-contract.md)
  - Quy mô dữ liệu thực tế: [seed-data/benchmark/manifest.json](../../seed-data/benchmark/manifest.json)
  - Log & báo cáo đo gốc: [bench/Report_KB5_KB6.md](../../bench/Report_KB5_KB6.md), [docs/FL13-FL16-checkin-index-partition-report.md](../FL13-FL16-checkin-index-partition-report.md), `bench/C1_messages.txt` – `bench/C4_messages.txt`
  - Actual Execution Plans (`.sqlplan`): [bench/plans/](../../bench/plans/) và [bench/plans/fl13/](../../bench/plans/fl13/)

---

## 1. Quy mô dữ liệu `benchmark` & Tóm tắt đồng bộ lược đồ vật lý

Thông số cố định từ [seed-data/benchmark/manifest.json](../../seed-data/benchmark/manifest.json) (`seed = 262701`, kỳ lịch sử `2025-12-12` → `2026-12-11`, mốc chốt `2026-12-12T00:00:00`, giờ Việt Nam):

| Quan hệ | Khóa chính & Kiểu dữ liệu chốt | Số dòng thực tế (`benchmark`) | Vai trò trong `KB5`, `KB6`, `CN-TVP5/6` |
|---|---|---:|---|
| `CHECK_IN` | `PK_CHECK_IN (MaCheckIn CHAR(10))` NC; `CX_CHECK_IN_ThoiGianVao (ThoiGianVao, MaCheckIn)` CL (16B cố định) | **`6.423.103`** | Bảng lớn nhất hệ thống; nguồn đọc `KB5` và kiểm tra điều kiện đóng/tạm ngưng CN (`CN-TVP6`) |
| `CHI_TIET_HOA_DON` | `PK (MaHD CHAR(10), MaDong SMALLINT)` | **`226.690`** | Nguồn tính `DoanhThuSP`/`DoanhThuGoi` cho `KB6` nhánh `SOURCE` và đối soát |
| `HOA_DON` | `PK (MaHD CHAR(10))`; `MaCN CHAR(4)` | **`163.872`** | Nguồn nhánh `+1` (`NgayThanhToan`) và `-1` (`NgayHuy`) cho `KB6` (`1.945` HĐ hủy sau TT, `636` HĐ hủy trước TT) |
| `LICH_HEN_PT` | `PK (MaLichHen CHAR(10))` | **`160.061`** | Kiểm tra chặn gỡ dịch vụ `PT` (`CN-TVP5`) và chặn tạm ngưng/đóng CN (`CN-TVP6`) |
| `GOI_DA_MUA` | `PK (MaGoiDaMua CHAR(10))` | **`141.369`** | Kiểm tra chặn khi còn gói áp dụng riêng đang hiệu lực (`CN-TVP5`, `CN-TVP6`) |
| `TH_DOANH_THU_NGAY` | `PK (Ngay DATE, MaCN CHAR(4))`; `DECIMAL(12,2)` | **`4.380`** | Bảng tổng hợp `12 CN × 365 ngày` (`0,24 MB`), nguồn đọc chính `KB6` `SUMMARY` |
| `CHI_NHANH_DICH_VU` | `PK (MaCN CHAR(4), MaDV VARCHAR(10))` | **`60`** | Ánh xạ 12 chi nhánh × 5 dịch vụ (`0,02 MB`) |
| `CONG_QUET` | `PK (MaCN CHAR(4), MaThietBi CHAR(6))` | **`48`** | Thiết bị cổng quét (`0,02 MB`), ràng buộc chặn gỡ dịch vụ (`#50005`) |
| `CHI_NHANH` | `PK (MaCN CHAR(4))`; `SucChua SMALLINT` (`460–500`) | **`12`** | Danh mục chi nhánh (`0,02 MB`) |
| `GOI_DICH_VU` / `SAN_PHAM` / `DICH_VU` | Khóa mã ngắn (`VARCHAR(10)` / `CHAR(7)`) | **`8` / `6` / `5`** | Danh mục tra cứu và khởi tạo `TON_KHO = 0` khi khai trương CN mới (BR 7) |

**Tối ưu kiểu dữ liệu vật lý đã áp dụng** (chi tiết tại [docs/db/schema-changes.md](../db/schema-changes.md)):
- Chuyển các khóa chính chuỗi từ `VARCHAR(20)` sang `CHAR(n)` cố định (`MaCN CHAR(4)`, `MaCheckIn/MaHD/MaHV/MaGoiDaMua/MaLichHen CHAR(10)`, `MaNV/MaSP CHAR(7)`), loại bỏ hoàn toàn overhead cột độ dài biến đổi trên `CHECK_IN` (`CX` còn **16B cố định**).
- Rút gọn tiền tệ nguyên đồng: đơn giá/lương `DECIMAL(19,2) → INT` (tiết kiệm 5B/cột); tổng lũy kế `DECIMAL(19,2) → DECIMAL(12,2)`.
- Giới hạn kích thước số nguyên nhỏ: `SucChua`, `MaDong`, `SoLuong`, `SoBuoi` → `SMALLINT`; `ThoiHanThang`, `DanhGia` → `TINYINT`.

---

## 2. Mẫu phân tích truy vấn chuẩn hóa & nhận xét (`KB5`, `KB6`, `CN-TVP5`, `CN-TVP6`)

> Quy đổi tần suất: thời gian mở cửa chuẩn **16 giờ/ngày** (`06:00–22:00`); giờ cao điểm `17:00–20:00` (`3` giờ gánh ~50% tải giao dịch trong ngày). Bảng thông số truy xuất tính theo **số dòng xét/ghi lý thuyết ở cấu hình Baseline** (chưa index phụ); số `Logical Reads` và `Elapsed ms` thực đo được đối chiếu riêng tại Mục 4 và Mục 5.

### 2.1. `KB5` — Báo cáo tỷ lệ lấp đầy và hội viên hiện diện theo giờ (`dbo.usp_BaoCao_LapDayTheoGio`)

- **Loại thao tác:** Đọc (`R`) — BR 43
- **Mô tả nghiệp vụ:** Thống kê số hội viên phân biệt (`COUNT(DISTINCT MaHV)`) đang hiện diện tại từng mốc đầu giờ mở cửa trong `[GioMoCua, GioDongCua)` của một chi nhánh trong ngày báo cáo, kèm sức chứa tối đa và tỷ lệ lấp đầy (%). Giữ lại cả lượt check-in từ ngày trước còn mở qua đêm (`ThoiGianRa IS NULL` hoặc `ThoiGianRa > MocThoiGian`).
- **Tần suất:** `1–2` lần/ngày/CN → **TB `18` lần/ngày** toàn chuỗi (`1,125` lần/giờ); **Cao điểm `3` lần/giờ** (`17:00–20:00`).
- **Truy vấn SQL chuẩn (trích từ [db/proc_FL-05-06-07.sql](../../db/proc_FL-05-06-07.sql)):**

```sql
-- Tham số: @MaCN CHAR(4), @NgayBaoCao DATE
-- Bước 1: Đọc TenCN, SucChua, GioMoCua, GioDongCua theo PK MaCN (RCSI)
-- Bước 2: Xác định @MocDau, @MocCuoi (DATETIME2(0)) trong [GioMoCua, GioDongCua)
;WITH KhungGio AS (
    SELECT CAST(v.Gio AS TINYINT) AS Gio,
           DATEADD(HOUR, v.Gio, CAST(@NgayBaoCao AS DATETIME2(0))) AS MocThoiGian
    FROM (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11),
                 (12),(13),(14),(15),(16),(17),(18),(19),(20),(21),(22),(23)) AS v(Gio)
    WHERE CAST(DATEADD(HOUR, v.Gio, CAST(@NgayBaoCao AS DATETIME2(0))) AS TIME(0)) >= @GioMoCua
      AND CAST(DATEADD(HOUR, v.Gio, CAST(@NgayBaoCao AS DATETIME2(0))) AS TIME(0)) <  @GioDongCua
),
LuotLienQuan AS (
    -- Đọc CHECK_IN 1 lượt duy nhất thay vì quét 16 lần theo từng giờ
    SELECT ci.MaHV, ci.ThoiGianVao, ci.ThoiGianRa
    FROM dbo.CHECK_IN AS ci
    WHERE ci.MaCN = @MaCNChuan
      AND ci.ThoiGianVao <= @MocCuoi
      AND (ci.ThoiGianRa IS NULL OR ci.ThoiGianRa > @MocDau)
)
SELECT @MaCNChuan AS MaCN, @TenCN AS TenCN, @NgayBaoCao AS NgayBaoCao,
       kg.Gio, kg.MocThoiGian,
       COUNT(DISTINCT l.MaHV) AS SoHoiVienHienDien,
       @SucChua AS SucChuaToiDa,
       CAST(COUNT(DISTINCT l.MaHV) * 100.0 / NULLIF(@SucChua, 0) AS DECIMAL(6, 2)) AS TyLeLapDayPhanTram
FROM KhungGio AS kg
LEFT JOIN LuotLienQuan AS l
    ON l.ThoiGianVao <= kg.MocThoiGian
   AND (l.ThoiGianRa IS NULL OR l.ThoiGianRa > kg.MocThoiGian)
GROUP BY kg.Gio, kg.MocThoiGian
ORDER BY kg.Gio ASC;
```

- **Thuộc tính truy cập:**
  - *Điều kiện (`WHERE`/`ON`):* `cn.MaCN`, `ci.MaCN`, `ci.ThoiGianVao <= @MocCuoi`, `ci.ThoiGianRa IS NULL OR ci.ThoiGianRa > @MocDau`, biên nửa đóng `<= MocThoiGian` / `> MocThoiGian`.
  - *`JOIN`:* `KhungGio LEFT JOIN LuotLienQuan`.
  - *`GROUP BY`:* `kg.Gio, kg.MocThoiGian`. *`ORDER BY`:* `kg.Gio ASC`.
  - *Hàm:* `COUNT(DISTINCT)`, `DATEADD()`, `CAST()`, `NULLIF()`, `MIN()`, `MAX()`.
  - *Cập nhật (`I/U/D`):* Không (chỉ đọc).

- **Đồ thị đường truy xuất (Baseline):**

```mermaid
flowchart LR
    P["Tham số (@MaCN, @NgayBaoCao)"] -->|"(1, 1, 1)"| CN["CHI_NHANH (PK Seek)"]
    CN -->|"(1, 1, 1)"| KG["KhungGio (16 mốc giờ)"]
    KG -->|"(0, ~6.42M, 6.423.103)"| CI["CHECK_IN (Clustered Seek/Scan CX)"]
```

- **Bảng thông số truy xuất (Baseline, `benchmark`):**

| STT | Quan hệ & Thao tác | Loại | Dòng / truy vấn | Trung bình / giờ (`×1,125`) | Cao điểm / giờ (`×3`) |
|---:|---|---:|---:|---:|---:|
| 1 | `CHI_NHANH` — PK Seek lấy `TenCN`, `SucChua`, `GioMoCua`, `GioDongCua` | R | `1` | `1,1` | `3` |
| 2 | `CHECK_IN` — Quét `CX_CHECK_IN_ThoiGianVao` lọc `MaCN` & `ThoiGianVao <= @MocCuoi` *(không cận dưới)* | R | `6.423.103` *(tối đa)* | `~7.225.991` | `19.269.309` |
| | **Tổng cộng lý thuyết** | | **`6.423.104`** | **`~7.225.992`** | **`19.269.312`** |

- **Nhận xét (gắn số liệu thực đo):**
  - Dù đã tối ưu câu SQL bằng CTE `LuotLienQuan` (chỉ lọc tập giao với `[MocDau, MocCuoi]`), ở **Baseline** chỉ mục gom cụm `CX_CHECK_IN_ThoiGianVao (ThoiGianVao, MaCheckIn)` không có `MaCN` đứng đầu và truy vấn không có cận dưới ngày nên phải quét trộn cả 12 chi nhánh từ đầu năm đến ngày báo cáo (`58.717` LR cho truy vấn đơn `KB5a` ngày `2026-12-01`; `466.744–700.116` LR khi chạy SP song song).
  - Sau khi thêm **Covering Index `I2`** (`IX_CHECK_IN_MaCN_ThoiGianVao`), `Logical Reads` giảm **21,3×–22,5×** và thời gian SP giảm mạnh (`16.089 ms → 200 ms` theo phép đo `FL13-FL16`).
  - Partitioning tháng trên `CHECK_IN` **không** loại bỏ các phân vùng trước ngày báo cáo ở `KB5` tổng quát (vẫn đọc `P1..P14`), nhưng loại bỏ chính xác còn **`1`–`2` phân vùng** với truy vấn có cận dưới `DATETIME2(0)` (`KB5b`).

---

### 2.2. `KB6` — Báo cáo doanh thu ngày & Đối soát bảo vệ (`usp_BaoCao_DoanhThuNgay`, `usp_DoiSoat_DoanhThuNgay`)

- **Loại thao tác:** Đọc (`R`) + Đối soát Ghi (`I/U`) — BR 25, BR 34, BR 45
- **Mô tả nghiệp vụ:**
  - Báo cáo doanh thu ròng (`DoanhThuSP`, `DoanhThuGoi`, `TongDoanhThu`, `SoHoaDon`) cho 1 chi nhánh theo ngày (`@MaCN IS NOT NULL`) hoặc tổng hợp toàn chuỗi (`@MaCN IS NULL`).
  - Hỗ trợ 2 chế độ: **`SUMMARY`** (đọc nhanh bảng tổng hợp `TH_DOANH_THU_NGAY`) và **`SOURCE`** (đối chứng trực tiếp qua Inline TVF `fn_FL06_NguonDoanhThuNgay` ghi `+1` theo `NgayThanhToan`, `-1` theo `NgayHuy` khi `NgayThanhToan IS NOT NULL`; hóa đơn hủy trước thanh toán không phát sinh bút toán).
  - Cuối ngày (hoặc khi phát hiện lệch) chạy `usp_DoiSoat_DoanhThuNgay` để đồng bộ lại idempotent từng cặp `(Ngay, MaCN)`.
- **Tần suất:** Đọc: `24` lượt/ngày cấp CN (**TB `1,5` lần/giờ**, **Cao điểm `3` lần/giờ**) + `5` lượt/tuần toàn chuỗi; Đối soát ghi: `1` lần/ngày/CN cuối ngày.
- **Truy vấn SQL chuẩn (trích từ [db/proc_FL-05-06-07.sql](../../db/proc_FL-05-06-07.sql)):**

```sql
-- 1A. SUMMARY — 1 chi nhánh theo ngày
SELECT th.Ngay, cn.MaCN, cn.TenCN, th.SoHoaDon, th.DoanhThuGoi, th.DoanhThuSP,
       (th.DoanhThuGoi + th.DoanhThuSP) AS TongDoanhThu
FROM dbo.TH_DOANH_THU_NGAY AS th
INNER JOIN dbo.CHI_NHANH AS cn ON cn.MaCN = th.MaCN
WHERE th.MaCN = @MaCNChuan AND th.Ngay BETWEEN @TuNgay AND @DenNgay
ORDER BY th.Ngay ASC;

-- 1B. SUMMARY — Toàn hệ thống theo chi nhánh
SELECT cn.MaCN, cn.TenCN, SUM(th.SoHoaDon) AS TongSoHoaDon,
       SUM(th.DoanhThuGoi) AS TongDoanhThuGoi, SUM(th.DoanhThuSP) AS TongDoanhThuSP,
       SUM(th.DoanhThuGoi + th.DoanhThuSP) AS TongDoanhThu
FROM dbo.TH_DOANH_THU_NGAY AS th
INNER JOIN dbo.CHI_NHANH AS cn ON cn.MaCN = th.MaCN
WHERE th.Ngay BETWEEN @TuNgay AND @DenNgay
GROUP BY cn.MaCN, cn.TenCN ORDER BY TongDoanhThu DESC;

-- 2. SOURCE (dùng chung cho đối chứng và đối soát) — Inline TVF dbo.fn_FL06_NguonDoanhThuNgay
WITH SuKien AS (
    SELECT h.MaHD, h.MaCN, CONVERT(DATE, h.NgayThanhToan) AS Ngay, 1 AS Dau
    FROM dbo.HOA_DON AS h
    WHERE (@MaCN IS NULL OR h.MaCN = @MaCN)
      AND h.NgayThanhToan >= CAST(@TuNgay AS DATETIME2(0))
      AND h.NgayThanhToan <  DATEADD(DAY, 1, CAST(@DenNgay AS DATETIME2(0)))
    UNION ALL
    SELECT h.MaHD, h.MaCN, CONVERT(DATE, h.NgayHuy) AS Ngay, -1 AS Dau
    FROM dbo.HOA_DON AS h
    WHERE (@MaCN IS NULL OR h.MaCN = @MaCN)
      AND h.NgayThanhToan IS NOT NULL
      AND h.NgayHuy >= CAST(@TuNgay AS DATETIME2(0))
      AND h.NgayHuy <  DATEADD(DAY, 1, CAST(@DenNgay AS DATETIME2(0)))
),
TheoHoaDon AS (
    -- Gom theo từng sự kiện hóa đơn trước khi cộng ngày để mỗi HĐ đóng góp đúng +/-1 SoHoaDon
    SELECT s.MaHD, s.MaCN, s.Ngay, s.Dau,
           SUM(CASE WHEN d.LoaiDong = 'SP'  THEN CAST(d.SoLuong AS BIGINT) * d.DonGiaChot - d.GiamGiaDong ELSE 0 END) AS DTSP,
           SUM(CASE WHEN d.LoaiDong = 'GOI' THEN CAST(d.SoLuong AS BIGINT) * d.DonGiaChot - d.GiamGiaDong ELSE 0 END) AS DTGoi
    FROM SuKien AS s
    INNER JOIN dbo.CHI_TIET_HOA_DON AS d ON d.MaHD = s.MaHD
    GROUP BY s.MaHD, s.MaCN, s.Ngay, s.Dau
)
SELECT t.Ngay, t.MaCN,
       CAST(SUM(t.Dau * t.DTSP) AS DECIMAL(12, 2))  AS DoanhThuSP,
       CAST(SUM(t.Dau * t.DTGoi) AS DECIMAL(12, 2)) AS DoanhThuGoi,
       SUM(t.Dau) AS SoHoaDon
FROM TheoHoaDon AS t
GROUP BY t.Ngay, t.MaCN;
```

- **Thuộc tính truy cập:**
  - *Điều kiện (`WHERE`):* `th.MaCN`, `th.Ngay BETWEEN ...`; nhánh `SOURCE`: `NgayThanhToan`, `NgayHuy` nửa mở `[TuNgay, DenNgay+1)` để giữ sargability.
  - *`JOIN`:* `TH_DOANH_THU_NGAY → CHI_NHANH`; `SuKien (HOA_DON) → CHI_TIET_HOA_DON (MaHD)`.
  - *`GROUP BY` / `ORDER BY`:* `cn.MaCN, cn.TenCN` / `TongDoanhThu DESC` (toàn chuỗi); `th.Ngay ASC` (1 CN).
  - *Ép kiểu an toàn:* `CAST(d.SoLuong AS BIGINT) * d.DonGiaChot` tránh tràn số 32-bit; `OPTION (RECOMPILE)` giúp tối ưu khi `@MaCNChuan` cố định.
  - *Cập nhật (`I/U/D`):* `TH_DOANH_THU_NGAY (DoanhThuSP, DoanhThuGoi, SoHoaDon)` khi đối soát.

- **Đồ thị đường truy xuất:**

```mermaid
flowchart LR
    subgraph S["Đường chính: SUMMARY"]
        TH["TH_DOANH_THU_NGAY (PK Ngay, MaCN)"] -->|"(1, 30, 4.380)"| CN1["CHI_NHANH (PK MaCN)"]
    end
    subgraph R["Đường đối chứng / đối soát: SOURCE"]
        HD["HOA_DON (2 nhánh +1 / -1)"] -->|"(0, ~1,4, 226.690)"| CT["CHI_TIET_HOA_DON (PK MaHD, MaDong)"]
    end
```

- **Bảng thông số truy xuất (`benchmark`, cấp CN `30 ngày` & đối chứng `12 tháng`):**

| STT | Quan hệ & Thao tác | Loại | Dòng / truy vấn | TB / giờ | Cao điểm / giờ |
|---:|---|---:|---:|---:|---:|
| 1 | `TH_DOANH_THU_NGAY` — Đọc `SUMMARY` (`30` ngày / `1` CN) | R | `30` | `45` | `90` |
| 2 | `CHI_NHANH` — PK Seek lấy `TenCN` | R | `1` | `1,5` | `3` |
| | **Tổng cộng đọc chính (`SUMMARY`, 1 CN × 30 ngày)** | | **`31`** | **`46,5`** | **`93`** |
| 3 | `HOA_DON` + `CHI_TIET_HOA_DON` — Đọc `SOURCE` (tối đa `12` tháng toàn bảng) | R | `390.562` *(163.872 + 226.690)* | *(đối soát cuối ngày)* | *(đối soát cuối ngày)* |
| 4 | `TH_DOANH_THU_NGAY` — Khóa `(Ngay, MaCN)` + `INSERT`/`UPDATE` khi đối soát | I / U | `1` | *(cuối ngày)* | *(cuối ngày)* |

- **Nhận xét (gắn số liệu thực đo):**
  - Bảng tổng hợp `TH_DOANH_THU_NGAY` chỉ nặng **`0,24 MB`** (`4.380` dòng/năm), giúp báo cáo **`12` tháng toàn chuỗi** giảm từ **`2.796 ms` (`8.987` LR)** xuống **`19 ms` (`55` LR)** — giảm **`163×` reads** và nhanh hơn **`~147×`**.
  - Lưu ý sửa đúng nghiệp vụ: phải dùng CTE `TheoHoaDon` gom theo từng sự kiện hóa đơn trước khi `SUM(Dau)`; nếu join thẳng `CHI_TIET_HOA_DON` sẽ đếm trùng `SoHoaDon` trên các hóa đơn nhiều dòng. Kết quả đối chứng `MismatchRowCount = 0` trên toàn bộ 12 CN tháng `2026-11`.
  - **Không cần** thêm nonclustered index `(MaCN, Ngay)` trên `TH_DOANH_THU_NGAY` hay index ngày trên `HOA_DON` (đã bác bỏ giả thuyết `H2` ở Mục 3).

---

### 2.3. `CN-TVP5` — Cập nhật thông tin chi nhánh và dịch vụ cung cấp (`dbo.usp_ChiNhanh_CapNhatThongTinVaDichVu`)

- **Loại thao tác:** Đọc + Ghi (`R, I, U, D`) — BR 36 (không đổi `TrangThai` tại thủ tục này)
- **Mô tả nghiệp vụ:** Cập nhật thông tin vận hành chi nhánh (`DiaChi`, `SDT`, `GioMoCua`, `GioDongCua`, `SucChua`) và/hoặc thêm (`'ADD'`) / gỡ (`'REMOVE'`) dịch vụ trong `CHI_NHANH_DICH_VU`. Khi gỡ dịch vụ, hệ thống khóa và chặn tuyệt đối nếu:
  1. Còn cổng quét `CONG_QUET` tham chiếu → **`THROW 50005`**.
  2. Còn gói `GOI_DA_MUA` áp dụng riêng cho chi nhánh (`MaCNApDung = @MaCN`) đang `'Đang hiệu lực'` → **`THROW 50715`**.
  3. Gỡ dịch vụ `'PT'` khi còn lịch `LICH_HEN_PT` `'Đã đặt'` từ hiện tại trở đi → **`THROW 50716`**.
- **Tần suất:** `1–2` lần/tháng/CN → **TB `18` lần/tháng**; **Cao điểm `24` lần/tháng** toàn hệ thống.
- **Tóm tắt logic SQL chốt ([db/proc_FL-05-06-07.sql](../../db/proc_FL-05-06-07.sql)):**
  - Validate định dạng SĐT VN, `SucChua > 0`, `GioMoMoi < GioDongMoi` (dưới khóa `CHI_NHANH WITH (UPDLOCK, HOLDLOCK)`).
  - Nhánh `'ADD'`: khóa `(MaCN, MaDV)` trong `CHI_NHANH_DICH_VU`, `INSERT` idempotent nếu chưa tồn tại.
  - Nhánh `'REMOVE'`: tuân thủ thứ tự khóa `CHI_NHANH → CHI_NHANH_DICH_VU → CONG_QUET → GOI_DA_MUA → LICH_HEN_PT` (theo [demo-contract.md](../demo-contract.md)), sau đó mới `DELETE FROM dbo.CHI_NHANH_DICH_VU`.
- **Bảng thông số truy xuất (`benchmark`):**

| STT | Quan hệ & Thao tác | Loại | Dòng / truy vấn | TB / tháng | Cao điểm / tháng |
|---:|---|---:|---:|---:|---:|
| 1 | `CHI_NHANH` — PK Seek & `UPDATE` thuộc tính vận hành | U | `1` | `18` | `24` |
| 2 | `CHI_NHANH_DICH_VU` — PK Seek `(MaCN, MaDV)` + `INSERT`/`DELETE` | R, I / D | `0–1` | `0–18` | `0–24` |
| 3 | `CONG_QUET` — Kiểm tra cổng quét tham chiếu khi `REMOVE` (`#50005`) | R | `0–4` | `0–72` | `0–96` |
| 4 | `GOI_DA_MUA` + `GOI_DICH_VU` — Kiểm tra gói riêng hiệu lực khi `REMOVE` (`#50715`) | R | `0` *(chỉ khi `REMOVE`)* | thấp | thấp |
| 5 | `LICH_HEN_PT` — Kiểm tra lịch PT tương lai khi `REMOVE` `'PT'` (`#50716`) | R | `0` *(chỉ khi gỡ `PT`)* | rất thấp | rất thấp |

- **Nhận xét:**
  - `CHI_NHANH` (`12` dòng, `0,02 MB`), `CHI_NHANH_DICH_VU` (`60` dòng, `0,02 MB`) và `CONG_QUET` (`48` dòng, `0,02 MB`) đều nằm gọn trong Buffer Pool. Thao tác quản trị hiếm (`18–24` lần/tháng) nên **không cần thêm nonclustered index phụ**; trọng tâm là khóa bảo vệ toàn vẹn và chặn lỗi `#50005` rõ ràng cho tầng ứng dụng (`FL-07`).

---

### 2.4. `CN-TVP6` — Thêm chi nhánh mới / Đổi trạng thái hoạt động chi nhánh (`usp_ChiNhanh_TaoMoi`, `usp_ChiNhanh_DoiTrangThai`)

- **Loại thao tác:** Đọc + Ghi (`R, I, U`) — BR 7, BR 36, BR 37
- **Mô tả nghiệp vụ:**
  - **Nhánh A (`usp_ChiNhanh_TaoMoi`):** Khởi tạo chi nhánh mới (mặc định `'Đang hoạt động'`), tách & kiểm tra `@DanhSachMaDV` qua `STRING_SPLIT`, gán `CHI_NHANH_DICH_VU` và **khởi tạo `TON_KHO = 0` cho toàn bộ sản phẩm `'Đang bán'` (BR 7)** trong cùng 1 transaction nguyên tử (kiểm tra trùng mã bằng `UPDLOCK, HOLDLOCK` → `#50707`).
  - **Nhánh B (`usp_ChiNhanh_DoiTrangThai`):** Đổi `TrangThai` sang `'Đang hoạt động'`, `'Tạm ngưng'` hoặc `'Đóng cửa'`. Khi tạm ngưng/đóng cửa, khóa theo thứ tự **`GOI_DA_MUA → CHECK_IN → LICH_HEN_PT`** và chặn nếu:
    - Còn gói áp dụng riêng đang hiệu lực (`#50718`).
    - Còn lượt `CHECK_IN` đang mở (`#50719`).
    - Còn lịch PT `'Đã đặt'` từ hiện tại trở đi (`#50720`).
- **Tần suất:** `1–2` lần/năm toàn hệ thống (cực thấp).
- **Bảng thông số truy xuất (`benchmark`):**

| STT | Quan hệ & Thao tác | Loại | Dòng / truy vấn | TB / năm | Cao điểm / năm |
|---:|---|---:|---:|---:|---:|
| 1 | `CHI_NHANH` — `INSERT` CN mới hoặc PK Seek `UPDATE TrangThai` | I / U | `1` | `1–2` | `2` |
| 2 | `DICH_VU` + `CHI_NHANH_DICH_VU` — Xác thực & nạp dịch vụ ban đầu | R, I | `0–10` | `0–20` | `20` |
| 3 | `SAN_PHAM` + `TON_KHO` — Khởi tạo tồn kho `= 0` (`6` SP đang bán, BR 7) | R, I | `0–12` | `0–24` | `24` |
| 4 | `GOI_DA_MUA`, `CHECK_IN`, `LICH_HEN_PT` — Kiểm tra bảo vệ khi tạm ngưng/đóng CN | R | *(khi đổi sang Tạm ngưng/Đóng cửa)* | hiếm | hiếm |

- **Nhận xét:** Giao dịch quản trị chiến lược tần suất cực thấp (`1–2` lần/năm), ưu tiên tính nguyên tử ACID và tuân thủ thứ tự khóa chung của hệ thống hơn là đánh thêm index.

---

## 3. Review Clustered Index & Quyết định Nonclustered Index (tổng hợp thực nghiệm)

Snapshot dung lượng thực tế (`[0A]` trong `bench/C1_messages.txt` – `bench/C4_messages.txt`):

| Bảng (`số dòng`) | Index | Loại | DataSpace | `C1`/`C2` (MB) | `C3` Tuned Unpart (MB) | `C4` Tuned Part (MB) | Quyết định |
|---|---|---|---|---:|---:|---:|---|
| `CHECK_IN` (`6.423.103`) | `CX_CHECK_IN_ThoiGianVao` | Clustered (unique) | `PRIMARY` / `ps_CheckIn_Thang` | `470,45` / `472,30` | `470,45` | `472,30` | **Giữ nguyên** (16B cố định, nối đuôi cuối bảng) |
| `CHECK_IN` | `PK_CHECK_IN` | NC (unique) | `PRIMARY` | `224,57` | `224,57` | `224,57` | **Giữ toàn cục** (bảo toàn PK toàn chuỗi) |
| `CHECK_IN` | `UX_CHECK_IN_LuotMo` | Filtered unique (`12` dòng) | `PRIMARY` | `0,02` | `0,02` | `0,02` | **Giữ toàn cục** (BR 48) |
| `CHECK_IN` | **`IX_CHECK_IN_MaCN_ThoiGianVao` (`I2`)** | NC covering | `PRIMARY` / `ps_CheckIn_Thang` | — | **`262,43`** | **`262,59`** | **GIỮ (trong `db/04_indexes.sql`)** — giảm **16×–22,5× LR** |
| `HOA_DON` (`163.872`) | `PK_HOA_DON` | Clustered (unique) | `PRIMARY` | `21,34` | `21,34` | `21,34` | **Giữ nguyên**; **KHÔNG thêm** index ngày cho `KB6` (`H2`) |
| `TH_DOANH_THU_NGAY` (`4.380`) | `PK_TH_DOANH_THU_NGAY (Ngay, MaCN)` | Clustered (unique) | `PRIMARY` | `0,24` | `0,24` | `0,24` | **Giữ nguyên**; **KHÔNG thêm** `(MaCN, Ngay)` (`1E` = `5` LR, `0 ms`) |
| `CHI_NHANH` (`12`) / `CN_DV` (`60`) / `CONG_QUET` (`48`) | `PK_*` | Clustered (unique) | `PRIMARY` | `0,02` mỗi bảng | `0,02` mỗi bảng | `0,02` mỗi bảng | **Giữ nguyên**, không đánh index phụ |

- **Chi phí dựng toàn bộ [db/04_indexes.sql](../../db/04_indexes.sql):** `FitLifeHub` (unpartitioned) = **`82,93 s`**; `FitLifeHubPartitioned` (aligned `I2` trên 15 phân vùng) = **`121,52 s`** (`~1,47×` lâu hơn do dựng & thống kê trên 15 phân vùng).
- **Lý do bác bỏ giả thuyết `H2` (từ bản Word cũ):**
  - Thí nghiệm `1E` (`TH_DOANH_THU_NGAY`, `CN01`, tháng `2026-11`, lọc cột thứ 2 `MaCN`) chỉ mất **`5` LR, `0 ms`** do toàn bảng chỉ nặng `0,24 MB` → không cần thêm `IX_TH_DOANH_THU_NGAY_MaCN_Ngay` (chỉ làm tăng *write penalty* cho mọi giao dịch `KB7`/`KB8`).
  - Đường `SOURCE` trên `HOA_DON` chỉ phục vụ đối soát cuối ngày (1 lần/ngày/CN, `~142–192 ms` cho 1 tháng/CN), nên không thêm `IX_HOA_DON_MaCN_NgayThanhToan` / `NgayHuy` để giữ `HOA_DON` tinh gọn chỉ với `PK` + `I1 (MaHV, TrangThai)` (`9,07 MB`).

---

## 4. Kết quả đo 4 cấu hình `KB5` (`C1`–`C4`: Covering Index `I2` + Partitioning)

### 4.1. Bảng chính — Gọi trực tiếp `EXEC dbo.usp_BaoCao_LapDayTheoGio` (`CN01`, `2026-12-01` — biên tháng)

*(Nguồn: [docs/FL13-FL16-checkin-index-partition-report.md](../FL13-FL16-checkin-index-partition-report.md) — 4 cấu hình đầy đủ trên cùng dữ liệu `6.423.103` `CHECK_IN`)*

| Cấu hình | Database | Toán tử / Index trên `CHECK_IN` | `Actual Partition Count` | `CHECK_IN` Reads (LR) | Elapsed (ms) | File `.sqlplan` |
|---|---|---|---:|---:|---:|---|
| **`C1` Baseline Unpartitioned** | `FitLifeHub` | `CX_CHECK_IN_ThoiGianVao` | N/A | **`700.116`** | **`16.089`** | [KB5_1_Unpart_Baseline.sqlplan](../../bench/plans/fl13/KB5_1_Unpart_Baseline.sqlplan) |
| **`C2` Baseline Partitioned** | `FitLifeHubPartitioned` | `CX_CHECK_IN_ThoiGianVao` | **`14`** (`P1..P14`) | **`702.876`** | **`5.826`** | — |
| **`C3` Tuned Unpartitioned (+ `I2`)** | `FitLifeHub` | **`IX_CHECK_IN_MaCN_ThoiGianVao`** | N/A | **`31.332`** *(↓22,3×)* | **`200`** *(↓80×)* | [KB5_2_Unpart_CoveringIdx.sqlplan](../../bench/plans/fl13/KB5_2_Unpart_CoveringIdx.sqlplan) |
| **`C4` Tuned Partitioned (+ aligned `I2`)** | `FitLifeHubPartitioned` | **`IX_CHECK_IN_MaCN_ThoiGianVao`** | **`14`** (`P1..P14`) | **`31.716`** *(↓22,2×)* | **`216`** *(↓27×)* | [KB5_3_Part_CoveringIdx.sqlplan](../../bench/plans/fl13/KB5_3_Part_CoveringIdx.sqlplan) |

### 4.2. Phát hiện tối ưu quan trọng khi chạy SP với `DOP = 8` (`bench/Report_KB5_KB6.md`)

Khi chạy `EXEC dbo.usp_BaoCao_LapDayTheoGio` trên máy đa lõi (kế hoạch song song `DOP = 8`):

| Ngày | Cấu hình | `CHECK_IN` LR (`scan count`) | `Worktable` LR | Tổng LR | CPU (ms) | Elapsed (ms) |
|---|---|---:|---:|---:|---:|---:|
| `2026-11-15` | `C1` / `C2` | `442.704` (`8`) / `444.440` (`104`) | `25.360` | `468.066` / `469.802` | — | — |
| `2026-11-15` | `C3` / `C4` | **`19.808` (`8`)** / `20.048` (`104`) | `25.360` | `45.170` / `45.410` | `3.526` / `4.372` | `757` / `979` |
| `2026-12-01` | `C1` / `C2` | `466.744` (`8`) / `468.584` (`112`) | `27.328` | `494.074` / `495.914` | — | — |
| `2026-12-01` | `C3` / `C4` | **`20.888` (`8`)** / `21.144` (`112`) | `27.328` | `48.218` / `48.474` | `4.126` / `4.798` | `1.005` / `1.082` |

> **Phân tích nguyên nhân & hướng cải tiến:** Trong [C3_KB5_SP_2026-11-15.sqlplan](../../bench/plans/C3_KB5_SP_2026-11-15.sqlplan), `Index Seek` bên trong CTE `LuotLienQuan` bị lặp **8 lần độc lập** (`19.808 = 8 × 2.476` LR) kèm `Table Spool` (`25.360` LR). Nếu tách `LuotLienQuan` ra bảng tạm `#LuotLienQuan` hoặc thêm `OPTION (MAXDOP 1)`, lượng đọc `CHECK_IN` sẽ giảm thêm **8×** (`19.808 → 2.476` LR) và xóa hoàn toàn `Worktable`.
> *(Ghi chú minh bạch: trong lần chạy đầu `C1/C2` của `Report_KB5_KB6.md`, regex lọc log bỏ sót dòng có khoảng trắng đầu `SQL Server Execution Times:` nên cột CPU/Elapsed của `KB5-SP` ở `C1/C2` để trống; phần `logical reads`, `scan count`, và `.sqlplan` đều thu thập nguyên vẹn trước khi chạy `04_indexes.sql`.)*

### 4.3. Bảng bổ trợ — Truy vấn đơn `KB5a` (không cận dưới) trên 4 mốc ngày (`CN01`)

| Ngày kiểm thử | Cấu hình | `scan count` | `Actual Partition Count` | `Logical Reads` | CPU (ms) | Elapsed (ms) | File `.sqlplan` |
|---|---|---:|---:|---:|---:|---:|---|
| **`2026-01-15`** *(đầu năm)* | `C1` / `C2` | `7` / `9` | — / `3` (`1..3`) | `1.343` / `1.358` | `284` / `121` | `129` / `56` | `C1/C2_KB5a_2026-01-15.sqlplan` |
| | **`C3`** / `C4` | **`1`** / `3` | — / `3` (`1..3`) | **`63`** *(−21,3×)* / `66` | **`0`** / `3` | **`8`** / `9` | `C3/C4_KB5a_2026-01-15.sqlplan` |
| **`2026-11-15`** *(ngày thường)* | `C1` / `C2` | `9` / `13` | — / `13` (`1..13`) | `55.652` / `55.555` | `17.535` / `15.857` | `4.372` / `3.827` | `C1/C2_KB5a_2026-11-15.sqlplan` |
| | **`C3`** / `C4` | **`1`** / `13` | — / `13` (`1..13`) | **`2.476`** *(−22,5×)* / `2.506` | **`112`** / `281` | **`179`** / `435` | `C3/C4_KB5a_2026-11-15.sqlplan` |
| **`2026-12-01`** *(biên tháng)* | `C1` / `C2` | `9` / `14` | — / `14` (`1..14`) | `58.717` / `58.573` | `14.748` / `9.952` | `3.145` / `2.487` | `C1/C2_KB5a_2026-12-01.sqlplan` |
| | **`C3`** / `C4` | **`1`** / `14` | — / `14` (`1..14`) | **`2.611`** *(−22,5×)* / `2.643` | **`106`** / `160` | **`169`** / `253` | `C3/C4_KB5a_2026-12-01.sqlplan` |
| **`2026-12-11`** *(có lượt mở)* | `C1` / `C2` | `9` / `14` | — / `14` (`1..14`) | `60.595` / `60.454` | `12.483` / `10.973` | `2.626` / `2.496` | `C1/C2_KB5a_2026-12-11.sqlplan` |
| | **`C3`** / `C4` | **`1`** / `14` | — / `14` (`1..14`) | **`2.694`** *(−22,5×)* / `2.726` | **`99`** / `130` | **`155`** / `205` | `C3/C4_KB5a_2026-12-11.sqlplan` |

*(Ghi chú: CPU/Elapsed đối chiếu của `C1`/`C2` ở bảng `KB5a` được đo lại bằng hint `WITH (INDEX(CX_CHECK_IN_ThoiGianVao))`, đã xác minh trùng khớp `Logical Reads` với lần đo gốc trước khi chạy `04_indexes.sql`.)*

### 4.4. Kiểm chứng Partition Elimination — Truy vấn có cận dưới `KB5b` (`DATETIME2(0)`)

| Ca kiểm thử (`CN01`) | `C1` Base Unpart | `C2` Base Part | `C3` Tuned Unpart | **`C4` Tuned Part (`hasPtnId=True`)** |
|---|---|---|---|---|
| **1 ngày (`2026-11-15`)** | `194` LR \| `53 ms` | `198` LR \| `48 ms` | `12` LR \| `3 ms` | **`1` phân vùng (`P13`), `12` LR \| `7 ms`** |
| **Biên tháng (`2026-11-30..12-01`)** | `390` LR \| `58 ms` | `390` LR \| `36 ms` | `21` LR \| `6 ms` | **`2` phân vùng (`P13..P14`), `24` LR \| `6 ms`** |

**Kết luận cốt lõi cho `KB5` (`I2` vs Partitioning):**
1. **Bước nhảy tốc độ 80× (`16.089 ms → 200 ms`) đến từ Covering Index `I2`**, không có Key Lookup; đặt `ThoiGianRa` ở `INCLUDE` nên thao tác check-out chỉ cập nhật tại chỗ trên trang lá.
2. **Đánh đổi của Partitioning khi thiếu cận dưới (`KB5a`):** Do `MaCN` đứng trước trong `I2` còn `CHECK_IN` phân vùng theo `ThoiGianVao`, `C4` phải seek lặp qua `13–14` phân vùng (khiến `C4` nhỉnh hơn `+30..+32` LR, ~`+1,2%` so với `C3`).
3. **Partition Elimination hoạt động đúng khi có cận dưới `DATETIME2(0)`** (`KB5b`: `1`–`2` phân vùng). Lưu ý tránh truyền hằng chuỗi trần không ép kiểu `DATETIME2(0)` (nếu không SQL Server sẽ đọc đủ `15` phân vùng).

---

## 5. So sánh `KB6`: `SUMMARY` (`TH_DOANH_THU_NGAY`) vs `SOURCE` (`HOA_DON`)

Số liệu thực đo từ log `bench/C3_messages.txt` (`FitLifeHub` Tuned — `C4` cho `Logical Reads` giống hệt, `3D` ở `C4`: `SUMMARY 13 ms` vs `SOURCE 2.199 ms`):

| Ca đo | Phạm vi | `SUMMARY` (`TH_DOANH_THU_NGAY`) | `SOURCE` (`HOA_DON` + `CTHD`) | Mức giảm `LR` |
|---|---|---|---|---:|
| **`3A`** | 1 ngày, `CN01` (`2026-12-09`) | **`2` LR** \| CPU `0 ms` \| Elp **`0 ms`** | `7.588` LR (`HD 5.730` + `CTHD 1.858`) \| CPU `656 ms` \| Elp **`178 ms`** | **`3.794×`** |
| **`3B`** | 1 tháng, `CN01` (`2026-11`) | **`5` LR** \| CPU `0 ms` \| Elp **`1 ms`** | `7.588` LR \| CPU `673 ms` \| Elp **`192 ms`** | **`1.518×`** |
| **`3C`** | 1 tháng, toàn hệ thống (`2026-11`) | **`29` LR** (`TH 5` + `CN 24`) \| CPU `2 ms` \| Elp **`2 ms`** | `8.944` LR (`HD 5.462` + `CTHD 3.458` + `CN 24`) \| CPU `426 ms` \| Elp **`662 ms`** | **`308×`** |
| **`3D`** | **12 tháng, toàn hệ thống** | **`55` LR** (`TH 31` + `CN 24`) \| CPU `10 ms` \| Elp **`19 ms`** | **`8.987` LR** (`HD 5.462` + `CTHD 3.501` + `CN 24`) \| CPU `1.808 ms` \| Elp **`2.796 ms`** | **`163×`** *(nhanh hơn ~147×)* |
| **`3E`** | `usp_BaoCao_DoanhThuNgay` (`CN01`, `2026-11`) | **`9` LR** \| CPU `0 ms` \| Elp **`2 ms`** | `7.592` LR \| CPU `1.148 ms` \| Elp **`415 ms`** | **`844×`** |

- **Kiểm chứng tính đúng đắn:** `MismatchRowCount = 0` trên toàn bộ 12 chi nhánh tháng `2026-11` (bao gồm các ca hủy sau thanh toán khác ngày — `1.945` HĐ và hủy trước thanh toán — `636` HĐ trong bộ `benchmark`).
- **Nhận xét:** Chiến lược hạ chuẩn bảng tổng hợp `TH_DOANH_THU_NGAY` (`0,24 MB`) mang lại hiệu quả vượt trội (**`2,8 s → 19 ms`** ở báo cáo 12 tháng toàn chuỗi), đồng thời tránh được việc đánh thêm index ngày trên `HOA_DON` (giữ tốc độ ghi cho `KB7`/`KB8`).

---

## 6. Quy trình đối soát bảo vệ (`dbo.usp_DoiSoat_DoanhThuNgay`)

Để đồng bộ bảng tổng hợp `TH_DOANH_THU_NGAY` mà **không gây deadlock với giao dịch thanh toán/hủy (`KB7`/`KB8`)** và **không mất dữ liệu (*lost update*)**, thủ tục áp dụng đúng quy trình bảo vệ 4 bước:

```mermaid
flowchart TD
    A["Bắt đầu: EXEC usp_DoiSoat_DoanhThuNgay<br/>(@MaCN, @NgayDoiSoat, @MaNVThucHien)"] --> B{"@MaNVThucHien IS NULL?<br/>(BGĐ / SQL Agent Job)"}
    B -->|Không| C{"Đang làm + Quản lý chi nhánh<br/>+ ChiNhanhHienTai = @MaCN?"}
    C -->|Sai| E["THROW 50608<br/>Không có quyền đối soát"]
    C -->|Đúng| D
    B -->|Đúng| D["BEGIN TRANSACTION"]
    D --> F["Bước 1 — Khóa trước dòng / khoảng khóa<br/>TH_DOANH_THU_NGAY WITH (UPDLOCK, HOLDLOCK)<br/>WHERE Ngay = @NgayDoiSoat AND MaCN = @MaCN"]
    F --> G["Bước 2 — Đọc nguồn 1 câu lệnh duy nhất dưới RCSI<br/>dbo.fn_FL06_NguonDoanhThuNgay(@MaCN, @Ngay, @Ngay)<br/>(KHÔNG xin khóa ghi lên HOA_DON)"]
    G --> H{"So sánh giá trị Cũ vs Mới<br/>(SoHoaDon, DoanhThuSP, DoanhThuGoi)"}
    H -->|Tồn tại & lệch| I["UPDATE về giá trị Mới<br/>(đưa về 0 nếu hết phát sinh) -> UPDATED"]
    H -->|Tồn tại & khớp| J["Không ghi -> NO_CHANGE"]
    H -->|Chưa có & có phát sinh| K["INSERT dòng mới -> INSERTED"]
    H -->|Chưa có & không phát sinh| L["Giữ bảng gọn -> NO_DATA"]
    I --> M["COMMIT TRANSACTION<br/>Trả bộ cột *Cu / *Moi & TrangThaiXuLy"]
    J --> M
    K --> M
    L --> M
```

**Vì sao quy trình này an toàn tuyệt đối?**
1. **Không đảo ngược thứ tự khóa (`KB7`/`KB8`):** Giao dịch bán lẻ khóa theo thứ tự `HOA_DON → ... → TH_DOANH_THU_NGAY`. Thủ tục đối soát **không bao giờ xin khóa ghi lên `HOA_DON`**, chỉ giữ khóa trên `(Ngay, MaCN)` của `TH_DOANH_THU_NGAY` (mắt xích cuối cùng) → **triệt tiêu chu trình deadlock**.
2. **Bảo vệ cả dòng chưa tồn tại:** `HOLDLOCK` giữ *range lock* trên khóa chính `(Ngay, MaCN)`, ngăn `KB7`/`KB8` chèn dòng mới song song vào đúng ngày đang đối soát.
3. **Nhất quán snapshot dưới RCSI:** Đọc nguồn trong **1 câu lệnh `SELECT` duy nhất** sau khi đã giữ khóa → nhìn thấy toàn bộ giao dịch `KB7`/`KB8` đã commit trước đó; giao dịch mới phát sinh phải chờ giải phóng khóa `(Ngay, MaCN)`.
4. **Idempotent & phân quyền rõ ràng:** Chạy lặp lại nhiều lần cho cùng kết quả; kiểm soát mã lỗi đầy đủ: `50605` (trống `MaCN`), `50606` (trống ngày), `50607` (không tìm thấy CN), **`50608`** (nhân viên không có quyền đối soát chi nhánh này).

---

## 7. Bộ ảnh Execution Plan SSMS minh chứng

Toàn bộ 8 ảnh chụp Actual Execution Plan từ **SSMS** đã được lưu tại `docs/report/figures/` và gắn trực tiếp dưới đây.

| Hình | File `.sqlplan` nguồn | Tên ảnh | Điểm nổi bật đọc trực tiếp từ ảnh |
|---|---|---|---|
| **Hình 1** | [KB5_1_Unpart_Baseline.sqlplan](../../bench/plans/fl13/KB5_1_Unpart_Baseline.sqlplan) | `figures/kb5_c1_baseline.png` | `Clustered Index Seek CX_CHECK_IN_ThoiGianVao` (`Cost: 75%`, `2.850s`), **`Actual Logical Reads = 700.116`**, **`Actual Number of Rows Read = 74.676.888`** (chỉ trả `20.196` dòng), `Actual Scans = 12`, kèm gợi ý **`Missing Index (Impact 77.8476)`** |
| **Hình 2** | [KB5_2_Unpart_CoveringIdx.sqlplan](../../bench/plans/fl13/KB5_2_Unpart_CoveringIdx.sqlplan) | `figures/kb5_c3_covering_idx.png` | `Index Seek IX_CHECK_IN_MaCN_ThoiGianVao` (`Cost: 33%`, **`0.097s`**), **`Actual Logical Reads = 31.332`** *(↓22,3×)*, **`Actual Scans = 12`**, `Actual Number of Rows Read = 5.987.340`, `0` Key Lookup |
| **Hình 3** | [KB5_3_Part_CoveringIdx.sqlplan](../../bench/plans/fl13/KB5_3_Part_CoveringIdx.sqlplan) | `figures/kb5_c4_part_covering.png` | `Index Seek IX_CHECK_IN_MaCN_ThoiGianVao` (`0.098s`), **`Actual Logical Reads = 31.716`**, **`Actual Scans = 168`** (`12 × 14`), **`Actual Partition Count = 14`**, **`Actual Partitions Accessed = 1..14`** |
| **Hình 4** | [PartitionElim_1_SingleDay_P13.sqlplan](../../bench/plans/fl13/PartitionElim_1_SingleDay_P13.sqlplan) | `figures/kb5_elim_1day_p13.png` | `Index Seek` (`0.000s`), **`Actual Logical Reads = 12`**, `Actual Scans = 1`, `Actual Number of Rows Read = 1.563`, **`Actual Partition Count = 1`**, **`Actual Partitions Accessed = 13`** |
| **Hình 5** | [PartitionElim_2_MonthBoundary_P13_P14.sqlplan](../../bench/plans/fl13/PartitionElim_2_MonthBoundary_P13_P14.sqlplan) | `figures/kb5_elim_boundary_p13_p14.png` | `Index Seek` (`0.000s`), **`Actual Logical Reads = 24`**, `Actual Scans = 2`, `Actual Number of Rows Read = 3.346`, **`Actual Partition Count = 2`**, **`Actual Partitions Accessed = 13..14`** |
| **Hình 6** | [C3_KB5_SP_2026-11-15.sqlplan](../../bench/plans/C3_KB5_SP_2026-11-15.sqlplan) | `figures/kb5_sp_dop8_spool.png` | `Index Seek IX_CHECK_IN_MaCN_ThoiGianVao` (`1.144s`, `Parallel = True`, `Ordered = True`), **`Number of Executions = 8`** (bằng chứng lặp seek dưới `DOP = 8`) |
| **Hình 7** | [C3_KB6_Source_12m_All.sqlplan](../../bench/plans/C3_KB6_Source_12m_All.sqlplan) | `figures/kb6_source_12m.png` | 2 nhánh `Clustered Index Scan HOA_DON` (`20%` mỗi nhánh) + 2× `CHI_TIET_HOA_DON` (`15%` mỗi nhánh) → 2× `Merge Join (Inner Join)` → `Concatenation` → 2× `Hash Match (Aggregate)` → `Nested Loops` với `CHI_NHANH` (`Sort 1.137s`) |
| **Hình 8** | [C3_KB6_Summary_1m_All_PK.sqlplan](../../bench/plans/C3_KB6_Summary_1m_All_PK.sqlplan) | `figures/kb6_summary_1m_all.png` | Ca `3C` (1 tháng `2026-11`, toàn chuỗi): `Clustered Index Seek PK_TH_DOANH_THU_NGAY` (`Cost: 14%`, **`0.000s`**), **`Actual Logical Reads = 5`**, `Actual Scans = 1`, `360` dòng (`12 CN × 30 ngày`) |

### Hình 1 — `KB5` `C1` Baseline (`FitLifeHub`, chưa có `I2`)
![KB5 C1 Baseline](figures/kb5_c1_baseline.png)
*Nhận xét:* SSMS gợi ý `Missing Index (Impact 77.8476)` trên `CHECK_IN ([MaCN], [ThoiGianVao], [ThoiGianRa]) INCLUDE ([MaHV])`. Trong thiết kế chốt `I2`, nhóm chủ động **đưa `ThoiGianRa` xuống `INCLUDE`** (không đặt ở Key) để khi check-out (`UPDATE ThoiGianRa`) chỉ cập nhật tại chỗ trên trang lá, tránh di chuyển dòng trong cây B-tree.

### Hình 2 — `KB5` `C3` Tuned Unpartitioned (`FitLifeHub` + `I2`)
![KB5 C3 Covering Index](figures/kb5_c3_covering_idx.png)
*Nhận xét:* `Actual Logical Reads` giảm mạnh từ **`700.116 → 31.332` (`↓22,3×`)**, thời gian toán tử từ `2.850s → 0.097s`, hoàn toàn không phát sinh Key Lookup.

### Hình 3 — `KB5` `C4` Tuned Partitioned (`FitLifeHubPartitioned` + aligned `I2`)
![KB5 C4 Partitioned + Covering Index](figures/kb5_c4_part_covering.png)
*Nhận xét:* Vì `KB5` tổng quát giữ lượt vào từ ngày trước còn mở qua đêm (không có cận dưới `ThoiGianVao`), SQL Server vẫn truy cập **`14` phân vùng (`1..14`)**, khiến `Actual Scans` tăng từ `12 → 168` (`12 × 14`) và logical reads tăng nhẹ `+384` LR (`31.332 → 31.716`).

### Hình 4 — Kiểm chứng Partition Elimination: `1` ngày giữa tháng (`CN01`, `2026-11-15`)
![KB5 Partition Elimination 1 day](figures/kb5_elim_1day_p13.png)
*Nhận xét:* Khi có cận dưới ép kiểu đúng `DATETIME2(0)`, SQL Server loại bỏ toàn bộ các phân vùng khác, chỉ đọc **`1` phân vùng (`P13`)**, **`12` Logical Reads**, `0.000s`.

### Hình 5 — Kiểm chứng Partition Elimination: `2` ngày qua biên tháng (`CN01`, `2026-11-30..12-01`)
![KB5 Partition Elimination month boundary](figures/kb5_elim_boundary_p13_p14.png)
*Nhận xét:* Truy vấn vắt qua biên tháng 11→12 chỉ đọc đúng **`2` phân vùng (`13..14`)**, **`24` Logical Reads**, `0.000s`.

### Hình 6 — Phát hiện tối ưu `KB5-SP` dưới `DOP = 8` (`C3`, `2026-11-15`)
![KB5 SP DOP 8](figures/kb5_sp_dop8_spool.png)
*Nhận xét:* Toán tử `Index Seek` bên trong CTE `LuotLienQuan` bị thực thi **`Number of Executions = 8`** (`Parallel = True`, `1.144s`), lý giải khuyến nghị tách bảng tạm `#LuotLienQuan` hoặc thêm `OPTION (MAXDOP 1)` ở Mục 4.2.

### Hình 7 — `KB6` `SOURCE` (`12` tháng, toàn hệ thống — ca `3D`)
![KB6 SOURCE 12m All](figures/kb6_source_12m.png)
*Nhận xét:* Phải quét toàn bộ 2 nhánh trên `HOA_DON` và `CHI_TIET_HOA_DON` (`221.101 / 226.690` và `220.860 / 226.690` dòng), kết hợp 2 phép `Merge Join` + `Concatenation` + 2 phép `Hash Match (Aggregate)` và `Sort` (`1.137s` trong cây plan này; `2.796 ms` ở log `C3`).

### Hình 8 — `KB6` `SUMMARY` (`1` tháng `2026-11`, toàn hệ thống — ca `3C`)
![KB6 SUMMARY 1m All](figures/kb6_summary_1m_all.png)
*Nhận xét:* Đọc trực tiếp bảng tổng hợp `TH_DOANH_THU_NGAY` qua `Clustered Index Seek PK_TH_DOANH_THU_NGAY` gọn nhẹ chỉ mất **`5` Logical Reads**, `1` scan, `360` dòng (`12 CN × 30 ngày`), **`0.000s`**. *(Lưu ý phân biệt: đây là ảnh plan của ca `3C` — **1 tháng**; ca `3D` **12 tháng** theo log `C3_messages.txt` cũng cùng dạng `Clustered Index Seek` với `31` LR trên `TH_DOANH_THU_NGAY` + `24` LR `CHI_NHANH` = `55` LR, `19 ms`.)*

> *(Tuỳ chọn nếu muốn Hình 8 khớp đúng 1–1 phạm vi `12` tháng với Hình 7: chạy `EXEC dbo.usp_BaoCao_DoanhThuNgay @MaCN = NULL, @TuNgay = '2025-12-12', @DenNgay = '2026-12-11', @CheDoNguon = 'SUMMARY';` kèm `Ctrl + M` trong SSMS.)*

---

## 8. Minh chứng tích hợp ứng dụng Demo (`FL-23`)

- **Backend:** [api/src/routes/reporting.js](../../api/src/routes/reporting.js) — các route `GET /overview`, `GET /lap-day`, `POST /compare-kb5`, `GET /doanh-thu`, `POST /compare-kb6`, `POST /doi-soat`, `POST /chi-nhanh`, `PATCH /chi-nhanh/:maCN`.
- **Frontend:** [web/src/tabs/ReportingTab.jsx](../../web/src/tabs/ReportingTab.jsx) — thống nhất bảng màu **Jade Pebble Morning** (`#7B9669`, `#6C8480`, `#E6E6E6`, `#BAC8B1`, `#404E3B`), gồm 3 sub-tab:
  - **`KB5 · Lấp đầy theo giờ`:** bảng 16 khung giờ + thanh bar so sánh trực tiếp `Baseline` vs `Tuned` và kiểm tra khớp `16/16` dòng.
  - **`KB6 · Doanh thu & Đối soát`:** nút chuyển `SUMMARY` vs `SOURCE` + thanh bar so sánh tốc độ + `Mismatch = 0` + form đối soát sửa bảo vệ (`usp_DoiSoat_DoanhThuNgay`, demo chặn `#50608`).
  - **`FL-07 · Quản trị chi nhánh`:** tạo chi nhánh mới (khởi tạo `TON_KHO = 0`), sửa thông tin, thêm/gỡ dịch vụ kèm badge số cổng quét và demo chặn lỗi `#50005`.

*(Đề xuất chụp thêm 3 ảnh màn hình giao diện thực tế từ `http://localhost:5173`: `figures/ui_kb5_compare.png`, `figures/ui_kb6_compare.png`, `figures/ui_fl07_block50005.png` để nối liền mạch phần phân tích CSDL và ứng dụng demo.)*

---

## 9. Checklist nghiệm thu trước khi ghép vào báo cáo chung

- [x] Đã loại bỏ toàn bộ số liệu cũ (`6.459.435`, `161.691`, `221.169`, `7.300.001`, `555.000`) và kiểu cột cũ (`VARCHAR(20)`, `DECIMAL(19,2)`, `Hang`).
- [x] Đã tách bạch rõ `KB5-SP` (`16.089 ms → 200 ms`, `FL13-FL16`), `KB5-SP DOP=8` (`Report_KB5_KB6.md`), `KB5a` (`3.145 ms → 169 ms`), và `KB5b` (Partition Elimination `1–2` phân vùng).
- [x] Đã đối chiếu `KB6` `3A–3E` khớp với log gốc `bench/C3_messages.txt` và `bench/C4_messages.txt` (`3D`: `2.796 ms → 19 ms`, `8.987 → 55` LR).
- [x] Đã giải thích rõ lý do giữ `I2` và bác bỏ `H2`.
- [x] Đã hoàn thiện sơ đồ + mô tả quy trình đối soát bảo vệ (`usp_DoiSoat_DoanhThuNgay`).
- [x] Đã nhúng đủ 8 ảnh Execution Plan từ SSMS vào `docs/report/figures/` và đối chiếu khớp số liệu từng chú thích ở Mục 7 (gồm ghi chú phân biệt Hình 8 là ca `3C` 1 tháng).
- [ ] *(Khuyến nghị)* Dọn các file trùng đuôi `.png.png` cũ trong `docs/report/figures/` trước khi commit.
- [ ] Chụp 3 ảnh giao diện Demo App FL-23 (KB5, KB6, FL-07 chặn `#50005`) chèn vào Mục 8.
- [ ] Kiểm tra khớp số liệu với phần `FL-13/FL-16` của Bảo khi xuất PDF nộp nhóm.
