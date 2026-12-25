# Báo cáo Review Clustered Index, Cài đặt Nonclustered Index & Đo hiệu năng: Phân hệ Bán lẻ, Tồn kho, Hóa đơn - Điểm thưởng (KB7, KB8, KB9, BL-TV1..6)

- **Người phụ trách:** Nguyễn Hoàng Như Dung (FL-03, FL-04, FL-12)
- **Nhánh git:** `feature/index-banle` (tạo từ `master` ngày 24/12/2026)
- **Source cài đặt nonclustered index:** [db/04_indexes_banle.sql](../db/04_indexes_banle.sql)
- **Sửa thủ tục:** [db/02_procs_banle.sql](../db/02_procs_banle.sql), `usp_HuyHoaDonDaThanhToan` (KB8) thêm điều kiện `c.ThoiGianVao >= @KichHoatSomNhat` khi kiểm tra gói đã check-in; `usp_ThanhToanHoaDon` (KB7) chặn hội viên không hoạt động mua gói (BR75)
- **Source kiểm thử & đo hiệu năng:** thư mục [bench/banle/](../bench/banle/) (liệt kê ở mục 9)
- **Kết quả đo:** [bench/banle/results/tong_hop.md](../bench/banle/results/tong_hop.md), [bench/banle/results/tong_hop_bo_sung.md](../bench/banle/results/tong_hop_bo_sung.md), log từng lần đo [bench/banle/results/raw/tom_tat_cac_lan_do.txt](../bench/banle/results/raw/tom_tat_cac_lan_do.txt), actual execution plan [bench/banle/results/plans/](../bench/banle/results/plans/)
- **Tài liệu căn cứ:** [docs/KichBan_MauTruyVan_BanLe_TonKho_HoaDon.docx](KichBan_MauTruyVan_BanLe_TonKho_HoaDon.docx), [docs/demo-contract.md](demo-contract.md), [docs/schema.md](schema.md), `docs/index-design.md` (nhánh `feature/index-prep`)

---

## 1. Môi trường và phương pháp đo

| Mục | Giá trị |
|---|---|
| Máy | Laptop Intel Core i5-1235U (10 nhân, 12 luồng), RAM 25,4 GB |
| Docker | Docker Engine 29.9.2 (Docker Desktop, WSL2); container thấy 12 CPU, 11,5 GB RAM |
| SQL Server | SQL Server 2022 Developer Edition 16.0.4335.5 (RTM-CU28-GDR) trên Linux (Ubuntu 22.04), container `fitlife-sql`; SQL Server thấy 9.439 MB RAM, 12 CPU; `max degree of parallelism = 0`, `cost threshold for parallelism = 5` |
| Database đo | `FitLifeHub_Bench` (tạo mới, collation `Vietnamese_100_CI_AS`, RCSI bật, compatibility level 160, recovery SIMPLE), **không dùng `FitLifeHub`, `FitLifeHubPartitioned`, `FitLifeHub_Test`** |
| Dữ liệu | Bộ `benchmark` (`seed = 262701`, `python data-gen/generate.py --profile benchmark`), nạp bằng `data-gen/load.sql`; `verify.sql` (AsOf 2026-12-12): **Seed verification passed** với 80.000 hội viên, 163.872 hóa đơn, 6.423.103 lượt check-in, 160.061 lịch hẹn PT |
| Số dòng các bảng của phân hệ | `HOA_DON` 163.872; `CHI_TIET_HOA_DON` 226.690; `LICH_SU_DIEM` 174.086; `GOI_DA_MUA` 141.369; `TH_CHI_TIEU_NGAY` 159.964; `HOI_VIEN` 80.000; `TH_DOANH_THU_NGAY` 4.380; `TON_KHO` 72; `SAN_PHAM` 6 |

**Cách đo** ([bench/banle/banle_index_benchmark.sql](../bench/banle/banle_index_benchmark.sql), [bench/banle/banle_do_bo_sung.sql](../bench/banle/banle_do_bo_sung.sql)):

1. Mỗi ca được lặp liên tục tối đa 200 lần (ca gọi thủ tục hoặc ghi: tối đa 50 lần) trong tối đa 2 giây, rồi lấy **trung bình mỗi lần gọi**. Lý do: đồng hồ `SYSDATETIME()` của SQL Server trên Linux nhảy theo bước khoảng 4 ms, đo một lần duy nhất thì truy vấn nhanh sẽ ra 0 ms hoặc 4 ms.
2. Thời gian (`elapsed`) đo phía server bằng `SYSDATETIME()`; `CPU` và `logical reads` lấy chênh lệch của `sys.dm_exec_requests` của phiên; logical reads theo từng bảng lấy từ `SET STATISTICS IO ON`.
3. Chạy 1 lượt khởi động (bỏ kết quả) rồi **5 lượt đo**; bảng dưới ghi **trung vị của 5 lượt** (warm cache), kèm min–max.
4. Thao tác ghi (KB7, KB8, KB9, INSERT/UPDATE thử) chạy trong `BEGIN TRAN ... ROLLBACK`, dữ liệu không đổi giữa các lượt (riêng SEQUENCE `seq_MaGD`, `seq_MaGoiDaMua` vẫn tăng, không ảnh hưởng số đo).
5. Sau 5 lượt, chạy thêm 1 lượt với `SET STATISTICS XML ON` (mỗi ca 1 lần) để lấy **actual execution plan**, lưu thành file `.sqlplan` mở được trong SSMS.
6. Không chạy phép đo nào khác cùng lúc trên SQL Server này.

**Các cấu hình đo:**

