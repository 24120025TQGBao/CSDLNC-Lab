# FL-13: Benchmark Phân vùng `CHECK_IN` & Đường truy cập theo Hội viên (KB1, KB2, KB5)

- **Ticket:** `[FL-13]` — Người phụ trách: **Bảo** (phụ thuộc `FL-01`, `FL-05`)
- **Môi trường đo:** Microsoft SQL Server 2022 Developer (`mcr.microsoft.com/mssql/server:2022-latest`, container `sqlserver-bc4`, collation `Vietnamese_100_CI_AS`, `RCSI ON`)
- **Bộ dữ liệu chung:** `seed-data/benchmark` (`seed = 262701`, `as_of = 2026-12-12`) nạp giống hệt nhau và đã pass `data-gen/verify.sql` trên cả 2 DB:
  - `HOI_VIEN`: **80.000** dòng | `HOA_DON`: **163.872** dòng | `CHECK_IN`: **6.423.103** dòng | `LICH_HEN_PT`: **160.061** dòng
- **Script đo:** [bench/FL13_checkin_partition_benchmark.sql](../bench/FL13_checkin_partition_benchmark.sql)
- **Actual Execution Plans (`.sqlplan`):** 6 file đại diện trong [bench/plans/fl13/](../bench/plans/fl13/) (so sánh trực tiếp Unpartitioned vs Partitioned, Baseline vs Covering Index, biên tháng & KB2).

---

## 1. Xác nhận tính nhất quán cấu trúc giữa 4 cấu hình (AC #3)

Khóa gom cụm (`CX_CHECK_IN_ThoiGianVao`), khóa chính toàn cục (`PK_CHECK_IN`), và chỉ mục duy nhất có lọc lượt mở (`UX_CHECK_IN_LuotMo`) giữ nguyên khóa và ngữ nghĩa trên cả 4 cấu hình (`C1`–`C4`):

| Index trên `dbo.CHECK_IN` | Loại | Key / Filter | `FitLifeHub` (`C1`/`C3`) | `FitLifeHubPartitioned` (`C2`/`C4`) | Số dòng | Dung lượng (MB) |
|---|---|---|---|---|---:|---:|
| `CX_CHECK_IN_ThoiGianVao` | `UNIQUE CLUSTERED` | `(ThoiGianVao, MaCheckIn)` (16B cố định) | `PRIMARY` | **`ps_CheckIn_Thang`** *(aligned)* | 6.423.103 | 470,45 / 472,30 |
| `PK_CHECK_IN` | `UNIQUE NONCLUSTERED` (PK) | `(MaCheckIn)` | `PRIMARY` | `PRIMARY` *(global non-aligned)* | 6.423.103 | 224,57 |
| `UX_CHECK_IN_LuotMo` | `UNIQUE NONCLUSTERED` (Filtered) | `(MaHV) WHERE ([ThoiGianRa] IS NULL)` | `PRIMARY` | `PRIMARY` *(global non-aligned)* | **12** | **0,02** |
| `IX_CHECK_IN_MaCN_ThoiGianVao` *(chỉ bật ở `C3`/`C4`)* | `NONCLUSTERED` (Covering) | `(MaCN, ThoiGianVao) INCLUDE (ThoiGianRa, MaHV)` | `PRIMARY` | **`ps_CheckIn_Thang`** *(aligned)* | 6.423.103 | 262,50 / 262,59 |

### Phân bố 15 phân vùng tháng (`pf_CheckIn_Thang`, `RANGE RIGHT`) trên `FitLifeHubPartitioned`

| Partition # | Biên dưới (`BoundaryValue`) | Số dòng `CHECK_IN` |
|---:|---|---:|
| 1 | `< 2025-12-01` | 0 |
| 2 | `2025-12-01` | 47.435 |
| 3 | `2026-01-01` | 247.980 |
| 4 | `2026-02-01` | 406.271 |
| 5 | `2026-03-01` | 608.066 |
| 6 | `2026-04-01` | 601.679 |
| 7 | `2026-05-01` | 621.736 |
| 8 | `2026-06-01` | 601.678 |
| 9 | `2026-07-01` | 621.735 |
| 10 | `2026-08-01` | 621.735 |
| 11 | `2026-09-01` | 601.680 |
| 12 | `2026-10-01` | 621.735 |
| 13 | `2026-11-01` *(Tháng 11/2026)* | 601.344 |
| 14 | `2026-12-01` *(Tháng 12/2026)* | 220.029 |
| 15 | `2027-01-01` | 0 |

---

## 2. Kết quả đo 4 cấu hình kiểm soát (Warm-cache, `STATISTICS IO / TIME` + Actual Plan)

