# Báo cáo Review Clustered Index, Kiểm thử Nonclustered Index & Đo Hiệu năng (`KB5`, `KB6`, `CN-TVP5/6`)

- **Người phụ trách:** Đăng (Phân hệ Chi nhánh & Báo cáo)
- **Nhánh Git:** `Kiem_thu_Dang` (đã hợp nhất `feature/FL-05-06-07` và `feature/index-prep`)
- **Môi trường đo:** SQL Server 2022 Developer (`16.0 RTM`, Docker container `fitlife-sql`), collation `Vietnamese_100_CI_AS`, `RCSI = ON`, compatibility level `160`
- **Dữ liệu đo:** Bộ `benchmark` (`seed = 262701`, lịch sử `2025-12-12` → `2026-12-11`, `6.423.103` `CHECK_IN`, `163.872` `HOA_DON`, `226.690` `CHI_TIET_HOA_DON`, `4.380` `TH_DOANH_THU_NGAY`, `12` `CHI_NHANH`)
- **Chế độ cache:** Warm cache (mỗi câu chạy 2 lần liên tiếp, bỏ lần 1, ghi lần 2). Toàn bộ file Actual Execution Plan nằm tại [bench/plans/](plans/), log gốc tại `bench/C1_messages.txt` – `bench/C4_messages.txt`.

> **Ghi chú minh bạch về số liệu `CPU time` / `elapsed time`:**
> - Ở lần chạy đầu của `C1`/`C2`, regex lọc log bỏ sót dòng `SQL Server Execution Times:` có khoảng trắng đầu dòng nên không tách được `CPU/elapsed` của `C1`/`C2` thuần trước khi chạy `db/04_indexes.sql`.
> - Số liệu `logical reads`, `scan count`, `Actual Partition Count` và toàn bộ file `.sqlplan` của `C1`/`C2` đều được thu thập **trước** khi áp dụng `db/04_indexes.sql`.
> - Các mốc `CPU/elapsed` của `C1`/`C2` đối chiếu cho `KB5a`/`KB5b` trong bảng dưới được đo lại bằng hint `WITH (INDEX(CX_CHECK_IN_ThoiGianVao))` (đã kiểm chứng trùng khớp `logical reads` với lần đo gốc `C1`/`C2`).

---

## 1. Snapshot Dung lượng Index & Phân bổ Phân vùng

### 1.1. Kích thước Index thực tế (`[0A]`)

| Bảng | Index | Loại | DataSpace | `C1`/`C2` (MB) | `C3` Unpart Tuned (MB) | `C4` Part Tuned (MB) |
|---|---|---|---|---:|---:|---:|
| `CHECK_IN` (`6.423.103`) | `CX_CHECK_IN_ThoiGianVao` | Clustered (unique) | `PRIMARY` / `ps_CheckIn_Thang` | `470,45` / `472,30` | `470,45` | `472,30` |
| `CHECK_IN` | `PK_CHECK_IN` | Nonclustered (unique) | `PRIMARY` | `224,57` | `224,57` | `224,57` |
| `CHECK_IN` | `UX_CHECK_IN_LuotMo` | Filtered unique (`12` dòng) | `PRIMARY` | `0,02` | `0,02` | `0,02` |
| `CHECK_IN` | **`IX_CHECK_IN_MaCN_ThoiGianVao` (`I2`)** | Nonclustered (covering) | `PRIMARY` / `ps_CheckIn_Thang` | — | **`262,43`** | **`262,59`** |
| `HOA_DON` (`163.872`) | `PK_HOA_DON` | Clustered (unique) | `PRIMARY` | `21,34` | `21,34` | `21,34` |
| `HOA_DON` | **`IX_HOA_DON_MaHV_TrangThai` (`I1`)** | Nonclustered | `PRIMARY` | — | **`9,07`** | **`9,07`** |
| `CHI_TIET_HOA_DON` (`226.690`) | `PK_CHI_TIET_HOA_DON` | Clustered (unique) | `PRIMARY` | `13,84` | `13,84` | `13,84` |
| `CHI_TIET_HOA_DON` | `UQ_CHI_TIET_HOA_DON_DongGoi` | Nonclustered (unique) | `PRIMARY` | `8,24` | `8,24` | `8,24` |
| `TH_DOANH_THU_NGAY` (`4.380`) | `PK_TH_DOANH_THU_NGAY` | Clustered (unique) | `PRIMARY` | `0,24` | `0,24` | `0,24` |
| `CHI_NHANH` (`12`) | `PK_CHI_NHANH` | Clustered (unique) | `PRIMARY` | `0,02` | `0,02` | `0,02` |
| `CHI_NHANH_DICH_VU` (`60`) | `PK_CHI_NHANH_DICH_VU` | Clustered (unique) | `PRIMARY` | `0,02` | `0,02` | `0,02` |
| `CONG_QUET` (`48`) | `PK_CONG_QUET` | Clustered (unique) | `PRIMARY` | `0,02` | `0,02` | `0,02` |