| Cấu hình | Index | Thủ tục KB8 |
|---|---|---|
| `C0_Baseline` | Chỉ index có trong `db/01_schema.sql` | bản gốc trên `master` |
| `C1_Nhom1` | + 3 index đề xuất (mục 3) | bản gốc |
| `C2_Nhom1_KB8moi` | + 3 index đề xuất | **bản sửa lần đầu** (`ThoiGianVao >= @NgayThanhToan`, xem mục 3) |
| `C3_Nhom1_Nhom2` | + 3 index đề xuất + 2 ứng viên `CHECK_IN(MaGoiDaMua)`, `LICH_HEN_PT(MaGoiDaMua) INCLUDE (TrangThai)` | bản gốc |
| `D0_Baseline` / `D1_DeXuat` / `D2_UngVienLoai` | Đo bổ sung: chi phí ghi từng dòng, ứng viên bị loại, cache lạnh (mục 6, 7) | bản sửa |

---

## 2. Review Clustered Index (giữ nguyên cả 9 bảng)

Số liệu từ `sys.dm_db_index_physical_stats(..., 'SAMPLED')` trên `FitLifeHub_Bench` ngay sau khi nạp dữ liệu ([raw/clustered_review.txt](../bench/banle/results/raw/clustered_review.txt)):

| Bảng | Clustered index (cột khóa) | Số dòng | Số trang lá | Số tầng | Byte/dòng | % đầy trang | % phân mảnh |
|---|---|---:|---:|---:|---:|---:|---:|
| `HOA_DON` | `PK_HOA_DON (MaHD)` | 163.872 | 2.722 | 3 | 131,2 | 99,1 | 0,00 |
| `LICH_SU_DIEM` | `PK_LICH_SU_DIEM (MaGD)` | 174.086 | 2.206 | 3 | 100,0 | 99,5 | 0,14 |
| `CHI_TIET_HOA_DON` | `PK_CHI_TIET_HOA_DON (MaHD, MaDong)` | 226.690 | 1.764 | 3 | 60,7 | 99,6 | 0,00 |
| `HOI_VIEN` | `PK_HOI_VIEN (MaHV)` | 80.000 | 1.742 | 3 | 172,8 | 99,2 | 0,11 |
| `GOI_DA_MUA` | `PK_GOI_DA_MUA (MaGoiDaMua)` | 141.369 | 1.718 | 3 | 95,8 | 99,4 | 0,00 |
| `TH_CHI_TIEU_NGAY` | `PK_TH_CHI_TIEU_NGAY (MaHV, Ngay)` | 159.964 | 895 | 3 | 43,0 | 99,3 | 0,22 |
| `TH_DOANH_THU_NGAY` | `PK_TH_DOANH_THU_NGAY (Ngay, MaCN)` | 4.380 | 29 | 2 | 50,0 | 97,0 | 3,45 |
| `TON_KHO` | `PK_TON_KHO (MaCN, MaSP)` | 72 | 1 | 1 | 36,0 | 33,8 | 0,00 |
| `SAN_PHAM` | `PK_SAN_PHAM (MaSP)` | 6 | 1 | 1 | 105,7 | 8,0 | 0,00 |

Đánh giá từng bảng:

- **`HOA_DON (MaHD)`**: khóa `CHAR(10)` tăng dần (`HD00000001`...), hóa đơn mới luôn nối vào cuối cây nên không gây page split (phân mảnh 0%, trang đầy 99%). KB7/KB8 khóa hóa đơn bằng `UPDLOCK, HOLDLOCK` theo PK: **Clustered Index Seek 3 logical reads**. Giữ nguyên.
- **`CHI_TIET_HOA_DON (MaHD, MaDong)`**: các dòng của một hóa đơn nằm liền nhau. KB7 đọc dòng hóa đơn, BL-TV4 in hóa đơn đều là 1 lần seek theo `MaHD` (**3 logical reads**, BL-TV4 tổng 13 logical reads, 0,14–0,23 ms). Giữ nguyên.
- **`LICH_SU_DIEM (MaGD)`**: `MaGD` sinh từ `seq_MaGD` tăng dần, bút toán mới nối cuối bảng. Không đổi clustered sang `(MaHV, ThoiDiem)` vì khi đó mỗi bút toán chèn vào giữa cây (page split) và vẫn cần index phụ cho tra cứu theo `MaHD`. Tra cứu theo `MaHD` (KB7, KB8) và theo `MaHV` (BL-TV5) đang **quét toàn bộ 2.215 logical reads**, cần nonclustered index (mục 3).
- **`HOI_VIEN (MaHV)`**: KB7/KB8 khóa và cập nhật hội viên theo PK (seek 3 logical reads); KB9 chia lô 5.000 hội viên theo khoảng `MaHV`. Tìm theo `SDT` (BL-TV1) đang quét 1.750 logical reads, cần nonclustered index (mục 3).
- **`GOI_DA_MUA (MaGoiDaMua)`**: KB8 lấy gói theo hóa đơn bằng `UQ_GOI_DA_MUA_DongNguon (MaHD, MaDong)` có sẵn (Index Seek, 3 logical reads). Giữ nguyên, không thêm index.
- **`TH_CHI_TIEU_NGAY (MaHV, Ngay)`**: KB7/KB8 upsert đúng 1 dòng `(MaHV, Ngay)` bằng seek. KB9 cộng chi tiêu 12 tháng `GROUP BY MaHV`: quét clustered theo đúng thứ tự `MaHV` nên dùng Stream Aggregate, không cần Sort; cửa sổ 12 tháng gần như phủ cả bảng nên quét 895 trang lá (901 logical reads, khoảng 63 ms) là hợp lý. Đã thử index theo `Ngay` và bị loại (mục 6.2).
- **`TH_DOANH_THU_NGAY (Ngay, MaCN)`**: KB7/KB8 upsert đúng 1 dòng (seek). Bảng 29 trang. Giữ nguyên (đã được Đăng review cùng KB6).
- **`TON_KHO (MaCN, MaSP)`, `SAN_PHAM (MaSP)`**: 1 trang mỗi bảng. KB7 trừ tồn bằng PK; BL-TV3, BL-TV6 chỉ 6–12 logical reads, 0,10–0,15 ms. Không cần thêm index.