- **C1:** `FitLifeHub` (Không phân vùng, Baseline — chưa có `IX_CHECK_IN_MaCN_ThoiGianVao`)
- **C2:** `FitLifeHubPartitioned` (Phân vùng, Baseline — chưa có `IX_CHECK_IN_MaCN_ThoiGianVao`)
- **C3:** `FitLifeHub` (Không phân vùng + `IX_CHECK_IN_MaCN_ThoiGianVao` trên `PRIMARY`)
- **C4:** `FitLifeHubPartitioned` (Phân vùng + `IX_CHECK_IN_MaCN_ThoiGianVao` **aligned** trên `ps_CheckIn_Thang`)

### 2.1. Truy vấn theo chi nhánh & ngày, gồm cả biên tháng (AC #1)

| Truy vấn | Cấu hình | Index & Operator trên `CHECK_IN` | Actual Partition Count (Partitions) | `CHECK_IN` Logical Reads | Elapsed (ms) | File `.sqlplan` |
|---|---|---|---|---:|---:|---|
| **Q1** — 1 ngày giữa tháng (`CN01`, `2026-11-15`) | **C1** (Unpart Base) | Clustered Index Seek (`CX_CHECK_IN_ThoiGianVao`) | N/A (1) | **192** | 4 | — |
| **Q1** — 1 ngày giữa tháng (`CN01`, `2026-11-15`) | **C2** (Part Base) | Clustered Index Seek (`CX_CHECK_IN_ThoiGianVao`) | **1** (`P13`) | **192** | 4 | — |
| **Q1** — 1 ngày giữa tháng (`CN01`, `2026-11-15`) | **C3** (Unpart + CovIdx) | Index Seek (`IX_CHECK_IN_MaCN_ThoiGianVao`) | N/A (1) | **12** *(↓16×)* | 4 | — |
| **Q1** — 1 ngày giữa tháng (`CN01`, `2026-11-15`) | **C4** (Part + Aligned CovIdx) | Index Seek (`IX_CHECK_IN_MaCN_ThoiGianVao`) | **1** (`P13`) | **12** *(↓16×)* | **1** | `PartitionElim_1_SingleDay_P13.sqlplan` |
| **Q2** — Qua biên tháng (`CN01`, `2026-11-30..12-01`) | **C1** (Unpart Base) | Clustered Index Seek (`CX_CHECK_IN_ThoiGianVao`) | N/A (1) | **380** | 8 | — |
| **Q2** — Qua biên tháng (`CN01`, `2026-11-30..12-01`) | **C2** (Part Base) | Clustered Index Seek (`CX_CHECK_IN_ThoiGianVao`) | **2** (`P13..P14`) | **382** | 8 | — |
| **Q2** — Qua biên tháng (`CN01`, `2026-11-30..12-01`) | **C3** (Unpart + CovIdx) | Index Seek (`IX_CHECK_IN_MaCN_ThoiGianVao`) | N/A (1) | **21** *(↓18×)* | 1 | — |
| **Q2** — Qua biên tháng (`CN01`, `2026-11-30..12-01`) | **C4** (Part + Aligned CovIdx) | Index Seek (`IX_CHECK_IN_MaCN_ThoiGianVao`) | **2** (`P13..P14`) | **24** *(↓16×)* | **2** | `PartitionElim_2_MonthBoundary_P13_P14.sqlplan` |
| **Q3** — KB5 `usp_BaoCao_LapDayTheoGio` (`CN01`, `2026-12-01`) | **C1** (Unpart Base) | Clustered Index Seek (`CX_CHECK_IN_ThoiGianVao`) | N/A (1) | **700.116** | **16.089** | `KB5_1_Unpart_Baseline.sqlplan` |
| **Q3** — KB5 `usp_BaoCao_LapDayTheoGio` (`CN01`, `2026-12-01`) | **C2** (Part Base) | Clustered Index Seek (`CX_CHECK_IN_ThoiGianVao`) | **14** (`P1..P14`) | **702.876** | **5.826** | — |
| **Q3** — KB5 `usp_BaoCao_LapDayTheoGio` (`CN01`, `2026-12-01`) | **C3** (Unpart + CovIdx) | Index Seek (`IX_CHECK_IN_MaCN_ThoiGianVao`) | N/A (1) | **31.332** *(↓22,3×)* | **200** *(↓80×)* | `KB5_2_Unpart_CoveringIdx.sqlplan` |
| **Q3** — KB5 `usp_BaoCao_LapDayTheoGio` (`CN01`, `2026-12-01`) | **C4** (Part + Aligned CovIdx) | Index Seek (`IX_CHECK_IN_MaCN_ThoiGianVao`) | **14** (`P1..P14`) | **31.716** *(↓22,2×)* | **216** *(↓27×)* | `KB5_3_Part_CoveringIdx.sqlplan` |