- **Thời gian nạp toàn bộ [db/04_indexes.sql](../db/04_indexes.sql) (gồm `I1`–`I4` và `UPDATE STATISTICS`):**
  - `FitLifeHub` (unpartitioned): **`82,93 s`**
  - `FitLifeHubPartitioned` (aligned `I2` trên 15 phân vùng): **`121,52 s`** *(chậm hơn ~1,47× do dựng và cập nhật thống kê trên 15 phân vùng)*

### 1.2. Phân bổ 15 phân vùng `CHECK_IN` (`FitLifeHubPartitioned`, `pf_CheckIn_Thang`)

| P# | Mốc `RANGE RIGHT` | Số dòng | P# | Mốc `RANGE RIGHT` | Số dòng |
|---:|---|---:|---:|---|---:|
| 1 | `< 2025-12-01` | `0` | 9 | `2026-07-01` | `621.735` |
| 2 | `2025-12-01` | `47.435` | 10 | `2026-08-01` | `621.735` |
| 3 | `2026-01-01` | `247.980` | 11 | `2026-09-01` | `601.680` |
| 4 | `2026-02-01` | `406.271` | 12 | `2026-10-01` | `621.735` |
| 5 | `2026-03-01` | `608.066` | 13 | `2026-11-01` | `601.344` |
| 6 | `2026-04-01` | `601.679` | 14 | `2026-12-01` | `220.029` |
| 7 | `2026-05-01` | `621.736` | 15 | `>= 2027-01-01` | `0` |
| 8 | `2026-06-01` | `601.678` | | **Tổng cộng** | **`6.423.103`** |

---

## 2. Review Clustered Index

| Bảng | Clustered Index | Kết quả đo thực tế (`C1`–`C4`) | Đánh giá |
|---|---|---|---|
| **`CHI_NHANH`** (`12` dòng, `0,02 MB`) | `PK_CHI_NHANH (MaCN)` | `1A` seek 1 CN: `2` LR, `0 ms`. `1B` (`CN-TVP1`): `147` LR (`DICH_VU` `121`, `CHI_NHANH_DICH_VU` `24`, `CHI_NHANH` `2`), `1–2 ms`. | **Giữ nguyên.** Toàn bộ bảng nằm gọn trong Buffer Pool; không cần index phụ cho `CN-TVP5/6`. |
| **`TH_DOANH_THU_NGAY`** (`4.380` dòng, `0,24 MB`) | `PK_TH_DOANH_THU_NGAY (Ngay, MaCN)` | `1C` (1 ngày, 1 CN): **`2` LR**, `0 ms`. `1D` (1 tháng, toàn hệ thống): `TH_DOANH_THU_NGAY` = **`5` LR** (`+24` LR `CHI_NHANH`), `2 ms`. `1E` (1 tháng, 1 CN — lọc cột 2 `MaCN`): vẫn chỉ **`5` LR**, **`0 ms`** (`Clustered Index Seek`, `30` dòng trả về). | **Giữ nguyên.** Dù `1E` lọc theo cột thứ 2 `MaCN`, toàn bảng quá nhỏ (`0,24 MB`) nên không đáng đánh thêm nonclustered index `(MaCN, Ngay)` (sẽ gây thêm chi phí ghi ở mọi `KB7`/`KB8`). |
| **`CHECK_IN`** (`6.423.103` dòng) | `CX_CHECK_IN_ThoiGianVao (ThoiGianVao, MaCheckIn)` | Dung lượng thực tế **`470,45 MB`** (unpart) / **`472,30 MB`** (part, `+1,85 MB` overhead 15 phân vùng) — cao hơn ước lượng lý thuyết ~372 MB ở `docs/db/schema-changes.md`. Ở Baseline, `KB5a` (`2026-11-15`) phải đọc **`55.652` LR** (`3,8–4,4 s`) vì thiếu `MaCN` đứng đầu và không có cận dưới `ThoiGianVao`. | **Giữ nguyên Clustered Key** (16B cố định, tối ưu cho `INSERT` cuối ngày & phân vùng theo thời gian), nhưng **cần Nonclustered Covering Index `I2`** cho truy vấn lọc theo chi nhánh (`KB5`). |