---

## 3. Nonclustered index đề xuất ([db/04_indexes_banle.sql](../db/04_indexes_banle.sql))

| Mã | Index | Phục vụ | Kích thước | Thời gian tạo |
|---|---|---|---:|---:|
| **B1** | `IX_LICH_SU_DIEM_MaHD ON LICH_SU_DIEM (MaHD) INCLUDE (Loai, SoDiem) WHERE MaHD IS NOT NULL` | KB7 (câu `SELECT` kết quả cuối thủ tục), KB8 (đọc điểm đã dùng/đã tích để hoàn và thu hồi) | 8,99 MB (173.586 dòng) | 132 ms |
| **B2** | `IX_LICH_SU_DIEM_MaHV_ThoiDiem ON LICH_SU_DIEM (MaHV, ThoiDiem DESC) INCLUDE (Loai, SoDiem, MaHD)` | BL-TV5 (20 giao dịch điểm gần nhất của hội viên) | 11,70 MB | 145 ms |
| **B3** | `IX_HOI_VIEN_SDT ON HOI_VIEN (SDT)` | BL-TV1 (lễ tân tìm hội viên theo số điện thoại khi lập hóa đơn) | 2,51 MB | 120 ms |
| | **Tổng** | | **23,20 MB** | **397 ms** |

- **B1** dùng bộ lọc `MaHD IS NOT NULL` (bút toán Điều chỉnh không gắn hóa đơn). Kế hoạch thực tế cho thấy SQL Server **vẫn dùng index lọc này khi truyền tham số** (`WHERE MaHD = @MaHD` hoặc join `d.MaHD = h.MaHD` với `h.MaHD = @MaHD`): Index Seek `IX_LICH_SU_DIEM_MaHD`, 3 logical reads, vì phép so sánh bằng đã ngầm loại `NULL`. Bản không lọc cũng cho đúng 3 logical reads (mục 6.2), nên giữ bản có lọc. Lưu ý: nhánh `feature/index-prep` định nghĩa I4 cùng tên nhưng không lọc; khi gộp vào `db/04_indexes.sql` nhóm chỉ cần giữ một định nghĩa.
- **B2** sắp `ThoiDiem DESC` sẵn trong index nên `TOP (20) ... ORDER BY ThoiDiem DESC` đọc đúng 20 dòng đầu, không có toán tử Sort; `INCLUDE` đủ cột nên không có Key Lookup.
- **B3** không `INCLUDE`: tìm theo số điện thoại trả về 1 hội viên, 1 Key Lookup chỉ tốn thêm 3 logical reads; bản `INCLUDE` 3 cột bị loại vì làm `UPDATE` điểm của KB7 tốn gấp đôi (mục 6.2).

**Sửa thủ tục KB8 (không phải index):** trong `usp_HuyHoaDonDaThanhToan`, câu kiểm tra gói đã check-in đổi thành:

```sql
IF EXISTS (SELECT 1 FROM dbo.CHECK_IN AS c JOIN @Goi AS g ON g.MaGoiDaMua = c.MaGoiDaMua
           WHERE c.ThoiGianVao >= @KichHoatSomNhat)
```

`@KichHoatSomNhat` là `NgayKichHoat` nhỏ nhất của các gói thuộc hóa đơn, đọc sau khi đã khóa gói. Lượt check-in đầu tiên đặt `NgayKichHoat` bằng đúng giờ vào, các lượt sau chỉ hợp lệ khi `NgayKichHoat <= giờ vào`, nên mọi lượt check-in của gói đều có `ThoiGianVao >= NgayKichHoat` (đã kiểm trên bộ benchmark: **0** trong 6.423.103 lượt vi phạm). Điều kiện này cho phép SQL Server **seek trên clustered `CX_CHECK_IN_ThoiGianVao`** thay vì quét 6,42 triệu dòng, mà không phải thêm index lên `CHECK_IN`.

Bản đầu tiên của phần sửa này dùng `@NgayThanhToan` (theo đề xuất trong `docs/index-design.md`). Cách đó bỏ sót lượt check-in có giờ ghi trước lúc thanh toán, vì `usp_CheckIn_VaoCong` nhận giờ vào từ tham số và không so với `NgayThanhToan`; khi đó KB8 cho hủy một gói đã dùng. Ca K16 trong `test_FL04_huy_hoa_don.sql` kiểm tra đúng tình huống này. Các bảng ở mục 4 đo bằng bản dùng `@NgayThanhToan`. Đo lại KB8 với bản cuối: gói đã kích hoạt đọc `CHECK_IN` **547** logical reads (bản trước 549), gói chưa kích hoạt đọc **0**, nên kết luận về hiệu năng không đổi.

---

## 4. Kết quả đo KB7, KB8, KB9 (warm cache, trung vị 5 lượt, ms mỗi lần gọi)

### 4.1. KB7: thanh toán hóa đơn (`usp_ThanhToanHoaDon`, `@TraKetQua = 1`)

