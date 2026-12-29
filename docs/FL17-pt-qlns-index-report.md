# FL-17: Báo cáo Review Clustered Index, Cài đặt Nonclustered Index & Đo Hiệu năng — Phân hệ Lịch hẹn PT & Quản lý nhân sự (KB3, KB4)

- **Người phụ trách:** Đỗ Quỳnh Anh Thư (`FL-02`, `FL-09`, `FL-10`, `FL-14`, `FL-17`)
- **Nhánh git cài đặt & benchmark:** `feature/FL-17-pt-qlns-index-benchmark`
- **Source cài đặt Nonclustered Index:** [db/04_indexes_pt_qlns.sql](../db/04_indexes_pt_qlns.sql) *(đồng bộ 100% với `I3` trong nhánh `feature/index-prep` → `db/04_indexes.sql`)*
- **Source kiểm thử & đo hiệu năng:**
  - Script SSMS: [bench/FL17_pt_qlns_index_benchmark.sql](../bench/FL17_pt_qlns_index_benchmark.sql)
  - Script chạy so sánh tự động: [bench/run_FL17_benchmark.ps1](../bench/run_FL17_benchmark.ps1)
  - Log số đo `STATISTICS IO/TIME`: [bench/results/FL17_benchmark_results.txt](../bench/results/FL17_benchmark_results.txt)
  - Actual Execution Plans (SSMS): [FL17_Baseline_All.sqlplan](../bench/plans/FL17_Baseline_All.sqlplan) và [FL17_Tuned_All.sqlplan](../bench/plans/FL17_Tuned_All.sqlplan)
  - Bộ test đồng thời & fixture (FL-09, FL-10, FL-14): [tests/pt_qlns/README.md](../tests/pt_qlns/README.md)
- **Tài liệu căn cứ:** [docs/demo-contract.md](demo-contract.md), [docs/schema.md](schema.md), [docs/db/schema-changes.md](db/schema-changes.md), `docs/index-design.md` *(nhánh `feature/index-prep`)*, [db/01_schema.sql](../db/01_schema.sql), [db/02_procs_pt_qlns.sql](../db/02_procs_pt_qlns.sql)

---

## 1. Review Clustered Index & Business-Rule Index hiện tại (Đạt — Chốt giữ nguyên)

Phân hệ Lịch hẹn PT & Quản lý nhân sự tác động trực tiếp lên 3 bảng chính (`LICH_HEN_PT`, `NHAN_VIEN`, `LICH_SU_CONG_TAC`) và đọc tham chiếu/cập nhật trên các bảng liên đới (`GOI_DA_MUA`, `CHI_TIET_HOA_DON`, `GOI_DICH_VU`, `CHI_NHANH`):

