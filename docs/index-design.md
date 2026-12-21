# Thiết kế Chỉ mục (Indexes) & Tài liệu Họp chốt Mốc 2 — FitLife Hub

Tài liệu này tổng hợp phân tích truy vấn từ toàn bộ các Stored Procedures ở Mốc 1 (`FL-01`–`FL-07`), đề xuất tập chỉ mục cho cấu hình **Tuned** (`db/04_indexes.sql`), đánh giá đánh đổi (*write penalty*, *aligned vs. non-aligned*, *parameter sniffing* với filtered index), và kịch bản đo kiểm cho buổi họp chốt index & thực hiện Mốc 2 (`FL-08`–`FL-15`).

Tham chiếu: [docs/schema.md](schema.md), [docs/demo-contract.md](demo-contract.md), [docs/data-generation.md](data-generation.md), [db/01_schema.sql](../db/01_schema.sql), [db/05_partition.sql](../db/05_partition.sql).

---

## 1. Quy mô dữ liệu Benchmark (`seed = 262701`, 80.000 hội viên, 12 chi nhánh)

Chỉ mục hiệu năng tập trung vào **8 bảng lớn (`>= 70.000` dòng)**; các bảng danh mục nhỏ (5–148 dòng) nằm gọn trong 1–3 trang 8 KB nên không cần thêm nonclustered index.

| Bảng | Số dòng Benchmark | Clustered Index hiện tại (Baseline) | Ghi chú truy cập |
|---|---:|---|---|
| `CHECK_IN` | 6.423.103 | `CX_CHECK_IN_ThoiGianVao (ThoiGianVao, MaCheckIn)` (16B cố định) | Ghi nặng (~20k lượt/ngày), phân vùng tháng trên `FitLifeHubPartitioned` |
| `CHI_TIET_HOA_DON` | 226.690 | `PK_CHI_TIET_HOA_DON (MaHD, MaDong)` | Chủ yếu seek theo `MaHD` từ `HOA_DON` |
| `LICH_SU_DIEM` | 174.086 | `PK_LICH_SU_DIEM (MaGD)` | Có `UQ (MaYeuCau)`, **chưa có index theo `MaHD` / `MaHV`** |
| `HOA_DON` | 163.872 | `PK_HOA_DON (MaHD)` | **Chưa có index theo `MaHV`, `NgayThanhToan`, `NgayHuy`** |
| `LICH_HEN_PT` | 160.061 | `PK_LICH_HEN_PT (MaLichHen)` | Có 2 filtered unique theo `Đã đặt`, **chưa có index cho `Đã hoàn thành` / `MaGoiDaMua`** |
| `TH_CHI_TIEU_NGAY` | 159.964 | `PK_TH_CHI_TIEU_NGAY (MaHV, Ngay)` | Đã tối ưu sẵn cho KB9 (streaming aggregate theo `MaHV`) |
| `GOI_DA_MUA` | 141.369 | `PK_GOI_DA_MUA (MaGoiDaMua)` | Có `UQ (MaHD, MaDong)` (không covering), chưa có index `MaCNApDung` |
| `HOI_VIEN` | 80.000 | `PK_HOI_VIEN (MaHV)` | Có `UX_HOI_VIEN_CCCD`, **chưa có index theo `SDT`** |

---

## 2. Hiện trạng chỉ mục Baseline (đã có trong `db/01_schema.sql`)

5 filtered unique index bắt buộc có mặt ở **cả Baseline và Tuned** để bảo vệ toàn vẹn nghiệp vụ (không được xóa khi đo Baseline):

1. `UX_HOI_VIEN_CCCD` trên `HOI_VIEN (CCCD) WHERE CCCD IS NOT NULL` (BR 72)
2. `UX_LICH_SU_CONG_TAC_DotMo` trên `LICH_SU_CONG_TAC (MaNV) WHERE DenLuc IS NULL` (BR 63)
3. `UX_CHECK_IN_LuotMo` trên `CHECK_IN (MaHV) WHERE ThoiGianRa IS NULL ON [PRIMARY]` (BR 48 — toàn cục, không phân vùng)
4. `UX_LICH_HEN_PT_CaHLV` trên `LICH_HEN_PT (MaPT, NgayGioTap) WHERE TrangThai = N'Đã đặt'` (BR 54)
5. `UX_LICH_HEN_PT_CaHoiVien` trên `LICH_HEN_PT (MaHV, NgayGioTap) WHERE TrangThai = N'Đã đặt'` (BR 54)