### 2.2. Đường truy cập theo hội viên KB1 & KB2 (AC #2)

| Truy vấn | Cấu hình | Đường truy cập trên Execution Plan | Partition Elimination theo ngày? | `CHECK_IN` Logical Reads | Elapsed (ms) | File `.sqlplan` |
|---|---|---|---|---:|---:|---|
| **Q4** — KB2 `usp_CheckIn_TraLuotMo` *(có lượt mở)* | **C1 / C3** (Unpart) | Index Seek `UX_CHECK_IN_LuotMo` (`Partitioned=0`) → 1 Clustered Key Lookup `CX` | **Không** | **11** | 0–2 | — |
| **Q4** — KB2 `usp_CheckIn_TraLuotMo` *(có lượt mở)* | **C2 / C4** (Part) | Index Seek `UX_CHECK_IN_LuotMo` (`Partitioned=0`, global) → 1 Clustered Key Lookup `CX` (`P14`, `PartitionCount=1` qua con trỏ dòng) | **Không** *(điều kiện chỉ có `MaHV`)* | **11** | 0–2 | `KB2_OpenVisit_GlobalSeek_Part.sqlplan` |
| **Q5** — KB1 kiểm tra lượt mở *(không có lượt mở)* | **C1 / C3** (Unpart) | Index Seek `UX_CHECK_IN_LuotMo` (`Partitioned=0`, 0 dòng → 0 Key Lookup) | **Không** | **4** | 0–3 | — |
| **Q5** — KB1 kiểm tra lượt mở *(không có lượt mở)* | **C2 / C4** (Part) | Index Seek `UX_CHECK_IN_LuotMo` (`Partitioned=0`, global, 0 dòng → `CX PartitionCount=0`) | **Không** *(điều kiện chỉ có `MaHV`)* | **4** | 0–3 | — |

---

## 3. Nhận xét cốt lõi cho Báo cáo GĐ2 & Vấn đáp

1. **Covering index (`IX_CHECK_IN_MaCN_ThoiGianVao`) mới là yếu tố tạo bước nhảy hiệu năng chính, không phải riêng phân vùng:**
   - Khi cố định cấu hình không có index (`C1` vs `C2`), `Q1` đều đọc **192 trang**, `Q2` đều đọc **380–382 trang**, `Q3` (KB5) đều đọc **~700k trang**.
   - Khi bổ sung covering index `(MaCN, ThoiGianVao) INCLUDE (ThoiGianRa, MaHV)` (`C3`/`C4`), logical reads giảm **16×–22×** (`Q1`: `192 → 12`, `Q2`: `380 → 21–24`, `Q3` KB5: `700.116 → 31.332` và thời gian giảm từ **16.089 ms → 200 ms** — nhanh hơn **80×**!).
   - Lợi ích thực sự của phân vùng `CHECK_IN` nằm ở **quản trị vòng đời dữ liệu theo tháng** (dễ khoanh vùng/lưu trữ dữ liệu cũ) và **loại bỏ phân vùng** (`Actual Partition Count = 1` ở `Q1`, `= 2` ở biên tháng `Q2`), nhưng đi kèm trade-off: có 2 index non-aligned (`PK_CHECK_IN`, `UX_CHECK_IN_LuotMo`) nên không `SWITCH PARTITION` trực tiếp nếu chưa gỡ/tạo lại 2 index đó.
2. **Vì sao KB5 (`Q3`) vẫn đọc 14 phân vùng (`P1..P14`) dù truy vấn chỉ hỏi 1 ngày `2026-12-01`?**
   - Theo đặc tả `docs/demo-contract.md`, KB5 phải giữ các lượt vào từ ngày trước còn mở qua đêm nên mệnh đề lọc là `ThoiGianVao <= @MocCuoi` (**không có cận dưới `ThoiGianVao >= ...`**). Do đó SQL Server chỉ loại bỏ được phân vùng tương lai (`P15: 2027-01`) và phải đọc từ `P1..P14`.
3. **Phát hiện thực tế về ép kiểu ngầm (`DATETIME` vs `DATETIME2(0)`) — Rất đắt giá khi vấn đáp!**
   - Khi viết hằng chuỗi trần `WHERE ThoiGianVao >= '2026-11-15T00:00:00'` mà không ép kiểu `DATETIME2(0)` (khớp kiểu của `pf_CheckIn_Thang`), SQL Server **không thực hiện static partition elimination** mà chọc đủ **15/15 phân vùng** (`Actual Partition Count = 15`, làm reads tăng từ `12 → 59` ở `C4` và `192 → 240` ở `C2`).
   - Khi dùng biến/ép kiểu đúng `DATETIME2(0)` (như trong SP thực tế `usp_BaoCao_LapDayTheoGio` hoặc `CAST(... AS DATETIME2(0))`), SQL Server loại bỏ chính xác xuống còn **1 phân vùng (`P13`)** cho `Q1` và **2 phân vùng (`P13..P14`)** cho `Q2`!