| Ca | Cấu hình | Elapsed (ms) | Min–Max (ms) | CPU (ms) | Logical reads | Trong đó `LICH_SU_DIEM` | Toán tử trên `LICH_SU_DIEM` |
|---|---|---:|---:|---:|---:|---:|---|
| **KB7a** hội viên, hóa đơn có SP + gói | C0 | 26,52 | 25,89–34,34 | 26,30 | 2.406 | 2.246 | Clustered Index Scan |
| | **C1** | **5,42** | 4,94–9,47 | 15,56 | **201** | 15 | Index Seek `IX_LICH_SU_DIEM_MaHD` |
| **KB7b** hội viên dùng 5 điểm | C0 | 28,16 | 26,29–30,51 | 28,08 | 2.392 | 2.252 | Clustered Index Scan |
| | **C1** | **3,40** | 3,17–5,40 | 3,32 | **182** | 27 | Index Seek |
| **KB7c** khách vãng lai | C0 | 28,14 | 25,84–35,19 | 28,10 | 2.299 | 2.240 | Clustered Index Scan |
| | **C1** | **2,08** | 1,75–5,01 | 2,06 | **62** | 3 | Index Seek |
| **KB7d** gọi lặp hóa đơn đã thanh toán | C0 | 26,32 | 23,45–28,60 | 26,28 | 2.225 | 2.217 | Clustered Index Scan |
| | **C1** | **0,415** | 0,411–0,832 | 0,44 | **12** | 3 | Index Seek |

Cột *Logical reads* là tổng của phiên lấy từ `sys.dm_exec_requests`, trung vị 5 lượt; cột *Trong đó `LICH_SU_DIEM`* lấy từ `STATISTICS IO` của chính lượt có tổng bằng trung vị. Ở ca chỉ đọc (KB7d) hai nguồn khớp nhau (2.217 + `HOA_DON` 6 + `HOI_VIEN` 3 = 2.226, tổng làm tròn xuống 2.225). Ở các ca có ghi (KB7a–c), tổng lớn hơn phần cộng theo bảng vì `STATISTICS IO` không tính các trang đọc khi `ROLLBACK` hoàn tác (xem mục 6.1). KB7a ở C1 có CPU (15,56 ms) lớn hơn elapsed (5,42 ms) vì kế hoạch của thủ tục có toán tử chạy song song (DegreeOfParallelism = 6 trong actual plan).

- Ở Baseline, mọi lần thanh toán đều quét toàn bộ `LICH_SU_DIEM` (khoảng 2.215 trang) ở câu `SELECT` kết quả cuối thủ tục (`LEFT JOIN LICH_SU_DIEM d ON d.MaHD = h.MaHD`), kể cả hóa đơn của khách vãng lai. Đây là 92–99% logical reads của KB7.
- Có B1: KB7 giảm **12–185 lần logical reads** và **5–63 lần thời gian** (26–28 ms → 0,4–5,4 ms). Với khoảng 1.500 lần thanh toán/ngày theo kịch bản, tiết kiệm khoảng 1.500 × 2.200 ≈ 3,3 triệu lượt đọc trang mỗi ngày.
- Các bước còn lại của KB7 đều là seek theo khóa chính (`HOA_DON`, `CHI_TIET_HOA_DON`, `HOI_VIEN`, `TON_KHO`, `GOI_DICH_VU`, `TH_CHI_TIEU_NGAY`, `TH_DOANH_THU_NGAY`, 2–24 logical reads mỗi bảng).

### 4.2. KB8: hủy hóa đơn đã thanh toán (`usp_HuyHoaDonDaThanhToan`)

Tách phần do index và phần do sửa câu lệnh:

| Ca | C0 Baseline (proc gốc) | C1 Nhóm 1 (proc gốc) | **C2 Nhóm 1 + proc sửa** | C3 Nhóm 1 + index CHECK_IN, LICH_HEN_PT (proc gốc) |
|---|---|---|---|---|
| **KB8a** hủy hóa đơn có gói chưa dùng | 1.589 ms; CPU 1.587 ms; 66.821 LR | 1.649 ms; CPU 1.648 ms; 64.597 LR | **85,27 ms; CPU 85,12 ms; 4.922 LR** | 2,08 ms; CPU 2,02 ms; 105 LR |
| — trong đó `CHECK_IN` | 60.217 LR (Clustered Index Scan) | 60.217 LR (Scan) | **546 LR** (Clustered Index Seek theo `ThoiGianVao`) | 3 LR (Index Seek `IX_CHECK_IN_MaGoiDaMua`) |
| — trong đó `LICH_HEN_PT` | 4.280 LR (2 lần Clustered Index Scan) | 4.280 LR | 4.280 LR | 6 LR (Index Seek) |
| — trong đó `LICH_SU_DIEM` | 2.222 LR (Scan) | 16 LR (Seek B1) | 15 LR (Seek B1) | 15 LR |
| **KB8b** hủy hóa đơn chỉ có sản phẩm | 28,44 ms; CPU 28,36 ms; 2.296 LR | **3,14 ms; CPU 3,12 ms; 96 LR** | 3,24 ms; CPU 3,22 ms; 94 LR | 1,83 ms; CPU 1,80 ms; 94 LR |

Các bước đọc của KB8 đo riêng (elapsed ms; CPU ms; logical reads, mỗi lần gọi):