---

## 3. Ma trận Đề xuất Chỉ mục Hiệu năng (`db/04_indexes.sql`)

| Mã | Tên Index | Bảng | Định nghĩa khóa & INCLUDE / WHERE | Kịch bản hưởng lợi | Vấn đề ở Baseline -> Kỳ vọng ở Tuned | Ưu tiên |
|---|---|---|---|---|---|---|
| **I1** | `IX_HOA_DON_MaHV_TrangThai` | `HOA_DON` (164k) | `(MaHV, TrangThai)` `INCLUDE (NgayThanhToan, NgayHuy, TongTien, GiamGia)` | **KB1** (Check-in `<50ms`), **KB9** (đối chứng hóa đơn), tra cứu lịch sử HV | Quét toàn bộ 164k dòng `HOA_DON` mỗi lần hội viên quẹt thẻ -> Index Seek ~3 trang đọc | **P0 (Bắt buộc)** |
| **I2** | `IX_GOI_DA_MUA_MaHD_Cover` | `GOI_DA_MUA` (141k) | `(MaHD)` `INCLUDE (MaGoi, MaCNApDung, TrangThai, NgayKichHoat, NgayHetHan, SoBuoiConLai)` | **KB1** (chọn gói ưu tiên BR 85), **KB8** (kiểm tra & hủy gói của hóa đơn) | Seek `UQ_GOI_DA_MUA_DongNguon` rồi Key Lookup -> Covering Index Seek (0 Key Lookup) | **P1 (Đo kiểm để chốt)** |
| **I3** | `IX_CHECK_IN_MaCN_ThoiGianVao` | `CHECK_IN` (6.42M) | `(MaCN, ThoiGianVao)` `INCLUDE (ThoiGianRa, MaHV)` *(aligned `ON ps_CheckIn_Thang(ThoiGianVao)` ở DB phân vùng)* | **KB5** (Lấp đầy theo giờ — FL-05), **FL-13** (so sánh phân vùng vs không phân vùng) | Quét `CX_CHECK_IN_ThoiGianVao` của cả 12 chi nhánh (tối đa 6.42M dòng) -> Covering Seek đúng 1 chi nhánh | **P0 (Bắt buộc)** |
| **I4** | `IX_HOA_DON_NgayThanhToan_MaCN` | `HOA_DON` (164k) | `(NgayThanhToan, MaCN)` `INCLUDE (MaHV, TongTien, GiamGia, TrangThai)` | **KB6** nhánh `+1` (đối chứng & đối soát doanh thu), **KB9** nguồn hóa đơn | Clustered Index Scan 164k dòng -> Index Seek đúng khoảng ngày thanh toán | **P0 (Bắt buộc)** |
| **I5** | `IX_HOA_DON_NgayHuy_MaCN` | `HOA_DON` (164k) | `(NgayHuy, MaCN)` `WHERE NgayHuy IS NOT NULL AND NgayThanhToan IS NOT NULL` | **KB6** nhánh `-1` (bút toán âm ngày hủy hóa đơn đã thanh toán) | Quét toàn bộ 164k dòng `HOA_DON` để tìm vài trăm hóa đơn hủy -> Filtered Seek siêu nhỏ (~vài trang) | **P0 (Bắt buộc)** |
| **I6** | `IX_LICH_HEN_PT_HoanThanh_NgayGioTap` | `LICH_HEN_PT` (160k) | `(NgayGioTap, MaPT)` `INCLUDE (MaCN, MaGoiDaMua)` `WHERE TrangThai = N'Đã hoàn thành'` | **KB4.1** (hoa hồng PT theo tháng), **KB4.3** (đối soát lịch sử công tác) | Clustered Index Scan 160k dòng -> Filtered Covering Seek đúng 1 tháng (~13k dòng) | **P0 (Bắt buộc)** |
| **I7** | `IX_CHECK_IN_MaGoiDaMua` | `CHECK_IN` (6.42M) | `(MaGoiDaMua)` *(non-aligned trên `[PRIMARY]` ở DB phân vùng)* | **KB8** (kiểm tra gói đã từng check-in chưa trước khi cho hủy hóa đơn) | Quét toàn bộ **6.42M dòng** `CHECK_IN` mỗi lần hủy hóa đơn -> Index Seek ~3–4 trang đọc | **P0 (Bắt buộc — cần bàn write penalty)** |
| **I8** | `IX_LICH_HEN_PT_MaGoiDaMua` | `LICH_HEN_PT` (160k) | `(MaGoiDaMua)` `INCLUDE (TrangThai, NgayGioTap, MaPT)` | **KB8** (kiểm tra buổi PT hoàn thành & hủy các lịch `Đã đặt` thuộc gói bị hủy) | Clustered Index Scan 160k dòng -> Covering Seek theo `MaGoiDaMua` | **P0 (Bắt buộc)** |
| **I9** | `IX_LICH_SU_DIEM_MaHD` | `LICH_SU_DIEM` (174k) | `(MaHD)` `INCLUDE (Loai, SoDiem)` | **KB7** (câu `SELECT` trả kết quả cuối `usp_ThanhToanHoaDon`), **KB8** (hoàn/thu hồi điểm) | Clustered Index Scan **174k dòng** ở MỖI giao dịch thanh toán KB7! -> Covering Seek ~3 trang | **P0 (Phát hiện mới khi review FL-03!)** |
| **I10** | `IX_HOI_VIEN_SDT` | `HOI_VIEN` (80k) | `(SDT)` `INCLUDE (HoTen, TrangThai, HangHoiVien, DiemHienCo)` | **HV-TVP1** (lễ tân tra cứu hội viên theo SĐT) | Clustered Index Scan 80k dòng -> Covering Seek ~3 trang | **P1 (Khuyến nghị)** |