| Bảng | Số dòng Benchmark | Clustered Index & Business-Rule Index (Baseline) | Đánh giá & Lý do giữ nguyên |
|---|---:|---|---|
| `LICH_HEN_PT` | 160.061 | `PK_LICH_HEN_PT (MaLichHen)` *(CHAR(10) cố định)* | **Đạt.** `MaLichHen` tăng tuần tự (`LH00000001..` / `SEQ_LICH_HEN_PT` từ `90000000`) → 300–500 lệnh `INSERT`/ngày luôn nối cuối trang (**không gây page split**). Khóa 10B cố định giữ gọn row-locator cho mọi nonclustered index. |
| `LICH_HEN_PT` | 160.061 | `UX_LICH_HEN_PT_CaHLV (MaPT, NgayGioTap) WHERE TrangThai = N'Đã đặt'`<br>`UX_LICH_HEN_PT_CaHoiVien (MaHV, NgayGioTap) WHERE TrangThai = N'Đã đặt'` | **Đạt (bắt buộc ở cả Baseline và Tuned).** Bảo vệ tuyệt đối chống đặt trùng ở tầng lưu trữ (BR 54, lỗi `2601`). Chỉ chứa **0,8% tổng số dòng** (**1.295 lịch đang `Đã đặt`** trên bộ benchmark, `0,09 MB`/index) → mọi bước kiểm trùng ở KB3.1, KB3.3\* đều **Index Seek 2 logical reads (`0 ms`)**. |
| `NHAN_VIEN` | 135 | `PK_NHAN_VIEN (MaNV)` *(CHAR(7))* | **Đạt.** Bảng chỉ 135 dòng (~2–3 trang 8 KB), nằm trọn trong Buffer Pool. Giữ vai trò điểm khóa tuần tự hóa theo nhân viên (`UPDLOCK, HOLDLOCK`) cho KB3.1, KB3.3\*, KB4.2 (BR 63). **Không cần index phụ** (độ chọn lọc `ChucVu`/`TrangThaiLamViec` rất thấp: 4 và 2 giá trị). |
| `LICH_SU_CONG_TAC` | 148 | `PK_LICH_SU_CONG_TAC (MaDot)` *(CHAR(8))*<br>`UQ_LICH_SU_CONG_TAC_NhanVienTuLuc (MaNV, TuLuc)`<br>`UX_LICH_SU_CONG_TAC_DotMo (MaNV) WHERE DenLuc IS NULL` | **Đạt.** `UQ (MaNV, TuLuc)` phục vụ sẵn tra cứu theo `MaNV` & thứ tự `TuLuc DESC` (KB3.1, KB4.2, PT-TVP4); `UX_LICH_SU_CONG_TAC_DotMo` cưỡng chế mỗi nhân viên tối đa 1 đợt đang mở (BR 63). Bảng chỉ 148 dòng (~2 trang), không cần thêm index. |
| `GOI_DA_MUA` | 141.369 | `PK_GOI_DA_MUA (MaGoiDaMua)` *(CHAR(10))* + `UQ_GOI_DA_MUA_DongNguon (MaHD, MaDong)` | **Đạt.** KB3.1, KB3.2, KB4.1 đều truy cập bằng PK Seek trực tiếp trên `MaGoiDaMua`. |
| `CHI_TIET_HOA_DON` | 226.690 | `PK_CHI_TIET_HOA_DON (MaHD, MaDong)` | **Đạt.** KB4.1 join bằng khóa chính ghép `(MaHD, MaDong)` để lấy `DonGiaChot`, `SoLuong`, `GiamGiaDong`. |

### Vì sao KHÔNG đổi Clustered Index của `LICH_HEN_PT` sang `(NgayGioTap, MaLichHen)` và KHÔNG phân vùng?
1. **Tránh page split khi đặt lịch (KB3.1):** Hội viên đặt lịch rải rác cho nhiều ngày khác nhau trong 14 ngày tới → `NgayGioTap` không tăng đơn điệu theo thứ tự `INSERT`. Nếu đặt Clustered Index trên `NgayGioTap`, mỗi lần đặt lịch sẽ chèn ngẫu nhiên vào giữa cây B-tree, gây phân mảnh và tăng chi phí ghi.
2. **Giữ gọn row-locator:** Đổi clustered key từ `MaLichHen` (10B) sang `(NgayGioTap, MaLichHen)` (16B) làm phình mọi nonclustered index trên `LICH_HEN_PT` thêm 6 byte/dòng.
3. **Quy mô bảng không cần phân vùng:** 160.061 dòng `LICH_HEN_PT` chỉ chiếm ~15–20 MB; theo [docs/demo-contract.md](demo-contract.md), giữ `LICH_HEN_PT` nguyên khối và chỉ phân vùng bảng log lớn nhất là `CHECK_IN` (6,42M dòng).

---

## 2. Đề xuất & Cài đặt Nonclustered Index (`I3` — `db/04_indexes_pt_qlns.sql`)

### 2.1. Nonclustered Index được chọn giữ (`I3`)
```sql
CREATE NONCLUSTERED INDEX IX_LICH_HEN_PT_HoanThanh_NgayGioTap
    ON dbo.LICH_HEN_PT (NgayGioTap, MaPT)
    INCLUDE (MaCN, MaGoiDaMua)
    WHERE TrangThai = N'Đã hoàn thành';
```

- **Kịch bản hưởng lợi trực tiếp:**
  - **KB4.1 (`usp_PT_TinhHoaHongThang`):** Tính hoa hồng tháng cho toàn bộ HLV theo `WHERE lh.TrangThai = N'Đã hoàn thành' AND lh.NgayGioTap >= @DauThang AND lh.NgayGioTap < @DauThangSau`.
  - **KB4.3\* (`usp_PT_DoiSoatLichSuCongTac`):** Đối soát chi nhánh buổi tập đã hoàn thành trong tháng với `LICH_SU_CONG_TAC`.
