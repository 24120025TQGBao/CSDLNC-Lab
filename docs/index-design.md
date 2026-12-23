# Thiết kế Chỉ mục (Indexes) & Tài liệu Họp chốt Mốc 2 — FitLife Hub

Tài liệu này tổng hợp phân tích truy vấn từ các Stored Procedures ở Mốc 1 (`FL-01`–`FL-07`), đề xuất **bộ lõi tinh gọn 4 Nonclustered Index** cho cấu hình **Tuned** (`db/04_indexes.sql`), giải thích rõ các ứng viên đã **chủ động loại bỏ** để tránh *over-indexing / write penalty*, và hướng dẫn đo kiểm 4 cấu hình cho Mốc 2 (`FL-08`–`FL-15`).

Tham chiếu: [docs/schema.md](schema.md), [docs/demo-contract.md](demo-contract.md), [docs/data-generation.md](data-generation.md), [docs/diagrams/FitLife_Query_Relation_Matrix.drawio](diagrams/FitLife_Query_Relation_Matrix.drawio), [db/01_schema.sql](../db/01_schema.sql), [db/05_partition.sql](../db/05_partition.sql).

---

## 1. Quy mô dữ liệu Benchmark (`seed = 262701`, 80.000 hội viên, 12 chi nhánh)

Chỉ mục hiệu năng tập trung vào **8 bảng lớn (`>= 70.000` dòng)**; các bảng danh mục nhỏ (5–148 dòng) nằm gọn trong 1–3 trang 8 KB nên không đánh thêm index.

| Bảng | Số dòng Benchmark | Clustered Index hiện tại (Baseline) | Hiện trạng truy cập & Ghi chú |
|---|---:|---|---|
| `CHECK_IN` | 6.423.103 | `CX_CHECK_IN_ThoiGianVao (ThoiGianVao, MaCheckIn)` (16B cố định) | Ghi nặng (~20k lượt/ngày), phân vùng tháng trên `FitLifeHubPartitioned`. **Cần `I2`** cho KB5/FL-13 |
| `CHI_TIET_HOA_DON` | 226.690 | `PK_CHI_TIET_HOA_DON (MaHD, MaDong)` | Đã tối ưu sẵn (seek theo `MaHD` từ `HOA_DON`) |
| `LICH_SU_DIEM` | 174.086 | `PK_LICH_SU_DIEM (MaGD)` | Có `UQ (MaYeuCau)`, **chưa có index theo `MaHD`** → **Cần `I4`** cho KB7/KB8 |
| `HOA_DON` | 163.872 | `PK_HOA_DON (MaHD)` | **Chưa có index theo `MaHV`** → **Cần `I1`** cho KB1 (`< 50 ms`) |
| `LICH_HEN_PT` | 160.061 | `PK_LICH_HEN_PT (MaLichHen)` | Có 2 filtered unique theo `Đã đặt`, **chưa có index cho `Đã hoàn thành`** → **Cần `I3`** cho KB4.1/4.3 |
| `TH_CHI_TIEU_NGAY` | 159.964 | `PK_TH_CHI_TIEU_NGAY (MaHV, Ngay)` | Đã tối ưu sẵn cho KB9 (Stream Aggregate theo `MaHV`, không cần Sort) |
| `GOI_DA_MUA` | 141.369 | `PK_GOI_DA_MUA (MaGoiDaMua)` | Đã có `UQ (MaHD, MaDong)` (seek nhanh + 1–2 Key Lookup nhỏ → không cần thêm index) |
| `HOI_VIEN` | 80.000 | `PK_HOI_VIEN (MaHV)` | Đã có `PK (MaHV)` + `UX_HOI_VIEN_CCCD` (đủ cho KB1–KB9) |

---

## 2. Hiện trạng 5 Filtered Unique Index Baseline (đã có trong `db/01_schema.sql`)

Bắt buộc có mặt ở **cả Baseline và Tuned** để bảo vệ toàn vẹn nghiệp vụ dưới đồng thời (không được xóa khi đo Baseline):

1. `UX_HOI_VIEN_CCCD` trên `HOI_VIEN (CCCD) WHERE CCCD IS NOT NULL` (BR 72)
2. `UX_LICH_SU_CONG_TAC_DotMo` trên `LICH_SU_CONG_TAC (MaNV) WHERE DenLuc IS NULL` (BR 63)
3. `UX_CHECK_IN_LuotMo` trên `CHECK_IN (MaHV) WHERE ThoiGianRa IS NULL ON [PRIMARY]` (BR 48 — toàn cục, không phân vùng, chỉ chứa vài chục lượt mở thay vì 6,42M dòng)
4. `UX_LICH_HEN_PT_CaHLV` trên `LICH_HEN_PT (MaPT, NgayGioTap) WHERE TrangThai = N'Đã đặt'` (BR 54)
5. `UX_LICH_HEN_PT_CaHoiVien` trên `LICH_HEN_PT (MaHV, NgayGioTap) WHERE TrangThai = N'Đã đặt'` (BR 54)

