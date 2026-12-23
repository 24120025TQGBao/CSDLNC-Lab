# FL-13: Benchmark Phân vùng `CHECK_IN` & Đường truy cập Check-in (KB1, KB2, KB5)

- **Ticket:** `[FL-13]` — Người phụ trách: **Bảo** (phụ thuộc `FL-01`, `FL-05`)
- **Môi trường đo:** SQL Server 2022 Developer (`sqlserver-bc4`, `Vietnamese_100_CI_AS`, `RCSI ON`)
- **Dữ liệu đo (nạp giống hệt nhau & pass `verify.sql` trên cả 2 DB):**
  - `HOI_VIEN`: **80.000** | `HOA_DON`: **163.872** | `CHECK_IN`: **6.423.103** | `LICH_HEN_PT`: **160.061**
- **Script đo:** [bench/FL13_checkin_partition_benchmark.sql](../bench/FL13_checkin_partition_benchmark.sql)
- **Actual Execution Plans (`.sqlplan`):** 6 file đối chiếu trong [bench/plans/fl13/](../bench/plans/fl13/)

---

## 1. Tính nhất quán cấu trúc giữa 2 DB (AC #3)

Khóa gom cụm, khóa chính toàn cục và chỉ mục duy nhất lượt mở được giữ **giống hệt nhau về khóa và ngữ nghĩa** trên cả `FitLifeHub` (không phân vùng) và `FitLifeHubPartitioned` (phân vùng tháng theo `ThoiGianVao`):

| Chỉ mục trên `CHECK_IN` | Vai trò | Cột khóa / `INCLUDE` / `WHERE` | `FitLifeHub` | `FitLifeHubPartitioned` | Số dòng | Dung lượng |
|---|---|---|---|---|---:|---:|
| `CX_CHECK_IN_ThoiGianVao` | Clustered Key | `(ThoiGianVao, MaCheckIn)` *(16B cố định)* | `PRIMARY` | **`ps_CheckIn_Thang`** *(aligned)* | 6.423.103 | 470,45 / 472,30 MB |
| `PK_CHECK_IN` | Khóa chính toàn cục | `(MaCheckIn)` | `PRIMARY` | `PRIMARY` *(non-aligned)* | 6.423.103 | 224,57 MB |
| `UX_CHECK_IN_LuotMo` | Chặn 2 lượt mở (BR 48) | `(MaHV) WHERE ThoiGianRa IS NULL` | `PRIMARY` | `PRIMARY` *(non-aligned)* | **12** | **0,02 MB** |
| `IX_CHECK_IN_MaCN_ThoiGianVao` | Covering Index cho KB5 *(bật ở bản Tuned)* | `(MaCN, ThoiGianVao) INCLUDE (ThoiGianRa, MaHV)` | `PRIMARY` | **`ps_CheckIn_Thang`** *(aligned)* | 6.423.103 | 262,50 / 262,59 MB |

*(Phân vùng `pf_CheckIn_Thang` gồm 15 phân vùng tháng `RANGE RIGHT` từ `< 2025-12-01` đến `>= 2027-01-01`; trong đó `P13` = tháng 11/2026 có 601.344 dòng, `P14` = tháng 12/2026 có 220.029 dòng.)*

---

## 2. Kết quả đo từng Kịch bản (Rõ Đầu vào → Đầu ra → So sánh)

### Bài đo 1 — KB1 & KB2: Vòng đời Check-in vào cổng + Check-out (`< 50 ms`)
- **Thủ tục chạy:** `dbo.usp_CheckIn_VaoCong` (KB1) tiếp nối bởi `dbo.usp_CheckIn_CheckOut` (KB2)
- **Đầu vào:** 1 hội viên đang hoạt động có gói `GYM` hiệu lực, không có lượt mở; `@ThoiGianVao = 2026-12-12 10:00:00`, `@ThoiGianRa = 2026-12-12 11:00:00`.
- **Đầu ra:** Tạo 1 lượt `CHECK_IN` mới (`ThoiGianRa = NULL`), sau đó đóng đúng lượt đó (`ThoiGianRa = 11:00:00`).
- **So sánh:** Trước vs. Sau khi thêm `IX_HOA_DON_MaHV_TrangThai (MaHV, TrangThai)` trên cả 2 DB:

| Cấu hình | Database | Tổng thời gian (KB1 + KB2) | CPU | `HOA_DON` Reads | `CHECK_IN` Reads | Đạt `< 50 ms`? |
|---|---|---:|---:|---:|---:|:---:|
| Baseline *(chưa có index `HOA_DON`)* | `FitLifeHub` | **66 ms** | 56 ms | **2.734** | 45 | ❌ Vượt 50 ms |
| Baseline *(chưa có index `HOA_DON`)* | `FitLifeHubPartitioned` | **69 ms** | 63 ms | **2.734** | 42 | ❌ Vượt 50 ms |
| Tuned *(+ `IX_HOA_DON_MaHV_TrangThai`)* | `FitLifeHub` | **10 ms** *(riêng KB1 ~5–6 ms)* | **2 ms** | **6** *(↓455×)* | 45 | ✅ Đạt |
| Tuned *(+ `IX_HOA_DON_MaHV_TrangThai`)* | `FitLifeHubPartitioned` | **10 ms** *(riêng KB1 ~5–6 ms)* | **4 ms** | **6** *(↓455×)* | 42 | ✅ Đạt |

---

### Bài đo 2 — KB2 & KB1: Đường truy cập tra lượt mở theo Hội viên (AC #2)
- **Thủ tục / Truy vấn:**
  - *Trường hợp có lượt mở (KB2):* `EXEC dbo.usp_CheckIn_TraLuotMo @MaHV = <HV có lượt mở>`
  - *Trường hợp không có lượt mở (bước chặn KB1):* `EXISTS (SELECT 1 FROM dbo.CHECK_IN WHERE MaHV = @MaHV AND ThoiGianRa IS NULL)`
- **Đầu ra:**
  - Có lượt mở: trả về đúng **1 dòng** (`MaCheckIn, MaHV, MaCN, MaGoiDaMua, MaThietBi, ThoiGianVao`).
  - Không có lượt mở: trả về **`CoLuotMo = 0`**.
- **So sánh:** Không phân vùng vs. Có phân vùng (kiểm chứng không có *date-based partition elimination*):

| Trường hợp | Database | Đường truy cập trên Plan | Partition Elimination theo ngày? | `CHECK_IN` Reads | Elapsed | File `.sqlplan` |
|---|---|---|---|---:|---:|---|
| KB2 — Có lượt mở | `FitLifeHub` (Không phân vùng) | Seek `UX_CHECK_IN_LuotMo` → 1 Key Lookup `CX` | Không | **11** | 0–2 ms | — |
| KB2 — Có lượt mở | `FitLifeHubPartitioned` | Seek global `UX_CHECK_IN_LuotMo` (`Partitioned=False`) → 1 Key Lookup `CX` (`P14`) | **Không** *(chỉ lọc `MaHV`)* | **11** | 0–2 ms | `KB2_OpenVisit_GlobalSeek_Part.sqlplan` |
| KB1 — Không có lượt mở | Cả 2 DB | Seek global `UX_CHECK_IN_LuotMo` (`0` dòng → 0 Key Lookup) | **Không** *(chỉ lọc `MaHV`)* | **4** | 0–3 ms | — |

---

### Bài đo 3 — KB5: Báo cáo lấp đầy theo giờ tại biên tháng (AC #1)
- **Thủ tục chạy:** `EXEC dbo.usp_BaoCao_LapDayTheoGio @MaCN = 'CN01', @NgayBaoCao = '2026-12-01'`
- **Đầu vào:** Chi nhánh `'CN01'`, ngày biên tháng `'2026-12-01'`.
- **Đầu ra:** **16 dòng** ứng với 16 mốc đầu giờ mở cửa `06:00–21:00` (`SoHoiVienHienDien`, `SucChuaToiDa`, `TyLeLapDayPhanTram`), tính cả các lượt vào từ ngày trước còn mở qua đêm.
- **So sánh:** Tách riêng tác động của **Partitioning** vs. **Covering Index (`IX_CHECK_IN_MaCN_ThoiGianVao`)**:

| Cấu hình | Database | Index dùng trên `CHECK_IN` | Actual Partition Count | `CHECK_IN` Reads | Elapsed | File `.sqlplan` |
|---|---|---|---:|---:|---:|---|
| 1. Không phân vùng — Baseline | `FitLifeHub` | `CX_CHECK_IN_ThoiGianVao` | N/A | **700.116** | **16.089 ms** | `KB5_1_Unpart_Baseline.sqlplan` |
| 2. Phân vùng — Baseline | `FitLifeHubPartitioned` | `CX_CHECK_IN_ThoiGianVao` | **14** (`P1..P14`) | **702.876** | **5.826 ms** | — |
| 3. Không phân vùng + Covering Index | `FitLifeHub` | `IX_CHECK_IN_MaCN_ThoiGianVao` | N/A | **31.332** *(↓22,3×)* | **200 ms** *(↓80×)* | `KB5_2_Unpart_CoveringIdx.sqlplan` |
| 4. Phân vùng + Aligned Covering Index | `FitLifeHubPartitioned` | `IX_CHECK_IN_MaCN_ThoiGianVao` | **14** (`P1..P14`) | **31.716** *(↓22,2×)* | **216 ms** *(↓27×)* | `KB5_3_Part_CoveringIdx.sqlplan` |