- **Cơ chế tối ưu:**
  - Cả hai thủ tục đều lọc `lh.TrangThai = N'Đã hoàn thành'` bằng **hằng literal** (từ `db/constants.sql`, không truyền qua biến `@TrangThai`), giúp SQL Server Optimizer khớp 100% với filtered index ngay lúc biên dịch (tránh bẫy parameter sniffing).
  - Bổ sung `INCLUDE (MaCN, MaGoiDaMua)` cùng khóa `(NgayGioTap, MaPT)` giúp cả KB4.1 và KB4.3\* đạt **Filtered Covering Index Seek (0 Key Lookup vào `LICH_HEN_PT`)**, chuyển từ quét toàn bộ **160.061 dòng** xuống chỉ đọc ~10.000–13.000 dòng của đúng 1 tháng (~giảm 85–92% logical reads trên `LICH_HEN_PT`).

### 2.2. Phân tích Write Penalty của `I3` (đối chiếu qua Step 5 trong script benchmark)
| Thao tác ghi trên `LICH_HEN_PT` | Tần suất ước lượng | Có chạm `I3` không? | Giải thích thiết kế |
|---|---|---|---|
| **KB3.1** `INSERT` lịch mới (`TrangThai = N'Đã đặt'`) | ~400 lần/ngày | **KHÔNG (0 write penalty)** | Dòng mới không thỏa điều kiện lọc `TrangThai = N'Đã hoàn thành'` nên không ghi vào `I3`. |
| **KB3.2** `UPDATE` `Đã đặt → Hủy` | ~60 lần/ngày | **KHÔNG (0 write penalty)** | Cả trạng thái cũ và mới đều nằm ngoài bộ lọc `I3`. |
| **PT-TVP3** `UPDATE DanhGia` trên lịch hoàn thành | ~200 lần/ngày | **KHÔNG (0 write penalty)** | `I3` chủ động **không đưa `DanhGia` vào `INCLUDE`** (tối ưu hơn giả thuyết nháp H2b ban đầu). |
| **KB3.2** `UPDATE` `Đã đặt → Đã hoàn thành` | ~340 lần/ngày | **CÓ (+1 leaf insert gọn)** | Chèn 1 dòng vào `I3` (đồng thời xóa khỏi 2 index `UX_*` của tập `Đã đặt`). Chi phí ghi rất nhỏ (~2–3 logical reads). |

### 2.3. Các ứng viên Nonclustered Index đã khảo sát & chủ động loại bỏ
| Ứng viên | Vì sao KHÔNG đưa vào bộ lõi `db/04_indexes.sql`? |
|---|---|
| **`LICH_HEN_PT (MaGoiDaMua)`** *(phục vụ KB8 hủy hóa đơn)* | KB8 rất hiếm (~15 lần/ngày); mục `[7]` trong script benchmark đo trực tiếp chi phí quét 160k dòng theo `MaGoiDaMua` (~10–15 ms), trong khi thêm index này gây write penalty cho mọi lượt đặt lịch KB3.1 (~400 lần/ngày). |
| **`H3`: `LICH_HEN_PT (MaCN, NgayGioTap) INCLUDE (MaHV, MaPT, TrangThai, DanhGia)`** *(phục vụ truy vấn phụ PT-TVP2 BT1 & PT-TVP5)* | Không thuộc 9 kịch bản lõi KB1–KB9; index rộng 6 cột không có filter sẽ chịu write penalty trên **mọi** thao tác KB3.1 (`INSERT`), KB3.2 (`UPDATE TrangThai`) và PT-TVP3 (`UPDATE DanhGia`). Giữ ngoài bộ lõi để tránh over-indexing; mục `[6]` trong script benchmark đo sẵn `PT-TVP5` trên `I3` để làm căn cứ bảo vệ đánh đổi. |
| **Index phụ trên `NHAN_VIEN` hoặc `LICH_SU_CONG_TAC`** | Hai bảng chỉ 135 và 148 dòng (~2–3 trang), luôn nằm trong RAM; đánh thêm index chỉ tốn chi phí bảo trì vô ích. |

---

## 3. Hướng dẫn Đo Hiệu năng trên SSMS & Lưu Execution Plan