---

## 3. Bộ lõi 4 Chỉ mục Hiệu năng (`db/04_indexes.sql`)

Nguyên tắc chọn: **chỉ giữ những index mang lại giảm đọc từ 10x–1.000x cho các kịch bản chính (KB1–KB9)**, tối giản cột khóa & `INCLUDE` để giảm thiểu *write penalty*.

| Mã | Tên Index | Bảng | Định nghĩa | Kịch bản hưởng lợi | Baseline → Tuned |
|---|---|---|---|---|---|
| **I1** | `IX_HOA_DON_MaHV_TrangThai` | `HOA_DON` (164k) | `(MaHV, TrangThai)` *(không cần `INCLUDE`, vì `MaHD` đã nằm sẵn ở trang lá qua Clustered Key)* | **KB1** (Check-in cổng `< 50 ms`, 20k lượt/ngày) | Quét 164k dòng `HOA_DON` mỗi lần quẹt thẻ (vì `GOI_DA_MUA` không có `MaHV`) → **Covering Index Seek ~3 trang** |
| **I2** | `IX_CHECK_IN_MaCN_ThoiGianVao` | `CHECK_IN` (6.42M) | `(MaCN, ThoiGianVao)` `INCLUDE (ThoiGianRa, MaHV)` *(aligned `ON ps_CheckIn_Thang(ThoiGianVao)` ở DB phân vùng)* | **KB5** (Lấp đầy theo giờ — FL-05), **FL-13** (so sánh phân vùng vs không phân vùng) | Quét 12 chi nhánh trộn lẫn trong `CX_CHECK_IN_ThoiGianVao` (~372 MB) → **Covering Seek đúng 1/12 chi nhánh** |
| **I3** | `IX_LICH_HEN_PT_HoanThanh_NgayGioTap` | `LICH_HEN_PT` (160k) | `(NgayGioTap, MaPT)` `INCLUDE (MaCN, MaGoiDaMua)` `WHERE TrangThai = N'Đã hoàn thành'` | **KB4.1** (hoa hồng PT theo tháng), **KB4.3** (đối soát lịch sử công tác) | Clustered Index Scan 160k dòng → **Filtered Covering Seek đúng 1 tháng** (~13k dòng) |
| **I4** | `IX_LICH_SU_DIEM_MaHD` | `LICH_SU_DIEM` (174k) | `(MaHD)` `INCLUDE (Loai, SoDiem)` | **KB7** (câu `SELECT` kết quả cuối `usp_ThanhToanHoaDon`), **KB8** (hoàn/thu hồi điểm) | Quét 174k dòng ở *mỗi* giao dịch thanh toán KB7 → **Covering Seek ~3 trang** *(tùy chọn: có thể bỏ nếu sửa KB7 không join lại `LICH_SU_DIEM` ở lần thanh toán đầu)* |

---

## 4. Các Ứng viên Đã Khảo sát & Chủ động Loại bỏ (Tránh Over-Indexing)

Đây là phần rất quan trọng để bảo vệ trước giảng viên khi vấn đáp GĐ2:

| Ứng viên đã xem xét | Vì sao KHÔNG đánh index? | Cách xử lý thay thế |
|---|---|---|
| **`CHECK_IN (MaGoiDaMua)`** (cho KB8 kiểm tra gói đã check-in chưa) | `CHECK_IN` có 6,42M dòng & 20k `INSERT`/ngày → thêm index này tốn ~180 MB, tăng write penalty mỗi lần quẹt thẻ, và tạo thêm 1 **non-aligned index** cản trở `SWITCH PARTITION`. | KB8 chỉ cho hủy hóa đơn trong **7 ngày** sau `NgayThanhToan`, và không thể check-in trước lúc thanh toán → chỉ cần thêm `AND ThoiGianVao >= @NgayThanhToan` trong KB8 để **Seek trực tiếp `CX_CHECK_IN_ThoiGianVao`** (chỉ đọc 1–2 phân vùng gần nhất, ~10–15 ms cho thao tác hủy hiếm gặp). |
| **`GOI_DA_MUA (MaHD) INCLUDE (6 cột)`** (covering cho KB1/KB8) | Bảng đã có `UQ_GOI_DA_MUA_DongNguon (MaHD, MaDong)`. Mỗi hóa đơn chỉ có 1–2 gói nên Key Lookup chỉ tốn ~0.1 ms, trong khi bảng `GOI_DA_MUA` bị `UPDATE` liên tục (đặt/hủy PT, check-in Spa). | Dùng trực tiếp `UQ_GOI_DA_MUA_DongNguon`, tiết kiệm hoàn toàn chi phí ghi cho index rộng 6 cột. |
| **`HOA_DON (NgayThanhToan, MaCN)` & `(NgayHuy, MaCN)`** (cho KB6 nguồn) | Báo cáo KB6 bình thường đã đọc từ bảng tổng hợp `TH_DOANH_THU_NGAY` (4.380 dòng). Đánh thêm 2 index ngày trên `HOA_DON` tăng chi phí ghi cho KB7 mà chỉ phục vụ đối soát hiếm chạy, đồng thời làm mờ chênh lệch tốc độ giữa Summary vs. Source khi demo. | Giữ `HOA_DON` gọn với duy nhất `I1 (MaHV, TrangThai)`; để KB6 Summary vs. Source thể hiện rõ lợi ích của bảng tổng hợp. |
| **`LICH_HEN_PT (MaGoiDaMua)`** (cho KB8) | Hủy hóa đơn PT rất hiếm xảy ra; bảng 160k dòng quét ~15 ms chấp nhận được. `LICH_HEN_PT` đã có PK + 2 filtered unique + `I3`. | Không thêm để giữ chi phí ghi của KB3.1/KB3.2 ở mức thấp nhất. |
| **`HOI_VIEN (SDT)`** (cho HV-TVP1 lễ tân) | Không thuộc 9 kịch bản lõi KB1–KB9; 80k dòng quét ~10 ms. | Không cần thêm cho cấu hình Tuned cốt lõi. |
| **Index trên bảng danh mục nhỏ (5–148 dòng) & Partition `HOA_DON`/`LICH_HEN_PT`** | Bảng nhỏ nằm gọn trong 1–3 trang 8 KB; `HOA_DON`/`LICH_HEN_PT` (~20 MB) quá nhỏ để hưởng lợi từ phân vùng. | Giữ nguyên khối, không phân vùng theo `docs/demo-contract.md`. |

---

## 5. Phân tích Đánh đổi & Câu hỏi Vấn đáp GĐ2

### 5.1. Bẫy Parameter Sniffing với Filtered Index (`I1`, `I4` vs. `I3`)
- **`I3` dùng Filtered Index (`WHERE TrangThai = N'Đã hoàn thành'`):** Vì `usp_PT_TinhHoaHongThang` và `usp_PT_DoiSoatLichSuCongTac` đều lọc bằng hằng literal `N'$(PtCompleted)'`, SQL Server khớp ngay filtered index lúc biên dịch.
- **`I1` (`HOA_DON.MaHV`) và `I4` (`LICH_SU_DIEM.MaHD`) KHÔNG dùng `WHERE ... IS NOT NULL`:** Khi SP lọc bằng biến tham số (`WHERE h.MaHV = @MaHV`) mà không viết kèm `AND h.MaHV IS NOT NULL` hoặc `OPTION (RECOMPILE)`, SQL Server **bỏ qua filtered index**. Để non-filtered đảm bảo kế hoạch seek ổn định 100%.

### 5.2. Partitioning trên `CHECK_IN` (6.42M dòng): Aligned vs. Non-Aligned (`FL-13`)
- **Aligned (`ON ps_CheckIn_Thang(ThoiGianVao)`):** `CX_CHECK_IN_ThoiGianVao (ThoiGianVao, MaCheckIn)` và `I2` (`IX_CHECK_IN_MaCN_ThoiGianVao`).
- **Non-aligned (`ON [PRIMARY]`):** Chỉ còn đúng 2 index bắt buộc là `PK_CHECK_IN (MaCheckIn)` và `UX_CHECK_IN_LuotMo (MaHV) WHERE ThoiGianRa IS NULL` (nhờ bỏ `CHECK_IN(MaGoiDaMua)` nên không phát sinh thêm non-aligned index nào!).
- **Vấn đề & Cách xử lý:**
  1. **Không `SWITCH PARTITION` trực tiếp** khi còn non-aligned index → phải `DROP`/`DISABLE` rồi tạo lại khi archive phân vùng cũ.
  2. **KB1 / KB2 không có partition elimination theo ngày:** Seek theo `MaHV` trên `UX_CHECK_IN_LuotMo` (toàn cục), sau đó Key Lookup 1 dòng vào đúng phân vùng chứa lượt mở.
  3. **Bẫy Partition Elimination ở KB5 (`usp_BaoCao_LapDayTheoGio`):** Vì KB5 giữ lượt vào từ ngày trước còn mở (`ThoiGianVao <= @MocCuoi`, không có cận dưới `ThoiGianVao >= ...`), SQL Server chỉ loại bỏ được các phân vùng *sau* `@MocCuoi` chứ không loại bỏ các phân vùng *trước* đó! Trong `FL-13` cần đo cả **KB5 tổng quát** (cho thấy `Actual Partition Count` thực tế) lẫn **truy vấn có cận dưới theo ngày/biên tháng** (cho thấy loại bỏ xuống còn 1–2 phân vùng).
  4. **Write Penalty của `I2`:** `ThoiGianRa` đặt ở `INCLUDE` (không đặt ở Key) nên khi check-out (`UPDATE ThoiGianRa`) chỉ ghi đè tại chỗ trên trang lá, không phải di chuyển dòng trong cây B-tree.