| Bước | C0 | C1 | C2 | C3 (có index nhóm 2) |
|---|---|---|---|---|
| `KB8_CHECKIN` kiểm tra gói đã check-in, câu gốc | 1.436; 1.436,50; 60.220 | 1.568; 1.568,00; 60.220 | 1.682; 1.682,00; 60.220 | 0,082; 0,09; 6 |
| `KB8_CHECKIN_TuNgayTT` câu có thêm `ThoiGianVao >= NgayThanhToan` | **12,26; 12,27; 549** | 14,03; 14,02; 549 | 14,39; 14,38; 549 | 0,082; 0,08; 6 |
| `KB8_PT` kiểm tra buổi PT đã hoàn thành | 50,64; 50,58; 2.143 | 57,93; 57,91; 2.143 | 57,35; 57,29; 2.143 | 0,082; 0,07; 6 |
| `KB8_DIEM` đọc điểm đã dùng/đã tích theo hóa đơn | 25,64; 25,65; 2.215 | **0,061; 0,06; 3** | 0,041; 0,04; 3 | 0,062; 0,06; 3 |

Nhận xét:

1. **Phần do index B1:** `LICH_SU_DIEM` 2.222 → 15–16 logical reads; KB8b (không có gói) 28,44 → 3,14 ms.
2. **Phần do sửa câu lệnh:** chỉ riêng việc thêm cận dưới cho `ThoiGianVao` đưa bước kiểm tra check-in từ 1.436 ms xuống 12,26 ms (**117 lần**), logical reads `CHECK_IN` 60.217 → 546 (**110 lần**). Cả thủ tục KB8a: 1.589 ms → 85,27 ms (**18,6 lần**) mà không thêm index nào trên bảng lớn nhất hệ thống.
3. **Index nhóm 2 (`CHECK_IN(MaGoiDaMua)`, `LICH_HEN_PT(MaGoiDaMua)`) cho KB8a nhanh nhất (2,08 ms) nhưng KHÔNG đưa vào bộ cài đặt**:
   - `IX_CHECK_IN_MaGoiDaMua` nặng **199,39 MB**, tạo mất **8,57 giây**, và phải cập nhật ở mỗi lượt check-in (bộ benchmark: 6.423.103 lượt trong 1 năm, khoảng 17.600 lượt/ngày) chỉ để phục vụ KB8 (15 lần/ngày). Sau khi sửa câu lệnh, bước này chỉ còn 12 ms.
   - `IX_LICH_HEN_PT_MaGoiDaMua` (8,77 MB, tạo 180 ms) giảm 50 ms của bước kiểm tra PT, nhưng mỗi lần đặt hoặc đổi trạng thái lịch PT đều phải cập nhật index này; KB8 chỉ 15 lần/ngày × khoảng 85 ms là chấp nhận được. Nhóm (Bảo, Thư) cũng đã loại hai index này trong `docs/index-design.md` và FL-17.
   - Đo xong đã gỡ cả hai index nhóm 2 khỏi `FitLifeHub_Bench`.

### 4.3. KB9: xét hạng hằng đêm

| Ca | C0 | C1 | C2 | C3 | Ghi chú |
|---|---|---|---|---|---|
| `KB9` `usp_XetHangHangDem @Ngay='2026-12-12'` (80.000 hội viên, 16 lô) | 484 ms (478–545); CPU 483,40 ms; 329.193 LR | 586 ms (531–1.489); CPU 584,25 ms; 327.760 LR | 544 ms (500–752); CPU 544,00 ms; 327.756 LR | 580 ms (527–948); CPU 580,00 ms; 327.746 LR | Không có index nào giúp; chênh lệch thời gian nằm trong dao động giữa các lượt |
| `KB9_TongChiTieu` câu cộng chi tiêu 12 tháng | 63,99 ms; CPU 63,91 ms; 901 LR (D0) | 62,91 ms; CPU 62,85 ms; 901 LR (D1) | | | Clustered Index Scan `TH_CHI_TIEU_NGAY`, Stream Aggregate |
| `KB9_DoiSoat` `usp_DoiSoatHangTuHoaDon` (đối chứng từ `HOA_DON`) | 179 ms; CPU 724,83 ms; 10.315 LR | 271 ms; CPU 1.040,57 ms; 10.313 LR | 240 ms; CPU 854,25 ms; 10.307 LR | 226 ms; CPU 818,10 ms; 10.307 LR | D0/D1 đo bổ sung: 179 ms (CPU 713,25) / 178 ms (CPU 707,75); quét `HOA_DON` 2.865 LR |

- `KB9_DoiSoat` chạy song song nhiều luồng: CPU mỗi lần gọi 707–1.041 ms trong khi elapsed 178–271 ms; các ca khác CPU xấp xỉ elapsed (cột CPU đầy đủ trong `bench/banle/results/tong_hop.md`).
- KB9 chạy 1 lần/đêm lúc 02:00, khoảng 0,5 giây cho 80.000 hội viên. 320.307 logical reads của KB9 nằm ở bảng tạm `#CT` (tra cứu chi tiêu từng hội viên trong `CROSS APPLY`), không phải ở bảng của database nên không giải quyết bằng index.
- Với C1–C3, kế hoạch KB9 đọc danh sách `MaHV` của mỗi lô qua `IX_HOI_VIEN_SDT` (index hẹp hơn clustered), `HOI_VIEN` giảm 5.411 → 3.970 logical reads; không ảnh hưởng kết quả.

---

## 5. Kết quả đo truy vấn phụ BL-TV (warm cache, trung vị 5 lượt)

