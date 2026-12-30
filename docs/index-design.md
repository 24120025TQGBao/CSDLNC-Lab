# Thiết kế Chỉ mục (Indexes) — Cấu hình Chốt Sau Đo kiểm Mốc 2 — FitLife Hub

Tài liệu này tổng hợp phân tích truy vấn từ các Stored Procedures ở Mốc 1 (`FL-01`–`FL-07`) và kết quả đo kiểm thực nghiệm Mốc 2 (`FL-13`–`FL-17`, `bench/banle/`), chốt **bộ lõi 6 Nonclustered Index (`I1`–`I6`)** cho cấu hình **Tuned** (`db/04_indexes.sql`), đồng thời giải thích rõ các ứng viên đã **chủ động loại bỏ** để tránh *over-indexing / write penalty*.

Tham chiếu: [docs/schema.md](schema.md), [docs/demo-contract.md](demo-contract.md), [docs/data-generation.md](data-generation.md), [docs/diagrams/FitLife_Query_Relation_Matrix.drawio](diagrams/FitLife_Query_Relation_Matrix.drawio), [db/01_schema.sql](../db/01_schema.sql), [db/05_partition.sql](../db/05_partition.sql).

---

## 1. Quy mô dữ liệu Benchmark (`seed = 262701`, 80.000 hội viên, 12 chi nhánh)

Chỉ mục hiệu năng tập trung vào **8 bảng lớn (`>= 70.000` dòng)**; các bảng danh mục nhỏ (5–148 dòng) nằm gọn trong 1–3 trang 8 KB nên không đánh thêm index.

| Bảng | Số dòng Benchmark | Clustered Index hiện tại (Baseline) | Hiện trạng truy cập & Ghi chú |
|---|---:|---|---|
| `CHECK_IN` | 6.423.103 | `CX_CHECK_IN_ThoiGianVao (ThoiGianVao, MaCheckIn)` (`470,45 MB` / `472,30 MB` part.) | Ghi nặng (~20k lượt/ngày), phân vùng tháng trên `FitLifeHubPartitioned`. **Cần `I2`** cho KB5/FL-13 |
| `CHI_TIET_HOA_DON` | 226.690 | `PK_CHI_TIET_HOA_DON (MaHD, MaDong)` | Đã tối ưu sẵn (seek theo `MaHD` từ `HOA_DON`) |
| `LICH_SU_DIEM` | 174.086 | `PK_LICH_SU_DIEM (MaGD)` | Có `UQ (MaYeuCau)`, **cần `I4` (theo `MaHD`)** cho KB7/KB8 và **`I5` (theo `MaHV, ThoiDiem DESC`)** cho BL-TV5 |
| `HOA_DON` | 163.872 | `PK_HOA_DON (MaHD)` | **Chưa có index theo `MaHV`** → **Cần `I1`** cho KB1 (`< 50 ms`) |
| `LICH_HEN_PT` | 160.061 | `PK_LICH_HEN_PT (MaLichHen)` | Có 2 filtered unique theo `Đã đặt`, **chưa có index cho `Đã hoàn thành`** → **Cần `I3`** cho KB4.1/4.3 |
| `TH_CHI_TIEU_NGAY` | 159.964 | `PK_TH_CHI_TIEU_NGAY (MaHV, Ngay)` | Đã tối ưu sẵn cho KB9 (Stream Aggregate theo `MaHV`, không cần Sort) |
| `GOI_DA_MUA` | 141.369 | `PK_GOI_DA_MUA (MaGoiDaMua)` | Đã có `UQ (MaHD, MaDong)` (seek nhanh + 1–2 Key Lookup nhỏ → không cần thêm index) |
| `HOI_VIEN` | 80.000 | `PK_HOI_VIEN (MaHV)` | Có `PK (MaHV)` + `UX_HOI_VIEN_CCCD`; thêm **`I6 (SDT)` hẹp** (không `INCLUDE`) cho BL-TV1 lễ tân |

---

## 2. Hiện trạng 5 Filtered Unique Index Baseline (đã có trong `db/01_schema.sql`)

Bắt buộc có mặt ở **cả Baseline và Tuned** để bảo vệ toàn vẹn nghiệp vụ dưới đồng thời (không được xóa khi đo Baseline):