4. **KB1/KB2 hoàn toàn miễn nhiễm với phân vùng theo ngày:**
   - Cả `C1`–`C4` đều seek trực tiếp trên `UX_CHECK_IN_LuotMo` (chỉ 12 dòng, `0,02 MB`, `4` reads khi không có lượt mở và `11` reads khi có lượt mở). Phân vùng không tăng tốc nhưng cũng **không làm chậm** cổng check-in.

---

## 4. Hướng dẫn mở & trình bày Execution Plans trên SSMS (cho Báo cáo & Vấn đáp)

Toàn bộ 6 file Actual Execution Plan đại diện đã được xuất sẵn trong [bench/plans/fl13/](../bench/plans/fl13/). Bạn **không cần chạy lại** nếu chỉ muốn xem/chụp ảnh cho báo cáo:

1. **Cách mở trong SSMS (Windows) hoặc VS Code (`SQL Server mssql`):** Mở trực tiếp 6 file trong `bench/plans/fl13/` theo **3 nhóm so sánh rõ ràng**:
   - **Nhóm 1 — KB5 (`usp_BaoCao_LapDayTheoGio`, Lấp đầy theo giờ):** So sánh `KB5_1_Unpart_Baseline.sqlplan` (`700k` reads, `16,1s`) vs `KB5_2_Unpart_CoveringIdx.sqlplan` (`31k` reads, `200ms`) vs `KB5_3_Part_CoveringIdx.sqlplan` (`31k` reads, `216ms`, `14` partitions) → chứng minh **Covering Index** quyết định tốc độ, còn Partitioning không tự loại bỏ phân vùng cũ do KB5 phải giữ lượt qua đêm.
   - **Nhóm 2 — Lọc theo Chi nhánh & Ngày (Partition Elimination):** So sánh `PartitionElim_1_SingleDay_P13.sqlplan` (`1` partition `P13`, `12` reads) vs `PartitionElim_2_MonthBoundary_P13_P14.sqlplan` (`2` partitions `P13..P14`, `24` reads) → chứng minh loại bỏ phân vùng hoạt động chính xác khi có khoảng ngày `DATETIME2(0)`.
   - **Nhóm 3 — KB1 / KB2 (`usp_CheckIn_TraLuotMo`, đường truy cập theo hội viên):** `KB2_OpenVisit_GlobalSeek_Part.sqlplan` (`11` reads) → chứng minh seek trên global `UX_CHECK_IN_LuotMo` (`Partitioned = False`), không có partition elimination theo ngày.
2. **Cách chỉ rõ `Actual Partition Count` cho giảng viên / chụp ảnh báo cáo:**
   - Click vào operator **`Index Seek` / `Clustered Index Seek`** trên bảng `CHECK_IN` → nhấn **`F4` (Properties)**.
   - Mở mục **`Actual Partition Count`** và **`Actual Partitions Accessed`** → sẽ thấy rõ:
     - `Q1` (`C2`/`C4`): `Actual Partition Count = 1`, `Actual Partitions Accessed = 13`.
     - `Q2` (`C2`/`C4`): `Actual Partition Count = 2`, `Actual Partitions Accessed = 13..14`.
     - `Q3` (`C2`/`C4`): `Actual Partition Count = 14`, `Actual Partitions Accessed = 1..14`.
     - `Q4` (`C2`/`C4`): `Index Seek [UX_CHECK_IN_LuotMo]` có `Partitioned = False`, sau đó `Clustered Index Seek` đọc đúng 1 dòng ở `Partition 14`.
3. **Cách xem nhanh trên Linux / trình duyệt (không cần SSMS):** Kéo thả file `.sqlplan` vào [https://www.brentozar.com/pastetheplan/](https://www.brentozar.com/pastetheplan/) hoặc cài extension **SQL Server (mssql)** trong VS Code để mở đồ họa trực tiếp.
4. **Nếu muốn chạy live trong buổi vấn đáp:** Mở [bench/FL13_checkin_partition_benchmark.sql](../bench/FL13_checkin_partition_benchmark.sql) trên SSMS kết nối tới `localhost,1433`, bật **`Include Actual Execution Plan` (`Ctrl+M`)** và chạy lần lượt trên `FitLifeHub` và `FitLifeHubPartitioned`.