| Truy vấn | C0 Baseline (elapsed; CPU; LR) | C1 Nhóm 1 (elapsed; CPU; LR) | Toán tử C0 → C1 |
|---|---|---|---|
| **BL-TV1** tìm hội viên theo SĐT | 13,03 ms; 13,01 ms; 1.750 | **0,061 ms; 0,05 ms; 6** | Clustered Index Scan `HOI_VIEN` → Index Seek `IX_HOI_VIEN_SDT` + Key Lookup |
| BL-TV3 tra cứu sản phẩm | 0,102 ms; 0,10 ms; 6 | 0,145 ms; 0,15 ms; 6 | Không đổi (bảng 1 trang) |
| BL-TV4 xem/in hóa đơn | 0,144 ms; 0,16 ms; 13 | 0,228 ms; 0,23 ms; 13 | Không đổi (toàn bộ seek theo khóa chính) |
| **BL-TV5** 20 giao dịch điểm gần nhất | 25,79 ms; 25,77 ms; 2.218 | **0,082 ms; 0,09 ms; 6** | Clustered Index Scan `LICH_SU_DIEM` → Index Seek `IX_LICH_SU_DIEM_MaHV_ThoiDiem` |
| BL-TV6 báo cáo tồn kho chi nhánh | 0,104 ms; 0,11 ms; 12 | 0,144 ms; 0,15 ms; 12 | Không đổi |

- BL-TV1 nhanh **khoảng 210 lần** (1.750 → 6 LR), BL-TV5 nhanh **khoảng 310 lần** (2.218 → 6 LR).
- BL-TV3, BL-TV4, BL-TV6 không đổi logical reads; chênh lệch 0,04–0,08 ms nằm dưới độ phân giải đo.

---

## 6. Chi phí ghi và các ứng viên index đã đo rồi loại

### 6.1. Chi phí ghi từng dòng (D0 = chỉ index của schema, D1 = có B1, B2, B3; trung vị 5 lượt, mỗi lượt lặp 200 lần, ROLLBACK)

| Thao tác | D0 | D1 | Chênh lệch |
|---|---|---|---|
| `INSERT` 1 bút toán `LICH_SU_DIEM` (kèm 1 câu chọn hóa đơn, rồi `ROLLBACK`) | 0,519 ms; 43 LR (`LICH_SU_DIEM` 6) | 0,578 ms; 59 LR (`LICH_SU_DIEM` 12) | +0,06 ms; tổng **+16 LR**, gồm +8 ở câu `INSERT` (trong đó `LICH_SU_DIEM` +6 theo `STATISTICS IO`) và +8 ở `ROLLBACK` |
| `UPDATE HOI_VIEN` điểm, chi tiêu, hạng (như KB7) | 0,082 ms; 6 LR | 0,061 ms; 6 LR | Không đổi (B3 không chứa cột bị cập nhật) |
| `INSERT` 1 hội viên mới | 0,061 ms; 8 LR | 0,082 ms; 16 LR | +8 LR do ghi thêm vào B3 |
| `INSERT` 2.000 bút toán `LICH_SU_DIEM` một lần (C0 → C1) | 66,31 ms; 25.430 LR | 127 ms; 67.501 LR | +0,03 ms mỗi dòng; kế hoạch đổi sang sắp xếp theo từng index trước khi chèn |

Tách riêng từng bước bằng `sys.dm_exec_requests` (200 lần, trung bình): câu chọn hóa đơn 25 LR ở cả D0 và D1; câu `INSERT` 12,2 LR (D0) → 20,1 LR (D1); `ROLLBACK` 6,0 LR (D0) → 14,0 LR (D1). `STATISTICS IO` chỉ ghi câu chọn hóa đơn và câu `INSERT` (D0: `HOA_DON` 25 + 3, `HOI_VIEN` 3, `LICH_SU_DIEM` 6; D1: `LICH_SU_DIEM` 12), không ghi phần đọc khi `ROLLBACK` hoàn tác dòng ở từng index, nên tổng của phiên lớn hơn phần cộng theo bảng. Khi ứng dụng thật `COMMIT`, phần tăng thêm ứng với câu `INSERT` là khoảng +8 LR mỗi bút toán.

Với khoảng 1.500 lần thanh toán/ngày (KB7, mỗi lần tối đa 2 bút toán điểm), chi phí ghi thêm khoảng 3.000 × 0,06 ms ≈ 0,2 giây/ngày, rất nhỏ so với 26–28 ms tiết kiệm được ở **mỗi** lần thanh toán.

### 6.2. Ứng viên bị loại (cấu hình D2, đo xong đã gỡ)

| Ứng viên | Kích thước, thời gian tạo | Kết quả đo | Quyết định |
|---|---|---|---|
| `HOI_VIEN (SDT) INCLUDE (HoTen, HangHoiVien, DiemHienCo)` thay cho B3 | 5,66 MB (B3: 2,51 MB); 112 ms | BL-TV1: 6 → 3 LR, thời gian 0,020 → 0,041 ms (không khác); `UPDATE` điểm/hạng của KB7: **6 → 12 LR** vì `DiemHienCo`, `HangHoiVien` nằm trong `INCLUDE` | Loại: lợi 3 logical reads cho 190 lần tra cứu/giờ cao điểm, nhưng mỗi lần thanh toán của hội viên phải ghi thêm vào index |
| `TH_CHI_TIEU_NGAY (Ngay) INCLUDE (TongChiTieuHopLe)` cho câu tổng 12 tháng của KB9 | 4,50 MB; 96 ms | 901 → 564 LR nhưng **63,99 → 79,14 ms (chậm hơn)**: đọc theo `Ngay` mất thứ tự `MaHV`, phải dùng Hash Aggregate | Loại |
| `HOA_DON (NgayThanhToan) INCLUDE (MaHV, TrangThai, TongTien, GiamGia)` cho `usp_DoiSoatHangTuHoaDon` | 12,92 MB; 115 ms | 10.313 → 9.144 LR, thời gian 178 → 199 ms (không nhanh hơn); thủ tục chỉ chạy đối soát | Loại (đồng thời giữ `HOA_DON` gọn cho KB7, đúng `docs/index-design.md`) |
| `LICH_SU_DIEM (MaHD) INCLUDE (Loai, SoDiem)` **không lọc** so với B1 có lọc | 9,03 MB; 163 ms (B1: 8,99 MB; 132 ms) | Cả hai đều Index Seek, đều 3 LR, 0,041 ms | Giữ bản có lọc (B1); hai bản tương đương về hiệu năng |
| `CHECK_IN (MaGoiDaMua)`, `LICH_HEN_PT (MaGoiDaMua) INCLUDE (TrangThai)` | 199,39 MB / 8,77 MB; 8.571 ms / 180 ms | Xem mục 4.2 | Loại, thay bằng sửa câu lệnh KB8 |