### Bước 1: Chuẩn bị bộ dữ liệu `benchmark` (nếu `FitLifeHub` chưa nạp 160.061 dòng `LICH_HEN_PT`)
> **Lưu ý quan trọng:** `data-gen/load.sql` yêu cầu toàn bộ bảng phải **trống** (nếu trước đó đã chạy test fixture FL-09/FL-10/FL-14 trên `FitLifeHub`, hãy dọn sạch bằng `fixture_pt_qlns_reset.sql -v Action="CLEANUP"` hoặc tạo lại DB trống rồi nạp `db/01_schema.sql`).

```powershell
# (Nếu cần làm sạch DB trước khi nạp benchmark)
sqlcmd -S . -E -C -b -I -f 65001 -d FitLifeHub -v Action="CLEANUP" -i tests/pt_qlns/fixture_pt_qlns_reset.sql

# Sinh & nạp bộ dữ liệu benchmark (160.061 dòng LICH_HEN_PT)
# Dùng biến môi trường $env:SeedDir để tránh lỗi PowerShell cắt dấu ngoặc kép khi đường dẫn có dấu cách
python data-gen/generate.py --profile benchmark --output ./seed-data/benchmark
$env:SeedDir = (Resolve-Path ".\seed-data\benchmark").Path
sqlcmd -S . -E -C -b -I -f 65001 -d FitLifeHub -i data-gen/load.sql
sqlcmd -S . -E -C -b -I -f 65001 -d FitLifeHub -v AsOf="2026-12-12" -i data-gen/verify.sql
sqlcmd -S . -E -C -b -I -f 65001 -d FitLifeHub -i db/02_procs.sql
```

### Bước 2: Chạy đo tự động Baseline vs. Tuned (`I3`) để xuất log `STATISTICS IO/TIME`
```powershell
.\bench\run_FL17_benchmark.ps1 -Server "." -Database "FitLifeHub"
```
Script sẽ tự động:
1. Gỡ tạm `IX_LICH_HEN_PT_HoanThanh_NgayGioTap` → chạy warm-up + đo lượt 2 ở cấu hình **Baseline**.
2. Cài đặt [db/04_indexes_pt_qlns.sql](../db/04_indexes_pt_qlns.sql) → chạy warm-up + đo lượt 2 ở cấu hình **Tuned (`I3`)**.
3. Xuất bảng tổng hợp so sánh `LICH_HEN_PT` Logical Reads, Tổng Logical Reads, CPU (ms), Elapsed (ms) và lưu toàn bộ log thô vào `bench/results/FL17_benchmark_results.txt`.

### Bước 3: Chụp Actual Execution Plan trên SSMS
1. Mở [bench/FL17_pt_qlns_index_benchmark.sql](../bench/FL17_pt_qlns_index_benchmark.sql) trực tiếp trong **SSMS** trên database `FitLifeHub`.
2. Nhấn **`Ctrl+M`** (*Include Actual Execution Plan*), nhấn **`F5`** ở cấu hình **Tuned (`I3`)** → chuột phải tab *Execution plan* → **Save Execution Plan As...** thành [bench/plans/FL17_Tuned_All.sqlplan](../bench/plans/FL17_Tuned_All.sqlplan).
3. Gỡ tạm `I3` (`DROP INDEX IX_LICH_HEN_PT_HoanThanh_NgayGioTap ON dbo.LICH_HEN_PT;`), nhấn **`F5`** lại trên SSMS ở cấu hình **Baseline** → lưu thành [bench/plans/FL17_Baseline_All.sqlplan](../bench/plans/FL17_Baseline_All.sqlplan), sau đó cài lại `db/04_indexes_pt_qlns.sql`.

---

## 4. Kết Quả Đo Hiệu Năng Thực Tế trên SQL Server (Baseline vs. Tuned `I3`)

Môi trường đo: SQL Server cục bộ (`.`), database `FitLifeHub` đã nạp bộ `benchmark` đã xác thực (`verify.sql`: **80.000** hội viên, **163.872** hóa đơn, **6.423.103** lượt check-in, **160.061** lịch hẹn PT), đo warm-cache lượt 2 qua [bench/run_FL17_benchmark.ps1](../bench/run_FL17_benchmark.ps1) (log đầy đủ tại [bench/results/FL17_benchmark_results.txt](../bench/results/FL17_benchmark_results.txt)).