### 5.3. Hạ chuẩn (Bảng tổng hợp `TH_DOANH_THU_NGAY`, `TH_CHI_TIEU_NGAY` & Cột cache `HOI_VIEN`)
- **Tranh chấp khóa dòng nóng (*hot-row contention*):** Mọi KB7/KB8 cùng ngày tại 1 chi nhánh đều `UPDATE WITH (UPDLOCK, HOLDLOCK)` cùng 1 dòng `(Ngay, MaCN)` trên `TH_DOANH_THU_NGAY` → đặt bước này **cuối cùng** trong thứ tự khóa chung để thời gian giữ khóa ngắn nhất.
- **Lệch số liệu:** Cập nhật đồng bộ trong cùng transaction ACID với `HOA_DON`, kèm SP đối soát bảo vệ `usp_DoiSoat_DoanhThuNgay` (KB6) và applock `FitLife_XetHangHangDem` cho KB9.

---

## 6. Checklist cho buổi họp Thứ 3 (Chốt Index & Bắt đầu Mốc 2)

1. **Thống nhất tích hợp SP Mốc 1 lên `master`:**
   - **Tách file SP theo 4 phân hệ:** `db/02_procs_checkin.sql` (FL-01), `db/02_procs_pt_qlns.sql` (FL-02 + KB4), `db/02_procs_banle.sql` (FL-03 + bổ sung FL-04 KB8 & FL-12 KB9), và `db/proc_FL-05-06-07.sql` (FL-05/06/07); tạo file tổng `db/02_procs.sql` gồm các dòng `:r` gọi 4 file phân hệ.
   - **Dải mã lỗi đã tách (không còn trùng):** `501xx` (`data-gen/verify.sql`), `505xx–507xx` (Chi nhánh & Báo cáo), `510xx` (Bán lẻ & Hóa đơn), `520xx` (Lịch PT & Nhân sự), `530xx` (Hội viên & Check-in — FL-01 đã cập nhật).
   - **Lưu ý `SEQUENCE` khi nạp seed & reset demo:** FL-01/FL-02 khởi tạo `START WITH 90000000`, còn FL-03 (`seq_MaGD`, `seq_MaGoiDaMua`) khởi tạo `START WITH 1` và cần chạy `EXEC dbo.usp_DongBoMaBanLe;` sau mỗi lần nạp `load.sql` (họp chốt gọi tự động trong `docker/init-db.sh` hoặc thống nhất `START WITH 90000000`).
   - **Lưu ý cho Dung khi viết FL-04 (KB8):** Thêm `AND ThoiGianVao >= @NgayThanhToan` khi kiểm tra `CHECK_IN` để tận dụng `CX_CHECK_IN_ThoiGianVao` mà không cần thêm index trên `CHECK_IN(MaGoiDaMua)`.
2. **Chốt bộ 4 Index lõi (`I1`–`I4`) trong `db/04_indexes.sql`:**
   - Xác nhận có giữ `I4` (`LICH_SU_DIEM(MaHD)`) hay sửa KB7 bỏ join `LICH_SU_DIEM` ở lần thanh toán đầu.
3. **Quy trình đo 4 cấu hình cho báo cáo & FL-13:**
   - **C1 (Baseline Unpartitioned):** `FitLifeHub` chỉ có `01_schema.sql`.
   - **C2 (Baseline Partitioned):** `FitLifeHubPartitioned` có `01_schema.sql` + `05_partition.sql`.
   - **C3 (Tuned Unpartitioned):** `FitLifeHub` + `04_indexes.sql`.
   - **C4 (Tuned Partitioned):** `FitLifeHubPartitioned` + `04_indexes.sql` (với `I2` aligned trên `ps_CheckIn_Thang`).
   - Chạy [bench/index_benchmark_template.sql](../bench/index_benchmark_template.sql) trên bộ `benchmark` (6.42M `CHECK_IN`), lưu Actual Execution Plan (`.sqlplan`) + `STATISTICS IO/TIME` vào `bench/`.