---

## 7. Đo cache lạnh (`CHECKPOINT; DBCC DROPCLEANBUFFERS` trước mỗi lần, 3 lần, chỉ trên container local)

Câu lệnh và tham số giống hệt ca đo cache nóng (`TV1_SDT`, `TV5_LichSuDiem`, `KB8_DIEM` trong `banle_index_benchmark.sql`). Elapsed và CPU đo bằng `SYSDATETIME()` và `sys.dm_exec_requests` quanh đúng câu truy vấn; physical/read-ahead reads lấy từ `STATISTICS IO`. Lần đo thứ 1, 2, 3:

| Truy vấn | D0 Baseline: elapsed (ms) | D0: CPU (ms) | D0: STATISTICS IO mỗi lần | D1 Đề xuất: elapsed (ms) | D1: CPU (ms) | D1: STATISTICS IO mỗi lần |
|---|---|---|---|---|---|---|
| BL-TV1 tìm hội viên theo SĐT | 29,0; 25,1; 24,8 | 24; 23; 23 | `HOI_VIEN` 1.750 logical, 2 physical, 1.736 read-ahead | 0; 4,1; 4,1 | 1; 0; 1 | `HOI_VIEN` 6 logical, 6 physical, 0 read-ahead (Index Seek + Key Lookup) |
| BL-TV5 20 giao dịch điểm gần nhất (kèm câu đọc hạng hội viên) | 50,1; 41,7; 41,4 | 41; 38; 41 | `LICH_SU_DIEM` 2.215 logical, 2 physical, 2.206 read-ahead; `HOI_VIEN` 3 logical, 3 physical | 4,2; 4,2; 8,4 | 1; 0; 1 | `LICH_SU_DIEM` 3 logical, 3 physical; `HOI_VIEN` 3 logical, 3 physical |
| Điểm theo hóa đơn (`KB8_DIEM`) | 130,4; 96,5; 93,0 | 122; 96; 89 | `LICH_SU_DIEM` 2.215 logical, 2 physical, 2.206 read-ahead | 4,1; 0; 0 | 1; 0; 1 | `LICH_SU_DIEM` 3 logical, 3 physical, 0 read-ahead |

Khi dữ liệu chưa nằm trong bộ nhớ, Baseline phải đọc từ đĩa gần như cả bảng (1.736–2.206 trang), còn khi có index chỉ đọc 3–6 trang. Giá trị 0 ms là do bước nhảy 4 ms của đồng hồ, không phải thời gian thật bằng 0. Bản đo cache lạnh trước đó dùng câu rút gọn (chỉ lấy `MaHV`, `ThoiDiem`, `SUM(SoDiem)`) nên không khớp với ca cache nóng; đã thay bằng câu giống hệt và đo lại.

---

## 8. Kiểm thử chức năng sau khi cài index và sửa KB8

Mỗi bộ test chạy trên một bản restore riêng của `FitLifeHub_smoke.bak`, cài `db/02_procs.sql` (bản mới), `EXEC dbo.usp_DongBoMaBanLe`, rồi `db/04_indexes_banle.sql`:

| Bộ test | Kết quả |
|---|---|
| [tests/banle/test_FL03_thanh_toan.sql](../tests/banle/test_FL03_thanh_toan.sql) (KB7, gồm ca hội viên bị khóa hoặc ngừng sử dụng không được mua gói) | **19/19 ĐẠT** |
| [tests/banle/test_FL04_huy_hoa_don.sql](../tests/banle/test_FL04_huy_hoa_don.sql) (KB8, gồm ca gói đã check-in phải bị chặn, kể cả khi giờ check-in ghi trước lúc thanh toán) | **20/20 ĐẠT** |
| [tests/banle/test_FL12_xet_hang.sql](../tests/banle/test_FL12_xet_hang.sql) (KB9) | **8/8 ĐẠT** |

---

## 9. Danh sách file