1. `UX_HOI_VIEN_CCCD` trên `HOI_VIEN (CCCD) WHERE CCCD IS NOT NULL` (BR 72)
2. `UX_LICH_SU_CONG_TAC_DotMo` trên `LICH_SU_CONG_TAC (MaNV) WHERE DenLuc IS NULL` (BR 63)
3. `UX_CHECK_IN_LuotMo` trên `CHECK_IN (MaHV) WHERE ThoiGianRa IS NULL ON [PRIMARY]` (BR 48 — toàn cục, không phân vùng, chỉ chứa vài chục lượt mở thay vì 6,42M dòng)
4. `UX_LICH_HEN_PT_CaHLV` trên `LICH_HEN_PT (MaPT, NgayGioTap) WHERE TrangThai = N'Đã đặt'` (BR 54)
5. `UX_LICH_HEN_PT_CaHoiVien` trên `LICH_HEN_PT (MaHV, NgayGioTap) WHERE TrangThai = N'Đã đặt'` (BR 54)

---

## 3. Bộ lõi 6 Chỉ mục Hiệu năng Chốt (`db/04_indexes.sql`)

Nguyên tắc chọn: **chỉ giữ những index mang lại giảm đọc rõ rệt cho các kịch bản chính (KB1–KB9) và truy vấn quầy tần suất cao (`BL-TV1`, `BL-TV5`)**, tối giản cột khóa & `INCLUDE` để kiểm soát *write penalty* (`+0` đến `+8` LR).

| Mã | Tên Index | Bảng | Định nghĩa | Kịch bản hưởng lợi | Baseline → Tuned |
|---|---|---|---|---|---|
| **I1** | `IX_HOA_DON_MaHV_TrangThai` | `HOA_DON` (164k) | `(MaHV, TrangThai)` *(không cần `INCLUDE`, vì `MaHD` đã nằm sẵn ở trang lá qua Clustered Key)* | **KB1** (Check-in cổng `< 50 ms`, 20k lượt/ngày) | Quét 164k dòng `HOA_DON` (`2.731` LR) → **Covering Index Seek `3` LR** |
| **I2** | `IX_CHECK_IN_MaCN_ThoiGianVao` | `CHECK_IN` (6.42M) | `(MaCN, ThoiGianVao)` `INCLUDE (ThoiGianRa, MaHV)` *(aligned `ON ps_CheckIn_Thang(ThoiGianVao)` ở DB phân vùng)* | **KB5** (Lấp đầy theo giờ — FL-05), **FL-13** (so sánh phân vùng vs không phân vùng) | Quét 12 chi nhánh trộn lẫn trong `CX_CHECK_IN_ThoiGianVao` (`470,45 MB`) → **Covering Seek đúng 1/12 chi nhánh** |
| **I3** | `IX_LICH_HEN_PT_HoanThanh_NgayGioTap` | `LICH_HEN_PT` (160k) | `(NgayGioTap, MaPT)` `INCLUDE (MaCN, MaGoiDaMua)` `WHERE TrangThai = N'Đã hoàn thành'` | **KB4.1** (hoa hồng PT theo tháng), **KB4.3** (đối soát lịch sử công tác) | Clustered Index Scan 160k dòng (`2.140` LR) → **Filtered Covering Seek `73` LR** (`-96,6%`) |
| **I4** | `IX_LICH_SU_DIEM_MaHD` | `LICH_SU_DIEM` (174k) | `(MaHD)` `INCLUDE (Loai, SoDiem)` `WHERE MaHD IS NOT NULL` | **KB7** (`usp_ThanhToanHoaDon`), **KB8** (hoàn/thu hồi điểm) | Quét 174k dòng (`2.222` LR) → **Filtered Covering Seek `3–16` LR** |
| **I5** | `IX_LICH_SU_DIEM_MaHV_ThoiDiem` | `LICH_SU_DIEM` (174k) | `(MaHV, ThoiDiem DESC)` `INCLUDE (Loai, SoDiem, MaHD)` | **BL-TV5** (20 giao dịch điểm gần nhất tại quầy) | Quét 174k dòng + Sort (`2.218` LR, `25,8 ms`) → **Covering Seek `6` LR, `0,08 ms`** (0 Sort, 0 Key Lookup) |
| **I6** | `IX_HOI_VIEN_SDT` | `HOI_VIEN` (80k) | `(SDT)` *(chủ động KHÔNG `INCLUDE` điểm/hạng để không làm chậm `UPDATE` KB7)* | **BL-TV1** (Tra cứu hội viên theo SĐT tại quầy lễ tân) | Quét 80k dòng (`1.750` LR, `13,0 ms`) → **Index Seek + 1 Key Lookup `6` LR, `0,06 ms`** |