---

## 4. Phân tích Đánh đổi & Câu hỏi Vấn đáp GĐ2 (Rất quan trọng!)

Mỗi lựa chọn thiết kế dưới đây cần trình bày rõ: **vì sao chọn**, **gây ra vấn đề gì**, và **cách nhóm xử lý**.

### 4.1. Filtered Index & Bẫy Parameter Sniffing (I1, I5, I6, I9)
- **Vì sao I5 và I6 dùng Filtered Index?**
  - `I5` (`WHERE NgayHuy IS NOT NULL AND NgayThanhToan IS NOT NULL`): tỷ lệ hóa đơn đã thanh toán rồi hủy rất thấp -> index nhỏ hơn hàng chục lần, gần như **0 write penalty** khi thanh toán hóa đơn bình thường (KB7). Trong `fn_FL06_NguonDoanhThuNgay`, mệnh đề `WHERE` viết tường minh `h.NgayThanhToan IS NOT NULL AND h.NgayHuy >= ...` nên optimizer khớp ngay điều kiện lọc.
  - `I6` (`WHERE TrangThai = N'Đã hoàn thành'`): `usp_PT_TinhHoaHongThang` và `usp_PT_DoiSoatLichSuCongTac` đều lọc bằng hằng literal `N'$(PtCompleted)'`, không dùng biến `@TrangThai`, nên SQL Server khớp được filtered index.
- **Vì sao I1 (`HOA_DON.MaHV`) và I9 (`LICH_SU_DIEM.MaHD`) KHÔNG nên dùng `WHERE ... IS NOT NULL`?**
  - Trong SQL Server, khi query dùng biến tham số (`WHERE h.MaHV = @MaHV` hoặc `WHERE d.MaHD = @MaHD`) mà không viết thêm `AND h.MaHV IS NOT NULL` (hoặc `OPTION (RECOMPILE)`), optimizer **không thể chứng minh lúc biên dịch** `@MaHV` khác `NULL` nên sẽ **bỏ qua filtered index**!
  - Chọn non-filtered index cho I1 và I9 đảm bảo kế hoạch thực thi ổn định 100% cho mọi SP có tham số; đánh đổi chỉ là một lượng rất nhỏ dòng `NULL` (hóa đơn khách vãng lai / bút toán điều chỉnh điểm).

### 4.2. Partitioning trên `CHECK_IN` (6.42M dòng): Aligned vs. Non-Aligned Index (`FL-13`)
- **Thiết kế:** `CHECK_IN` phân vùng theo tháng trên `ThoiGianVao` (`pf_CheckIn_Thang`, 15 phân vùng).
  - **Aligned (cùng `ps_CheckIn_Thang`):** `CX_CHECK_IN_ThoiGianVao (ThoiGianVao, MaCheckIn)` và `IX_CHECK_IN_MaCN_ThoiGianVao (MaCN, ThoiGianVao) INCLUDE (ThoiGianRa, MaHV)`.
  - **Non-aligned (toàn cục trên `[PRIMARY]`):** `PK_CHECK_IN (MaCheckIn)`, `UX_CHECK_IN_LuotMo (MaHV) WHERE ThoiGianRa IS NULL`, và `IX_CHECK_IN_MaGoiDaMua (MaGoiDaMua)`.