### 4.1. Kích thước lưu trữ Index thực tế (`[0]` Index Footprint)
| Bảng | Index | Loại | Filtered | Số dòng | Dung lượng |
|---|---|---|---|---:|---:|
| `LICH_HEN_PT` | `PK_LICH_HEN_PT (MaLichHen)` | Clustered (Unique) | Không | 160.061 | **16,72 MB** |
| `LICH_HEN_PT` | `UX_LICH_HEN_PT_CaHLV` | Nonclustered (Unique) | `TrangThai = N'Đã đặt'` | 1.295 | **0,09 MB** |
| `LICH_HEN_PT` | `UX_LICH_HEN_PT_CaHoiVien` | Nonclustered (Unique) | `TrangThai = N'Đã đặt'` | 1.295 | **0,09 MB** |
| `LICH_HEN_PT` | **`IX_LICH_HEN_PT_HoanThanh_NgayGioTap` (`I3`)** | Nonclustered (Covering) | `TrangThai = N'Đã hoàn thành'` | 151.493 | **6,34 MB** |
| `NHAN_VIEN` | `PK_NHAN_VIEN` | Clustered (Unique) | Không | 135 | 0,03 MB |
| `LICH_SU_CONG_TAC` | `PK` + `UQ (MaNV, TuLuc)` + `UX_DotMo` | Clustered + 2 NC | `DenLuc IS NULL` (133 dòng) | 148 | 0,06 MB |
| `GOI_DA_MUA` | `PK_GOI_DA_MUA` + `UQ_DongNguon` | Clustered + NC | Không | 141.369 | 19,27 MB |
| `CHI_TIET_HOA_DON` | `PK_CHI_TIET_HOA_DON` + `UQ_DongGoi` | Clustered + NC | Không | 226.690 | 22,08 MB |

> Nhận xét footprint: Hai filtered unique index chống đặt trùng chỉ chiếm **0,09 MB/index** (~0,8% số dòng). Index mới `I3` chỉ tốn **6,34 MB** (~38% kích thước bảng gốc).

### 4.2. Bảng So sánh Hiệu năng Baseline vs. Tuned (`I3`) — Warm Cache (Lượt 2)

> Toàn bộ 26 câu lệnh Actual Execution Plan của cả hai cấu hình đã được xuất từ SSMS tại [FL17_Baseline_All.sqlplan](../bench/plans/FL17_Baseline_All.sqlplan) (`0` tham chiếu `I3`, `8` lần Clustered Index Scan trên `LICH_HEN_PT`) và [FL17_Tuned_All.sqlplan](../bench/plans/FL17_Tuned_All.sqlplan) (`4` lần **Index Seek** `ActualRows = 12.708`, `ActualLogicalReads = 73`, `0 Key Lookup` trên `I3` cho KB4.1/KB4.3\* + `1` lần cập nhật `I3` ở Step 5b).