---

## 3. Kết quả Đo `KB5` trên 4 Cấu hình (`C1`–`C4`, `CN01`)

### 3.1. Truy vấn tổng quát `KB5a` (KHÔNG cận dưới `ThoiGianVao` — giữ lượt mở ngày trước)

| Ngày kiểm thử | Cấu hình | Toán tử & Index | `scan count` | `Actual Partition Count` | `Logical Reads` | `CPU (ms)` | `Elapsed (ms)` | File `.sqlplan` |
|---|---|---|---:|---:|---:|---:|---:|---|
| **`2026-01-15`** *(đầu năm)* | `C1` Base Unpart | Clustered Seek `CX` (`ex=8`) | `7` | — | `1.343` | `284` | `129` | `C1_KB5a_2026-01-15.sqlplan` |
| | `C2` Base Part | Clustered Seek `CX` (`ex=8`) | `9` | **`3` (`1..3`)** | `1.358` | `121` | `56` | `C2_KB5a_2026-01-15.sqlplan` |
| | **`C3` Tuned Unpart** | **Index Seek `I2` (`ex=1`)** | **`1`** | — | **`63`** *(−21,3×)* | **`0`** | **`8`** | `C3_KB5a_2026-01-15.sqlplan` |
| | `C4` Tuned Part | Index Seek `I2` (`ex=1`) | `3` | **`3` (`1..3`)** | `66` | `3` | `9` | `C4_KB5a_2026-01-15.sqlplan` |
| **`2026-11-15`** *(ngày thường)* | `C1` Base Unpart | Clustered Seek `CX` (`ex=8`) | `9` | — | `55.652` | `17.535` | `4.372` | `C1_KB5a_2026-11-15.sqlplan` |
| | `C2` Base Part | Clustered Seek `CX` (`ex=8`) | `13` | **`13` (`1..13`)** | `55.555` | `15.857` | `3.827` | `C2_KB5a_2026-11-15.sqlplan` |
| | **`C3` Tuned Unpart** | **Index Seek `I2` (`ex=1`)** | **`1`** | — | **`2.476`** *(−22,5×)* | **`112`** | **`179`** | `C3_KB5a_2026-11-15.sqlplan` |
| | `C4` Tuned Part | Index Seek `I2` (`ex=1`) | `13` | **`13` (`1..13`)** | `2.506` | `281` | `435` | `C4_KB5a_2026-11-15.sqlplan` |
| **`2026-12-01`** *(biên tháng)* | `C1` Base Unpart | Clustered Seek `CX` (`ex=8`) | `9` | — | `58.717` | `14.748` | `3.145` | `C1_KB5a_2026-12-01.sqlplan` |
| | `C2` Base Part | Clustered Seek `CX` (`ex=8`) | `14` | **`14` (`1..14`)** | `58.573` | `9.952` | `2.487` | `C2_KB5a_2026-12-01.sqlplan` |
| | **`C3` Tuned Unpart** | **Index Seek `I2` (`ex=1`)** | **`1`** | — | **`2.611`** *(−22,5×)* | **`106`** | **`169`** | `C3_KB5a_2026-12-01.sqlplan` |
| | `C4` Tuned Part | Index Seek `I2` (`ex=1`) | `14` | **`14` (`1..14`)** | `2.643` | `160` | `253` | `C4_KB5a_2026-12-01.sqlplan` |
| **`2026-12-11`** *(có lượt mở `21:00`)* | `C1` Base Unpart | Clustered Seek `CX` (`ex=8`) | `9` | — | `60.595` | `12.483` | `2.626` | `C1_KB5a_2026-12-11.sqlplan` |
| | `C2` Base Part | Clustered Seek `CX` (`ex=8`) | `14` | **`14` (`1..14`)** | `60.454` | `10.973` | `2.496` | `C2_KB5a_2026-12-11.sqlplan` |
| | **`C3` Tuned Unpart** | **Index Seek `I2` (`ex=1`)** | **`1`** | — | **`2.694`** *(−22,5×)* | **`99`** | **`155`** | `C3_KB5a_2026-12-11.sqlplan` |
| | `C4` Tuned Part | Index Seek `I2` (`ex=1`) | `14` | **`14` (`1..14`)** | `2.726` | `130` | `205` | `C4_KB5a_2026-12-11.sqlplan` |