---

## 4. Các Ứng viên Đã Khảo sát & Chủ động Loại bỏ (Tránh Over-Indexing)

Đây là phần rất quan trọng để bảo vệ trước giảng viên khi vấn đáp GĐ2 (đã đo thực chứng trong cấu hình `D2_UngVienLoai`):

| Ứng viên đã xem xét | Vì sao KHÔNG đánh index? | Cách xử lý thay thế |
|---|---|---|
| **`CHECK_IN (MaGoiDaMua)`** (cho KB8 kiểm tra gói đã check-in chưa) | `CHECK_IN` có 6,42M dòng & 20k `INSERT`/ngày → thêm index này tốn `199,39 MB`, tạo mất `8,57 s`, tăng write penalty mỗi lần quẹt thẻ và tạo thêm 1 **non-aligned index** cản trở `SWITCH PARTITION`. | Dùng `@KichHoatSomNhat = MIN(NgayKichHoat)` của các gói trong hóa đơn rồi lọc `AND c.ThoiGianVao >= @KichHoatSomNhat` trong KB8 để **Seek trực tiếp `CX_CHECK_IN_ThoiGianVao`** (`60.217` → `547` LR nếu đã kích hoạt, `0` LR nếu chưa kích hoạt). |
| **`GOI_DA_MUA (MaHD) INCLUDE (6 cột)`** (covering cho KB1/KB8) | Bảng đã có `UQ_GOI_DA_MUA_DongNguon (MaHD, MaDong)`. Mỗi hóa đơn chỉ có 1–2 gói (`3` LR), trong khi bảng `GOI_DA_MUA` bị `UPDATE` ở 5 kịch bản ghi nóng. | Dùng trực tiếp `UQ_GOI_DA_MUA_DongNguon`, tiết kiệm hoàn toàn chi phí ghi cho index rộng 6 cột. |
| **`HOA_DON (NgayThanhToan, MaCN)` & `(NgayHuy, MaCN)`** (cho KB6/KB9 nguồn) | Đo thực chứng trên `D2` (`12,92 MB`): `usp_DoiSoatHangTuHoaDon` *không nhanh hơn* (`178 ms` → `199 ms`), trong khi làm tăng chi phí ghi KB7 và KB6 đã đọc `TH_DOANH_THU_NGAY` (`0–19 ms`). | Giữ `HOA_DON` gọn với duy nhất `I1 (MaHV, TrangThai)`; để KB6 Summary vs. Source thể hiện rõ lợi ích của bảng tổng hợp. |
| **`LICH_HEN_PT (MaGoiDaMua)`** (cho KB8) | Tốn `8,77 MB`, chỉ phục vụ KB8 hiếm gặp (quét hiện tại `25–29 ms`), nhưng làm tăng chi phí ghi cho mọi lượt đặt/hủy lịch PT (`KB3.1`/`KB3.2`). | Không thêm để giữ chi phí ghi của KB3.1/KB3.2 ở mức thấp nhất. |
| **`HOI_VIEN (SDT) INCLUDE (HoTen, HangHoiVien, DiemHienCo)`** | Đo thực chứng trên `D2` (`5,66 MB`): `BL-TV1` không nhanh hơn (`0,02` vs `0,04 ms`), nhưng `UPDATE` điểm/hạng của KB7 **tăng gấp đôi trang đọc (`6` → `12` LR)**. | Chỉ giữ **`I6` hẹp trên `(SDT)` không `INCLUDE`**: vừa đạt `0,06 ms` (`6` LR) cho `BL-TV1`, vừa giữ nguyên `+0` LR write penalty khi KB7 cập nhật điểm/hạng. |
| **`TH_CHI_TIEU_NGAY (Ngay) INCLUDE (TongChiTieuHopLe)`** | Đo thực chứng trên `D2` (`4,50 MB`): câu cộng 12 tháng của KB9 **chậm hơn (`63,99 ms` → `79,14 ms`)** vì mất thứ tự `MaHV` của PK và buộc đổi sang Hash Aggregate. | Dùng trực tiếp `PK_TH_CHI_TIEU_NGAY (MaHV, Ngay)` để giữ Stream Aggregate (`904` LR, `60 ms`). |
| **Index trên bảng danh mục nhỏ (5–148 dòng) & Partition `HOA_DON`/`LICH_HEN_PT`** | Bảng nhỏ nằm gọn trong 1–3 trang 8 KB; `HOA_DON` (`21,34 MB`) / `LICH_HEN_PT` (`16,72 MB`) quá nhỏ để hưởng lợi từ phân vùng. | Giữ nguyên khối, không phân vùng theo `docs/demo-contract.md`. |