| Cấu hình | Kịch bản / Truy vấn | Operator chính trên `LICH_HEN_PT` | `LICH_HEN_PT` Logical Reads | Tổng Logical Reads | CPU (ms) | Elapsed (ms) | File `.sqlplan` |
|---|---|---|---:|---:|---:|---:|---|
| **Baseline** | `[1a]` KB3.1 — `EXISTS` trùng HLV | Index Seek `UX_LICH_HEN_PT_CaHLV` | **2** | 2 | 0 | 0 | `FL17_Baseline_All.sqlplan` |
| **Tuned (`I3`)** | `[1a]` KB3.1 — `EXISTS` trùng HLV | Index Seek `UX_LICH_HEN_PT_CaHLV` | **2** *(0%)* | 2 | 0 | 0 | `FL17_Tuned_All.sqlplan` |
| **Baseline** | `[1b]` KB3.1 — `EXISTS` trùng Hội viên | Index Seek `UX_LICH_HEN_PT_CaHoiVien` | **2** | 2 | 0 | 0 | `FL17_Baseline_All.sqlplan` |
| **Tuned (`I3`)** | `[1b]` KB3.1 — `EXISTS` trùng Hội viên | Index Seek `UX_LICH_HEN_PT_CaHoiVien` | **2** *(0%)* | 2 | 0 | 0 | `FL17_Tuned_All.sqlplan` |
| **Baseline** | `[2a]` **KB4.1** — Hoa hồng tháng 11 (`SELECT`) | Clustered Index Scan `PK_LICH_HEN_PT` | **2.140** | 5.585 | 141 | 147 | `FL17_Baseline_All.sqlplan` |
| **Tuned (`I3`)** | `[2a]` **KB4.1** — Hoa hồng tháng 11 (`SELECT`) | **Filtered Covering Seek `I3`** *(12.708 dòng)* | **73** *(**-96,6%**)* | **3.518** *(-37,0%)* | 157 | **145** | `FL17_Tuned_All.sqlplan` |
| **Baseline** | `[2b]` **KB4.1** — `EXEC usp_PT_TinhHoaHongThang` | Clustered Index Scan `PK_LICH_HEN_PT` | **2.140** | 5.789 | 172 | 168 | `FL17_Baseline_All.sqlplan` |
| **Tuned (`I3`)** | `[2b]` **KB4.1** — `EXEC usp_PT_TinhHoaHongThang` | **Filtered Covering Seek `I3`** *(12.708 dòng)* | **73** *(**-96,6%**)* | **3.722** *(-35,7%)* | **156** | **166** | `FL17_Tuned_All.sqlplan` |
| **Baseline** | `[3a]` **KB4.3\*** — Đối soát lịch sử công tác (`SELECT`) | Clustered Index Scan `PK_LICH_HEN_PT` | **2.140** | 2.146 | 31 | 28 | `FL17_Baseline_All.sqlplan` |
| **Tuned (`I3`)** | `[3a]` **KB4.3\*** — Đối soát lịch sử công tác (`SELECT`) | **Filtered Covering Seek `I3`** *(12.708 dòng)* | **73** *(**-96,6%**)* | **79** *(**-96,3%**)* | **15** | **15** *(**1,9× nhanh hơn**)* | `FL17_Tuned_All.sqlplan` |
| **Baseline** | `[3b]` **KB4.3\*** — `EXEC usp_PT_DoiSoatLichSuCongTac` | Clustered Index Scan `PK_LICH_HEN_PT` | **2.140** | 2.146 | 31 | 32 | `FL17_Baseline_All.sqlplan` |
| **Tuned (`I3`)** | `[3b]` **KB4.3\*** — `EXEC usp_PT_DoiSoatLichSuCongTac` | **Filtered Covering Seek `I3`** *(12.708 dòng)* | **73** *(**-96,6%**)* | **79** *(**-96,3%**)* | 32 | **21** *(**1,5× nhanh hơn**)* | `FL17_Tuned_All.sqlplan` |
| **Baseline / Tuned** | `[4]` KB4.2 — Kiểm tra lịch tồn đọng HLV *(1 lượt đo)* | Clustered Index Scan *(đọc 155.020/160.061 dòng, ~97%)* | **2.075 / 2.075** | 2.075 / 2.075 | 16 / 31 | 14 / 35 | `FL17_*_All.sqlplan` |
| **Baseline / Tuned** | `[5a]` Write Penalty — KB3.1 `INSERT` (`Đã đặt`) | PK + 2 `UX_*`; **không chạm `I3`** | **7 / 7** *(+0 reads)* | 17 / 17 | 0 / 0 | 2 / 0 | `FL17_*_All.sqlplan` |
| **Baseline / Tuned** | `[5b]` Write Penalty — KB3.2 `UPDATE → Hoàn thành` | Rời 2 `UX_*` + **chèn 1 dòng vào `I3`** | **7 / 10** *(+3 reads)* | 7 / 10 | 0 / 0 | 0 / 0 | `FL17_*_All.sqlplan` |
| **Baseline / Tuned** | `[5c]` Write Penalty — PT-TVP3 `UPDATE DanhGia` | PK only; **không chạm `I3`** | **3 / 3** *(+0 reads)* | 3 / 3 | 0 / 0 | 0 / 0 | `FL17_*_All.sqlplan` |
| **Baseline / Tuned** | `[5d]` Write Penalty — KB3.2 `UPDATE → Hủy` | Rời 2 `UX_*`; **không chạm `I3`** | **7 / 7** *(+0 reads)* | 7 / 7 | 0 / 0 | 0 / 0 | `FL17_*_All.sqlplan` |
| **Baseline / Tuned** | `[6]` Đối chứng PT-TVP5 — Hiệu suất HLV tại `CN02` | Clustered Index Scan *(cần `DanhGia` ngoài `I3`)* | **2.140 / 2.140** | 2.158 / 2.158 | 31 / 31 | 19 / 29 | `FL17_*_All.sqlplan` |
| **Baseline / Tuned** | `[7]` Đối chứng KB8 — Tra cứu theo `MaGoiDaMua` | Clustered Index Scan `PK_LICH_HEN_PT` | **2.140 / 2.140** | 2.140 / 2.140 | 16 / 31 | 25 / 29 | `FL17_*_All.sqlplan` |