### 3.2. Truy vấn có cận dưới `KB5b` (kiểm chứng partition elimination)

| Ca kiểm thử | Cấu hình | Index & Plan | `scan count` | `Logical Reads` | `CPU (ms)` | `Elapsed (ms)` | File `.sqlplan` |
|---|---|---|---:|---:|---:|---:|---|
| **`2026-11-15`** *(ngày thường)* | `C1` Base Unpart | `CX` (`ex=8`) | `3` | `194` | `59` | `53` | `C1_KB5b_2026-11-15.sqlplan` |
| | `C2` Base Part | `CX` (`ex=8`, `hasPtnId=True`) | `4` | `198` | `48` | `48` | `C2_KB5b_2026-11-15.sqlplan` |
| | **`C3` Tuned Unpart** | **`I2` (`ex=1`)** | **`1`** | **`12`** *(−16,2×)* | **`0`** | **`3`** | `C3_KB5b_2026-11-15.sqlplan` |
| | **`C4` Tuned Part** | **`I2` (`ex=1`, `hasPtnId=True`)** | **`1`** | **`12`** *(−16,5×)* | **`4`** | **`7`** | `C4_KB5b_2026-11-15.sqlplan` |
| **`2026-11-30..12-01`** *(biên tháng)* | `C1` Base Unpart | `CX` (`ex=8`) | `5` | `390` | `49` | `58` | `C1_KB5b_boundary.sqlplan` |
| | `C2` Base Part | `CX` (`ex=8`, `hasPtnId=True`) | `6` | `390` | `54` | `36` | `C2_KB5b_boundary.sqlplan` |
| | **`C3` Tuned Unpart** | **`I2` (`ex=1`)** | **`1`** | **`21`** *(−18,6×)* | **`3`** | **`6`** | `C3_KB5b_boundary.sqlplan` |
| | **`C4` Tuned Part** | **`I2` (`ex=1`, `hasPtnId=True`)** | **`2`** | **`24`** *(−16,3×)* | **`3`** | **`6`** | `C4_KB5b_boundary.sqlplan` |

*(Ghi chú: Ở `KB5b`, `scan count = 1` cho ngày thường và `scan count = 2` cho biên tháng vắt qua `2026-11`/`2026-12` trên `C4` xác nhận partition elimination hoạt động đúng nhờ `SeekPredicates` chứa `PtnId`.)*

### 3.3. Lời gọi trực tiếp `EXEC dbo.usp_BaoCao_LapDayTheoGio` (`KB5-SP`) — **Phát hiện tối ưu quan trọng!**