---

## 5. Phân tích Đánh đổi & Câu hỏi Vấn đáp GĐ2

### 5.1. Bẫy Parameter Sniffing với Filtered Index (`I1` vs. `I3`, `I4`)
- **`I3` (`WHERE TrangThai = N'Đã hoàn thành'`) và `I4` (`WHERE MaHD IS NOT NULL`):**
  - `I3` khớp trực tiếp hằng literal `N'$(PtCompleted)'` trong `usp_PT_TinhHoaHongThang` và `usp_PT_DoiSoatLichSuCongTac`.
  - `I4` khớp khi câu truy vấn trong `KB7`/`KB8` kèm `MaHD IS NOT NULL` (đã xác minh Index Seek `3–16` LR trong `bench/banle/results/plans/`).
- **`I1` (`HOA_DON (MaHV, TrangThai)`) KHÔNG đặt `WHERE MaHV IS NOT NULL`:** Vì `KB1` lọc bằng biến tham số `WHERE h.MaHV = @MaHV` (không ép `OPTION (RECOMPILE)` trên đường nóng 20k lượt/ngày), giữ non-filtered đảm bảo kế hoạch seek ổn định 100% tránh *parameter sniffing*.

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

## 6. Ghi chú Triển khai & Kiểm chứng 4 Cấu hình (Đã hoàn tất)

1. **Cấu trúc script CSDL đã hợp nhất:**
   - 4 file SP phân hệ được gọi qua master loader `db/02_procs.sql`: `db/02_procs_checkin.sql`, `db/02_procs_pt_qlns.sql`, `db/02_procs_banle.sql`, `db/proc_FL-05-06-07.sql` (21 SP gồm cả `usp_DongBoMaBanLe` và `usp_CapNhatGoiHetHan`).
   - Dải mã lỗi tách biệt không trùng: `501xx` (`data-gen/verify.sql`), `505xx–507xx` (Chi nhánh & Báo cáo), `510xx` (Bán lẻ & Hóa đơn), `520xx` (Lịch PT & Nhân sự), `530xx` (Hội viên & Check-in), `540xx` (`db/03_triggers.sql` opt-in guard triggers).
   - `docker/init-db.sh` tự động gọi `EXEC dbo.usp_DongBoMaBanLe;` sau `data-gen/load.sql` để đồng bộ `seq_MaGD` / `seq_MaGoiDaMua`.
2. **Bộ 6 Index chốt (`I1`–`I6`) trong `db/04_indexes.sql`:** đã đo và kiểm chứng trên đầy đủ 4 cấu hình (`C1`–`C4`) và bộ bổ sung `D0`–`D2` (`bench/FL13_checkin_partition_benchmark.sql`, `bench/FL17_pt_qlns_index_benchmark.sql`, `bench/Source_KB5_KB6.sql`, `bench/banle/`).
   - **C1 (Baseline Unpartitioned):** `FitLifeHub` chỉ có `01_schema.sql`.
   - **C2 (Baseline Partitioned):** `FitLifeHubPartitioned` có `01_schema.sql` + `05_partition.sql`.
   - **C3 (Tuned Unpartitioned):** `FitLifeHub` + `04_indexes.sql`.
   - **C4 (Tuned Partitioned):** `FitLifeHubPartitioned` + `04_indexes.sql` (với `I2` aligned trên `ps_CheckIn_Thang`).