- **Vấn đề gây ra:**
  1. **Không dùng được `SWITCH PARTITION` trực tiếp** khi còn non-aligned index (phải `DROP`/`DISABLE` các non-aligned index trước khi archive phân vùng cũ, rồi tạo lại — cần nêu rõ trong báo cáo!).
  2. **KB1 / KB2 không có partition elimination theo ngày:** Điều kiện truy vấn là theo `MaHV` (`UX_CHECK_IN_LuotMo`), không chứa `ThoiGianVao`. Khi có lượt mở, Key Lookup đọc đúng 1 dòng qua định vị vật lý (partition ID + clustered key), không quét nhiều phân vùng nhưng cũng không nhờ phân vùng để nhanh hơn.
  3. **Bẫy Partition Elimination ở KB5 (`usp_BaoCao_LapDayTheoGio`):**
     - Truy vấn hiện tại lọc `WHERE ci.MaCN = @MaCN AND ci.ThoiGianVao <= @MocCuoi AND (ci.ThoiGianRa IS NULL OR ci.ThoiGianRa > @MocDau)`.
     - Vì **không có cận dưới `ThoiGianVao >= ...`** (để giữ các lượt vào từ ngày trước còn mở qua đêm), SQL Server chỉ loại bỏ được các phân vùng *sau* `@MocCuoi`, còn vẫn phải seek trên tất cả các phân vùng *từ tháng 12/2025 đến tháng báo cáo*!
     - **Điểm nhấn bàn bạc thứ 3:** Có nên giữ nguyên để minh họa trung thực trên Execution Plan (đọc `Actual Partition Count` thực tế ở `FL-13`), hay so sánh thêm bản tách 2 nhánh `UNION ALL` (nhánh 1: vào trong `@NgayBaoCao` -> loại bỏ chỉ còn **1 phân vùng**; nhánh 2: lượt mở từ trước `@NgayBaoCao` qua `ThoiGianRa IS NULL` / cửa sổ 1–2 ngày)?
- **Write Penalty trên `CHECK_IN`:**
  - `CHECK_IN` nhận ~20.000 `INSERT` + 20.000 `UPDATE (ThoiGianRa)` mỗi ngày.
  - Thêm `I3` (`IX_CHECK_IN_MaCN_ThoiGianVao`) và `I7` (`IX_CHECK_IN_MaGoiDaMua`):
    - Khi check-in (`INSERT`): cập nhật thêm 2 B-tree (cả hai đều gọn, khóa cố định 10B–14B).
    - Khi check-out (`UPDATE ThoiGianRa`): `ThoiGianRa` là cột `INCLUDE` trong `I3` (chỉ cập nhật tại chỗ ở trang lá, không đổi vị trí khóa) và không có trong `I7` (0 chi phí cập nhật ở `I7`).
    - Cả hai vẫn đảm bảo độ trễ KB1/KB2 dưới ngưỡng `< 50 ms` (sẽ xác minh thực tế bằng `STATISTICS TIME`).

### 4.3. Hạ chuẩn (Bảng tổng hợp `TH_DOANH_THU_NGAY`, `TH_CHI_TIEU_NGAY` & Cột cache `HOI_VIEN`)
- **Lợi ích:** KB6 đọc từ `TH_DOANH_THU_NGAY` (4.380 dòng) thay vì join `HOA_DON` (164k) + `CHI_TIET_HOA_DON` (227k); KB9 cộng dồn từ `TH_CHI_TIEU_NGAY` (160k dòng, đã sắp sẵn theo `MaHV`) thay vì quét lại hóa đơn gốc.
- **Vấn đề gây ra & Cách nhóm xử lý:**
  1. **Tranh chấp khóa dòng nóng (*hot-row contention*):** Mọi giao dịch KB7/KB8 cùng ngày tại 1 chi nhánh đều `UPDATE WITH (UPDLOCK, HOLDLOCK)` cùng 1 dòng `(Ngay, MaCN)` trên `TH_DOANH_THU_NGAY`.
     - *Xử lý:* Đặt bước cập nhật `TH_DOANH_THU_NGAY` ở **cuối cùng** trong thứ tự khóa chung (`docs/demo-contract.md`) để thời gian giữ khóa ngắn nhất có thể (~vài ms).
  2. **Nguy cơ lệch số liệu giữa bảng tổng hợp và hóa đơn gốc:**
     - *Xử lý:* Cập nhật đồng bộ trong cùng 1 transaction ACID với `HOA_DON`, kèm SP đối soát/sửa bảo vệ `usp_DoiSoat_DoanhThuNgay` (KB6) và job xét hạng đêm `KB9` giữ `sp_getapplock` exclusive `FitLife_XetHangHangDem`.