### 4.3. Phân tích chuyên sâu từ số liệu đo thực tế
1. **Hiệu quả đột phá của `I3` trên KB4.1 và KB4.3\*:**
   - Trên `LICH_HEN_PT`, cả 4 truy vấn (`[2a]`, `[2b]`, `[3a]`, `[3b]`) đều giảm ổn định từ **2.140** logical reads xuống chỉ **73** logical reads (**giảm 96,6%**, đạt **0 Key Lookup**).
   - Ở **KB4.3\*** (`usp_PT_DoiSoatLichSuCongTac`), do 2 bảng join (`NHAN_VIEN` 4 reads, `LICH_SU_CONG_TAC` 2 reads) rất nhỏ, tổng logical reads giảm thẳng từ **2.146 → 79 (-96,3%)** và thời gian thực thi giảm từ **28 → 15 ms** (`SELECT`, nhanh gấp 1,9×) / **32 → 21 ms** (`EXEC SP`), đồng thời đối soát trên toàn bộ 160.061 dòng trả về **0 dòng sai lệch**.
   - Ở **KB4.1** (`usp_PT_TinhHoaHongThang`), phần đọc `LICH_HEN_PT` giảm **96,6%** (`2.140 → 73`); phần tổng logical reads còn `3.722` (giảm 35,7% so với `5.789`) là chi phí Hash Join sang `GOI_DA_MUA` (1.725 reads) và `CHI_TIET_HOA_DON` (1.718 reads) do ~12.700 buổi hoàn thành trong tháng trải đều trên nhiều gói dịch vụ. Trên warm cache toàn bộ bảng nằm trong RAM nên thời gian chênh nhẹ (`168 → 166 ms`), nhưng trên cold cache hoặc tải đồng thời việc cắt **96,6%** số trang đọc trên `LICH_HEN_PT` giảm mạnh áp lực I/O và tranh chấp bộ nhớ đệm.
2. **Write Penalty của `I3` gần như bằng 0 (chứng minh thực nghiệm qua Step 5a–5d):**
   - **KB3.1 `INSERT` (`Đã đặt`)** (`7 → 7`), **KB3.2 `UPDATE → Hủy`** (`7 → 7`), và **PT-TVP3 `UPDATE DanhGia`** (`3 → 3`): **+0 logical reads**, `0 ms` — xác nhận tuyệt đối việc đặt điều kiện lọc `WHERE TrangThai = N'Đã hoàn thành'` và loại `DanhGia` khỏi `INCLUDE` triệt tiêu hoàn toàn chi phí ghi trên 3 thao tác này.
   - **KB3.2 `UPDATE → Đã hoàn thành`**: chỉ tăng đúng **+3 logical reads** (`7 → 10`) và thời gian vẫn **0 ms**.
3. **Cơ sở định lượng để KHÔNG tạo thêm index `LICH_HEN_PT(MaGoiDaMua)` và `H3 (MaCN, NgayGioTap)`:**
   - Mục `[7]` chứng minh truy vấn kiểm tra lịch theo `MaGoiDaMua` của KB8 quét 160.061 dòng chỉ mất **25–29 ms** cho nghiệp vụ hiếm gặp (~15 lần/ngày); mục `[6]` (`PT-TVP5` tại `CN02`, trả về 9 HLV) chỉ mất **19–29 ms**; mục `[4]` (`KB4.2` điều chuyển HLV ~5–10 lần/tháng, quét `155.020/160.061` dòng / `2.075` LR) mất **14 ms (Baseline) / 35 ms (Tuned)** — mức chênh chỉ là nhiễu đo trên phép đo một lượt do `I3` không tác động vào câu truy vấn này. Thêm index phụ không lọc cho các truy vấn hiếm này sẽ làm tăng dung lượng và write penalty lên toàn bộ ~400 lượt `INSERT` KB3.1/ngày — do đó giữ duy nhất `I3` trên `LICH_HEN_PT` là cân bằng tối ưu.