| File | Nội dung |
|---|---|
| [db/04_indexes_banle.sql](../db/04_indexes_banle.sql) | Cài 3 nonclustered index B1, B2, B3 |
| [db/02_procs_banle.sql](../db/02_procs_banle.sql) | KB8 thêm điều kiện `ThoiGianVao >= @KichHoatSomNhat`; KB7 chặn hội viên không hoạt động mua gói |
| [bench/banle/banle_index_benchmark.sql](../bench/banle/banle_index_benchmark.sql) | 18 ca đo KB7, KB8, KB9, BL-TV1..6 và ghi 2.000 bút toán; mở được trực tiếp trong SSMS |
| [bench/banle/banle_do_bo_sung.sql](../bench/banle/banle_do_bo_sung.sql) | 7 ca đo bổ sung: chi phí ghi từng dòng, các câu dùng để so ứng viên bị loại |
| [bench/banle/banle_demo_ssms.sql](../bench/banle/banle_demo_ssms.sql) | Demo trước/sau trong SSMS bằng hint `WITH (INDEX(...))` cho BL-TV1, BL-TV5, điểm theo hóa đơn, kiểm tra check-in của KB8 |
| [bench/banle/ung_vien_nhom1.sql](../bench/banle/ung_vien_nhom1.sql), [ung_vien_nhom2.sql](../bench/banle/ung_vien_nhom2.sql), [ung_vien_loai.sql](../bench/banle/ung_vien_loai.sql) | Tạo các index đem ra so sánh (in thời gian tạo) |
| [bench/banle/xoa_index_ung_vien.sql](../bench/banle/xoa_index_ung_vien.sql), [xoa_ung_vien_loai.sql](../bench/banle/xoa_ung_vien_loai.sql) | Gỡ index để quay về Baseline |
| [bench/banle/kich_thuoc_index.sql](../bench/banle/kich_thuoc_index.sql) | Kích thước (MB), số dòng, số tầng của mọi index trên các bảng liên quan |
| [bench/banle/clustered_review.sql](../bench/banle/clustered_review.sql) | Số trang lá, số tầng, byte/dòng, % đầy trang, % phân mảnh của clustered index 9 bảng |
| [bench/banle/cache_lanh.sql](../bench/banle/cache_lanh.sql) | Đo cache lạnh 3 truy vấn |
| [bench/banle/run_banle_benchmark.sh](../bench/banle/run_banle_benchmark.sh), [run_bo_sung.sh](../bench/banle/run_bo_sung.sh) | Chạy tự động các cấu hình C0–C3, D0–D2 và lưu log |
| [bench/banle/tong_hop_ket_qua.py](../bench/banle/tong_hop_ket_qua.py) | Tổng hợp log thành bảng Markdown, tách actual plan thành file `.sqlplan` |
| [bench/banle/results/](../bench/banle/results/) | `tong_hop.md`, `tong_hop_bo_sung.md`, `raw/` (kích thước index, thời gian tạo, review clustered, cache lạnh, dòng kết quả của mọi lượt đo), `plans/` (actual execution plan của C0, C2, D0, D1, D2) |

---

## 10. Hướng dẫn chạy lại và xem trên SSMS

```powershell
python data-gen/generate.py --profile benchmark --output seed-data/benchmark
# Trong container (thư mục /workspace): tạo DB FitLifeHub_Bench, chạy db/01_schema.sql,
# data-gen/load.sql -v SeedDir="/seed/benchmark", db/02_procs.sql, EXEC dbo.usp_DongBoMaBanLe,
# data-gen/verify.sql -v AsOf="2026-12-12"
bash bench/banle/run_banle_benchmark.sh
bash bench/banle/run_bo_sung.sh
```

Xem trên SSMS:

1. Kết nối `localhost,1433` (tài khoản `sa`), chọn database `FitLifeHub_Bench` (đang ở cấu hình đề xuất: có B1, B2, B3 và KB8 bản sửa).
2. Mở `bench/banle/banle_demo_ssms.sql`, bấm **Ctrl+M** (Include Actual Execution Plan) rồi **F5**. Tab *Messages* có logical reads và CPU/elapsed của từng cặp TRƯỚC/SAU; tab *Execution plan* thấy Clustered Index Scan (TRƯỚC) và Index Seek (SAU).
3. Mở file `.sqlplan` trong `bench/banle/results/plans/` (ví dụ `C0_Baseline_KB7d.sqlplan` và `C2_Nhom1_KB8moi_KB7d.sqlplan`) để so kế hoạch đã chụp lúc đo.
4. Muốn chạy toàn bộ bộ đo trong SSMS: mở `bench/banle/banle_index_benchmark.sql`, F5; mỗi ca in dòng `@@END <ca> n=... elapsed_us=... cpu_ms=... lr=...` ở tab *Messages*.

---

## 11. Kết luận

| Đối tượng | Quyết định | Căn cứ |
|---|---|---|
| Clustered index 9 bảng | **Giữ nguyên** | Khóa tăng dần hoặc theo đúng đường truy cập chính; phân mảnh 0–0,22% (riêng `TH_DOANH_THU_NGAY` 3,45% trên 29 trang); mọi bước theo khóa chính 2–24 LR |
| B1 `IX_LICH_SU_DIEM_MaHD` (có lọc) | **Cài** | KB7 26–28 ms → 0,4–5,4 ms; KB8 đọc điểm 2.215 → 3 LR |
| B2 `IX_LICH_SU_DIEM_MaHV_ThoiDiem` | **Cài** | BL-TV5 25,79 → 0,082 ms; 2.218 → 6 LR |
| B3 `IX_HOI_VIEN_SDT` | **Cài** | BL-TV1 13,03 → 0,061 ms; 1.750 → 6 LR |
| KB8: thêm `ThoiGianVao >= @KichHoatSomNhat` | **Sửa thủ tục** | KB8 1.589 → 85 ms; `CHECK_IN` 60.217 → 546 LR; không cần index 199 MB trên `CHECK_IN` |
| `CHECK_IN(MaGoiDaMua)`, `LICH_HEN_PT(MaGoiDaMua)` | Loại | Chi phí ghi trên bảng lớn/ghi nhiều, chỉ phục vụ KB8 15 lần/ngày |
| `HOI_VIEN(SDT) INCLUDE`, `TH_CHI_TIEU_NGAY(Ngay)`, `HOA_DON(NgayThanhToan)` | Loại | Không nhanh hơn hoặc làm ghi tốn hơn (mục 6.2) |

Chi phí của bộ đề xuất: **23,20 MB**, tạo trong **0,4 giây**, ghi thêm khoảng **0,06 ms cho mỗi bút toán điểm** và 8 logical reads cho mỗi hội viên mới.