### 4.4. Các Giả thuyết Yếu (Loại bỏ có chủ đích)
- **Không đánh thêm index trên các bảng nhỏ:** `CHI_NHANH` (12), `DICH_VU` (5), `SAN_PHAM` (6), `GOI_DICH_VU` (8), `CONG_QUET` (48), `TON_KHO` (72), `NHAN_VIEN` (135), `LICH_SU_CONG_TAC` (148).
- **Không phân vùng `HOA_DON` và `LICH_HEN_PT`:** ~160k dòng (~15–25 MB) nằm gọn trong buffer pool; nonclustered index (I1, I4, I5, I6, I8) đã đưa số trang đọc về 3–50 trang mà không chịu rủi ro non-aligned index hay độ phức tạp vận hành.

---

## 5. Checklist cho buổi họp Thứ 3 (Chốt Index & Bắt đầu Mốc 2)

1. **Thống nhất tích hợp SP Mốc 1 lên `master`:**
   - **Tách file SP theo 4 phân hệ:** `db/02_procs_checkin.sql` (FL-01), `db/02_procs_pt_qlns.sql` (FL-02 + KB4), `db/02_procs_banle.sql` (FL-03 + bổ sung FL-04 KB8 & FL-12 KB9), và `db/proc_FL-05-06-07.sql` (FL-05/06/07); khi gộp có thể dùng một file tổng `db/02_procs.sql` gồm các dòng `:r` gọi 4 file phân hệ.
   - **Dải mã lỗi đã tách (không còn trùng):** `501xx` (`data-gen/verify.sql`), `505xx–507xx` (Chi nhánh & Báo cáo), `510xx` (Bán lẻ & Hóa đơn), `520xx` (Lịch PT & Nhân sự), `530xx` (Hội viên & Check-in — FL-01 đã cập nhật).
   - **Lưu ý quy ước `SEQUENCE` khi nạp seed & reset demo:** FL-01 (`SEQ_CHECK_IN`) và FL-02 (`SEQ_LICH_HEN_PT`) khởi tạo `START WITH 90000000` (cao hơn hẳn dữ liệu seed ~6.4M dòng nên chạy được ngay), trong khi FL-03 (`seq_MaGD`, `seq_MaGoiDaMua`) khởi tạo `START WITH 1` và yêu cầu chạy `EXEC dbo.usp_DongBoMaBanLe;` sau mỗi lần nạp `load.sql` để tránh lỗi trùng khóa chính (PK violation). Họp chốt: hoặc gọi tự động `usp_DongBoMaBanLe` trong `docker/init-db.sh` / kịch bản reset, hoặc thống nhất tất cả `SEQUENCE` bắt đầu từ `90,000,000`.
2. **Chốt danh sách Index `I1`–`I10` trong `db/04_indexes.sql`:**
   - Xác nhận giữ `I2` (`GOI_DA_MUA(MaHD)` covering) hay chỉ dùng `UQ_GOI_DA_MUA_DongNguon` (đo thực tế chênh lệch Key Lookup trong KB1).
   - Xác nhận phương án `I7` (`CHECK_IN(MaGoiDaMua)`) cho KB8 và đo write penalty trên KB1.
   - Quyết định có cần giữ nguyên KB5 hay thêm biến thể 2 nhánh `UNION ALL` cho `FL-13`.
3. **Quy trình đo 4 cấu hình cho báo cáo & FL-13:**
   - **C1 (Baseline Unpartitioned):** `FitLifeHub` chỉ có `01_schema.sql`.
   - **C2 (Baseline Partitioned):** `FitLifeHubPartitioned` có `01_schema.sql` + `05_partition.sql`.
   - **C3 (Tuned Unpartitioned):** `FitLifeHub` + `04_indexes.sql`.
   - **C4 (Tuned Partitioned):** `FitLifeHubPartitioned` + `04_indexes.sql` (với `I3` aligned trên `ps_CheckIn_Thang`).
   - Chạy [bench/index_benchmark_template.sql](../bench/index_benchmark_template.sql) trên bộ `benchmark` (6.42M `CHECK_IN`), lưu Actual Execution Plan (`.sqlplan`) + `STATISTICS IO/TIME` vào `bench/`.