---

## 5. Tổng hợp Kết quả Kiểm thử Đồng thời & Fixture đã Xác nhận trên SQL Server (`FL-09`, `FL-10`, `FL-14`)

Toàn bộ bộ kiểm thử đồng thời và fixture cô lập trong [tests/pt_qlns](../tests/pt_qlns/README.md) đã chạy thực tế trên SQL Server (`FitLifeHub`) và đạt **PASS 100%**:

- **FL-09 (`run_FL09_race.ps1`) — PASS 100%:**
  - Case A (qua SP, 2 HV tranh cùng HLV): Phiên 1 commit (`4110 ms`), Phiên 2 chờ khóa `4020 ms` → `52023`, gói thua giữ nguyên `10` buổi.
  - Case B (qua SP, 1 HV dùng 2 gói đặt 2 HLV cùng giờ): Phiên 1 commit (`4089 ms`), Phiên 2 chờ khóa `3962 ms` → `52024`, gói 2 giữ nguyên `10` buổi.
  - Case C (3 phiên `INSERT` song song trực tiếp): Phiên 2 chờ `4014 ms` → **`2601`** (`UX_LICH_HEN_PT_CaHLV`), Phiên 3 chờ `3930 ms` → **`2601`** (`UX_LICH_HEN_PT_CaHoiVien`).
  - Hủy & đặt lại khung giờ: 4/4 `PASS`.
- **FL-10 (`run_FL10_race.ps1`, phối hợp KB8 của Dung) — PASS 100%, 0 DEADLOCK:**
  - Order 1 (KB3.2 hoàn thành trước vs KB8): Phiên 2 (KB8) chờ `3965 ms`, `Deadlock=NO`, chặn đúng **`51026`**.
  - Order 2 (KB8 hủy hóa đơn trước vs KB3.2): Phiên 2 (KB3.2) chờ `3974 ms`, `Deadlock=NO`, chặn đúng **`52035`** (không hoàn đúp buổi).
  - Đối soát điểm, chi tiêu ngày, doanh thu ngày, số buổi gói PT: 6/6 `PASS` (`0` sai lệch).
- **FL-14 (`run_FL14_repeatability.ps1`) — PASS 100%, TÁI LẬP TUYỆT ĐỐI:**
  - 22/22 ca SQL (`A1–A7`, `B1–B6`, `C1–C9`) + assert trực tiếp 2 tập kết quả `dbo.usp_PT_TinhHoaHongThang` (`NV89001 = 10,600,000`, `NV89004 = 9,000,000`, `NV89005 = 8,300,000`) khớp từng ký tự giữa Lần #1 và Lần #2 sau reset.

---

## 6. Checklist Hoàn tất Mốc 2 (Phân hệ PT & QLNS)

- [x] Xác nhận `FL-09`, `FL-10`, `FL-14` tương thích 100% với `master` (đã merge `FL-01`–`FL-07` & `FL-12`) và đã chạy PASS thực tế trên SQL Server.
- [x] Review Clustered Index (`LICH_HEN_PT`, `NHAN_VIEN`, `LICH_SU_CONG_TAC`, `GOI_DA_MUA`, `CHI_TIET_HOA_DON`) và 2 Filtered Unique Index Baseline.
- [x] Tạo script cài đặt Nonclustered Index `I3` tại [db/04_indexes_pt_qlns.sql](../db/04_indexes_pt_qlns.sql) đồng bộ với nhánh `feature/index-prep`.
- [x] Tạo script đo SSMS ([bench/FL17_pt_qlns_index_benchmark.sql](../bench/FL17_pt_qlns_index_benchmark.sql)) và runner tự động ([bench/run_FL17_benchmark.ps1](../bench/run_FL17_benchmark.ps1)).
- [x] Nạp bộ `benchmark` (160.061 dòng `LICH_HEN_PT`), chạy `bench/run_FL17_benchmark.ps1` và điền đầy đủ số liệu thật vào Mục 4.
- [x] Chụp/lưu đầy đủ 2 file Actual Execution Plan (`.sqlplan`) trên SSMS (`Ctrl+M`) tại [FL17_Baseline_All.sqlplan](../bench/plans/FL17_Baseline_All.sqlplan) và [FL17_Tuned_All.sqlplan](../bench/plans/FL17_Tuned_All.sqlplan).