> **Giải thích:** Vì KB5 phải giữ lượt vào từ ngày trước còn mở qua đêm (`ThoiGianVao <= @MocCuoi`, không có cận dưới ngày), SQL Server chỉ loại bỏ được phân vùng tương lai (`P15`), nên vẫn đọc `P1..P14`. Bước nhảy tốc độ **80×** (`16,1 s → 200 ms`) đến từ **Covering Index**.

---

### Bài đo 4 — Lọc theo Chi nhánh & Khoảng ngày trên `CHECK_IN` (Kiểm chứng Partition Elimination — AC #1)
- **Truy vấn:** `SELECT COUNT(*) AS SoLuot FROM dbo.CHECK_IN WHERE MaCN = 'CN01' AND ThoiGianVao >= CAST(@Tu AS DATETIME2(0)) AND ThoiGianVao < CAST(@Den AS DATETIME2(0))`
- **Đầu vào & Đầu ra:**
  - *4a (1 ngày giữa tháng):* `2026-11-15 00:00` → `2026-11-16 00:00` ⇒ Đầu ra: **`SoLuot = 1.563`**
  - *4b (2 ngày qua biên tháng 11→12):* `2026-11-30 00:00` → `2026-12-02 00:00` ⇒ Đầu ra: **`SoLuot = 3.346`**
- **So sánh:**

| Trường hợp | Cấu hình | Actual Partition Count | `CHECK_IN` Reads | Elapsed | File `.sqlplan` |
|---|---|---:|---:|---:|---|
| 4a — 1 ngày giữa tháng | Không phân vùng (Baseline → + Index) | N/A | `192` → **`12`** *(↓16×)* | `4 ms` → `4 ms` | — |
| 4a — 1 ngày giữa tháng | Phân vùng (Baseline → + Aligned Index) | **`1`** (`P13`) | `192` → **`12`** *(↓16×)* | `4 ms` → **`1 ms`** | `PartitionElim_1_SingleDay_P13.sqlplan` |
| 4b — Qua biên tháng | Không phân vùng (Baseline → + Index) | N/A | `380` → **`21`** *(↓18×)* | `8 ms` → `1 ms` | — |
| 4b — Qua biên tháng | Phân vùng (Baseline → + Aligned Index) | **`2`** (`P13..P14`) | `382` → **`24`** *(↓16×)* | `8 ms` → **`2 ms`** | `PartitionElim_2_MonthBoundary_P13_P14.sqlplan` |

> **Phát hiện thực tế về ép kiểu (`DATETIME` vs `DATETIME2(0)`):** Nếu viết hằng chuỗi trần `'2026-11-15T00:00:00'` mà không ép `DATETIME2(0)` (khớp kiểu `pf_CheckIn_Thang`), SQL Server **không loại bỏ phân vùng** (`Actual Partition Count = 15`, đọc cả `P1..P15`, reads tăng từ `12 → 59`). Dùng biến/ép kiểu đúng `DATETIME2(0)` mới cho loại bỏ chính xác `1` và `2` phân vùng.

---

## 3. Cách mở 6 file `.sqlplan` để xem & chụp ảnh

Mở trực tiếp 6 file trong [bench/plans/fl13/](../bench/plans/fl13/) bằng **SSMS** hoặc **VS Code** (extension `SQL Server (mssql)`), click vào hộp `Index Seek` trên `CHECK_IN` → xem **Properties** (`Actual Partition Count`, `Actual Partitions Accessed`):

1. **So sánh KB5 (Index vs. Partition):** `KB5_1_Unpart_Baseline.sqlplan` → `KB5_2_Unpart_CoveringIdx.sqlplan` → `KB5_3_Part_CoveringIdx.sqlplan`
2. **Chứng minh Partition Elimination (1 ngày vs. biên tháng):** `PartitionElim_1_SingleDay_P13.sqlplan` → `PartitionElim_2_MonthBoundary_P13_P14.sqlplan`
3. **Chứng minh KB2 tìm theo `MaHV` không loại bỏ phân vùng:** `KB2_OpenVisit_GlobalSeek_Part.sqlplan`