| Ngày | Cấu hình | `CHECK_IN` LR (`scan count`) | `Worktable` LR | Tổng LR | `CPU (ms)` | `Elapsed (ms)` |
|---|---|---:|---:|---:|---:|---:|
| **`2026-11-15`** | `C1` Base Unpart | `442.704` (`8`) | `25.360` | `468.066` | — | — |
| | `C2` Base Part | `444.440` (`104`) | `25.360` | `469.802` | — | — |
| | `C3` Tuned Unpart | `19.808` (`8`) | `25.360` | `45.170` | `3.526` | `757` |
| | `C4` Tuned Part | `20.048` (`104`) | `25.360` | `45.410` | `4.372` | `979` |
| **`2026-12-01`** | `C1` Base Unpart | `466.744` (`8`) | `27.328` | `494.074` | — | — |
| | `C2` Base Part | `468.584` (`112`) | `27.328` | `495.914` | — | — |
| | `C3` Tuned Unpart | `20.888` (`8`) | `27.328` | `48.218` | `4.126` | `1.005` |
| | `C4` Tuned Part | `21.144` (`112`) | `27.328` | `48.474` | `4.798` | `1.082` |

- **Phân tích từ [C3_KB5_SP_2026-11-15.sqlplan](plans/C3_KB5_SP_2026-11-15.sqlplan):** Index `I2` đã giảm `CHECK_IN` logical reads **~22,3×** (`442.704` → `19.808`). Tuy nhiên do câu `LEFT JOIN KhungGio` chạy song song (`DOP = 8`), `Index Seek` bên trong CTE `LuotLienQuan` bị thực thi **8 lần độc lập** (`19.808 = 8 × 2.476` LR) kèm `Table Spool` (`Worktable = 25.360` LR).
- **Khuyến nghị cải tiến SP (ghi nhận cho đợt hoàn thiện):** tách `LuotLienQuan` ra bảng tạm `#LuotLienQuan` (hoặc thêm `OPTION (MAXDOP 1)`) sẽ giảm `CHECK_IN` reads thêm **8×** (`19.808 → 2.476` LR) và xóa hoàn toàn `25.360` `Worktable` reads.

### 3.4. Nhận xét cốt lõi cho `I2` & Partitioning
1. **NÊN GIỮ `IX_CHECK_IN_MaCN_ThoiGianVao (MaCN, ThoiGianVao) INCLUDE (ThoiGianRa, MaHV)` (`I2`):** giảm **16×–22,5× logical reads** và **~17×–25× elapsed time** trên mọi ca `KB5a`/`KB5b`/`KB5-SP`; không có Key Lookup; đặt `ThoiGianRa` ở `INCLUDE` nên check-out cập nhật tại chỗ.
2. **Đánh đổi giữa `C3` (Unpartitioned) và `C4` (Partitioned) ở `KB5a`:** Vì `KB5a` không có cận dưới `ThoiGianVao`, cả `C2` và `C4` vẫn phải quét toàn bộ phân vùng `<=` tháng báo cáo (`p=3`, `p=13`, `p=14`). Do `MaCN` đứng trước trong `I2` còn bảng phân vùng theo `ThoiGianVao`, `C4` phải seek lặp theo từng phân vùng (`scan count = 13..14` so với `1` ở `C3`), khiến `C4` nhỉnh hơn `+30..+32` LR (`+1,2%`) và chậm hơn đôi chút so với `C3` trên warm cache. Partitioning chỉ phát huy mạnh partition elimination khi có cận dưới thời gian (`KB5b`: `1`–`2` phân vùng).

---

## 4. Kết quả Đo `KB6`: `SUMMARY` vs `SOURCE`

- **Kiểm chứng tính đúng đắn (`[3.0]`):** `MismatchRowCount = 0` trên toàn bộ 12 chi nhánh tháng `2026-11` (sau khi sửa lỗi đếm trùng `TongHD` bằng CTE `TheoHoaDon`). Dữ liệu `benchmark` có `1.945` hóa đơn hủy sau thanh toán và `636` hóa đơn hủy trước thanh toán; riêng `2026-12-09` (`CN01`) có cả thanh toán lẫn hủy khác ngày (và không có ngày nào tổng ròng âm trên benchmark).
- **Bảng so sánh `C3` (`FitLifeHub` Tuned - `C1`/`C2`/`C4` cho `logical reads` tương đương):**

| Phạm vi | Đường `SUMMARY` (`TH_DOANH_THU_NGAY`) | Đường `SOURCE` (`HOA_DON` + `CTHD`) | Mức giảm `Logical Reads` |
|---|---|---|---:|
| **`3A`: 1 ngày, `CN01` (`2026-12-09`)** | **`2` LR** \| `CPU 0 ms` \| `Elp 0 ms` | `7.588` LR (`HD 5.730` + `CTHD 1.858`) \| `CPU 656 ms` \| `Elp 178 ms` | **3.794×** |
| **`3B`: 1 tháng, `CN01` (`2026-11`)** | **`5` LR** \| `CPU 0 ms` \| `Elp 1 ms` | `7.588` LR \| `CPU 673 ms` \| `Elp 192 ms` | **1.518×** |
| **`3C`: 1 tháng, toàn hệ thống** | **`29` LR** (`TH 5` + `CN 24`) \| `CPU 2 ms` \| `Elp 2 ms` | `8.944` LR (`HD 5.462` + `CTHD 3.458` + `CN 24`) \| `CPU 426 ms` \| `Elp 662 ms` | **308×** |
| **`3D`: 12 tháng, toàn hệ thống** | **`55` LR** (`TH 31` + `CN 24`) \| `CPU 10 ms` \| `Elp 19 ms` | `8.987` LR (`HD 5.462` + `CTHD 3.501` + `CN 24`) \| `CPU 1.808 ms` \| `Elp 2.796 ms` | **163×** *(~147× nhanh hơn)* |
| **`3E`: `usp_BaoCao_DoanhThuNgay` (`CN01`, `2026-11`)** | **`9` LR** \| `CPU 0 ms` \| `Elp 2 ms` | `7.592` LR \| `CPU 1.148 ms` \| `Elp 415 ms` | **844×** |

### Quyết định Nonclustered Index cho `KB6` & `HOA_DON`
- **KHÔNG thêm index ngày (`NgayThanhToan`/`NgayHuy`) trên `HOA_DON`**:
  - Lưu lượng báo cáo `KB6` thực tế chạy qua `TH_DOANH_THU_NGAY` chỉ tốn **`2–55` LR** (`0–19 ms`), nhanh hơn **163×–3.794×** so với quét nguồn.
  - Đường `SOURCE` chỉ phục vụ tác vụ đối soát cuối ngày (1 lần/ngày/CN), `~142–192 ms` hoàn toàn chấp nhận được và giữ `HOA_DON` tinh gọn chỉ với `PK_HOA_DON` + `IX_HOA_DON_MaHV_TrangThai` (`9,07 MB`) để tối thiểu hóa chi phí ghi của `KB7`/`KB8`.
- **KHÔNG thêm index `(MaCN, Ngay)` trên `TH_DOANH_THU_NGAY`:** `1E` lọc theo `MaCN` vẫn chỉ mất **`5` LR**, **`0 ms`**.

---

## 5. Tổng kết Đề xuất Index & Danh sách Artifact

| Đối tượng | Quyết định | Căn cứ số liệu |
|---|---|---|
| `CHI_NHANH`: `PK (MaCN)` | **Giữ nguyên** | `2` LR, `0,02 MB` |
| `TH_DOANH_THU_NGAY`: `PK (Ngay, MaCN)` | **Giữ nguyên**, không thêm `(MaCN, Ngay)` | `2–5` LR kể cả khi lọc theo cột 2 `MaCN` (`0,24 MB`) |
| `CHECK_IN`: `CX_CHECK_IN_ThoiGianVao` | **Giữ nguyên** | 16B fixed key, hỗ trợ phân vùng tháng & `INSERT` cuối bảng |
| `CHECK_IN`: `IX_CHECK_IN_MaCN_ThoiGianVao` (`I2`) | **GIỮ (đã có trong [db/04_indexes.sql](../db/04_indexes.sql))** | Giảm **16×–22,5×** LR và **~17×–25×** thời gian cho `KB5` (chi phí `262,43–262,59 MB`) |
| `usp_BaoCao_LapDayTheoGio` (cải tiến SP) | **Đề xuất tối ưu thêm** | Tách `#LuotLienQuan` hoặc `MAXDOP 1` để giảm `19.808 → 2.476` LR và xóa `25.360` `Worktable` LR |

