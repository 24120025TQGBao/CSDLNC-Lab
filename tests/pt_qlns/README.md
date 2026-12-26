# Bộ kiểm thử đồng thời & Fixture Demo — Phân hệ Lịch hẹn PT & Quản lý nhân sự (FL-09, FL-10, FL-14)

Thư mục này chứa toàn bộ script fixture tái lập và kiểm thử đồng thời cho Mốc 2 của phân hệ **Lịch hẹn PT & Quản lý nhân sự** (Thư phụ trách; phối hợp với Dung ở FL-10).

## 1. Quy ước cô lập dữ liệu (không đụng bộ `smoke` / `benchmark`)

Toàn bộ dữ liệu mẫu được tạo và dọn sạch bởi `fixture_pt_qlns_reset.sql` (bắt buộc truyền `-v Action="RESET"` hoặc `-v Action="CLEANUP"` khi chạy `sqlcmd`) sử dụng dải mã riêng (`CN91`/`CN92`, `NV89xxx`, `HV89xxxxxx`, `PT_FX`, `HD89xxxxxx`, `GM89xxxxxx`, `LH89xxxxxx`, `CT89xxxx`, `GD89xxxxxx`) nên:
- Chạy được trên cả DB trống (chỉ mới nạp `01_schema.sql` + procs) lẫn DB đã nạp `smoke` hoặc `benchmark`.
- Không sửa/xóa bất kỳ dòng nào của bộ seed dùng chung.
- Có thể reset lặp lại nhiều lần hoặc dọn sạch hoàn toàn bằng `-v Action="CLEANUP"`.

### Bảng dòng khởi đầu chuẩn (`fixture_pt_qlns_reset.sql -v Action="RESET"`)

| Bảng | Khóa / Mã | Giá trị khởi đầu chính | Mục đích kiểm thử |
|---|---|---|---|
| `GOI_DICH_VU` | `PT_FX` | `MaDV='PT'`, `ThoiHanThang=6`, `SoBuoi=10`, `GiaTien=10,000,000` | Hoa hồng mỗi buổi = `30% × 10M / 10 = 300,000.00` |
| `CHI_NHANH` | `CN91`, `CN92` | Mở `06:00–22:00`, `Đang hoạt động`, `CN91.MaNVQuanLy = 'NV89003'` | Chi nhánh nguồn/đích điều chuyển & dịch vụ PT |
| `NHAN_VIEN` + `LICH_SU_CONG_TAC` | `NV89001` (`CT890001`) | `HLV`, `CN91`, `LuongCoBan=10,000,000`, `TuLuc=2026-10-01` | FL-09 (tranh PT), FL-14 (chuyển `CN91→CN92` lúc `2026-11-15 12:00`) |
| `NHAN_VIEN` + `LICH_SU_CONG_TAC` | `NV89002` (`CT890002`) | `HLV`, `CN91`, `LuongCoBan=10,000,000`, `TuLuc=2026-10-01` | FL-09 (HV đặt 2 PT), FL-10, FL-14 (nhận chuyển giao `LH89000003`) |
| `NHAN_VIEN` + `LICH_SU_CONG_TAC` | `NV89003` (`CT890003`) | `Quản lý chi nhánh`, `CN91`, `LuongCoBan=15,000,000` | FL-10 (chạy KB8 hủy hóa đơn), FL-14 (chuyển CN gỡ `MaNVQuanLy`) |
| `NHAN_VIEN` + `LICH_SU_CONG_TAC` | `NV89004` (`CT890004`) | `HLV`, `CN92`, `LuongCoBan=9,000,000`, **0 buổi dạy** | FL-14 (KB4.1 `LEFT JOIN` giữ HLV 0 buổi) |
| `NHAN_VIEN` + `LICH_SU_CONG_TAC` | `NV89005` (`CT890005`) | `Lễ tân`, `CN91`, `LuongCoBan=8,000,000` | FL-14 (BR 66: đổi chức vụ vẫn nhận hoa hồng buổi đã dạy) |
| `HOI_VIEN` | `HV89000001`, `HV89000002` | `Đang hoạt động`, `Gold`, `DiemHienCo=300`, `ChiTieu12Thang=30,000,000` | 2 hội viên cạnh tranh & đối soát điểm/chi tiêu |
| `HOA_DON` / `GOI_DA_MUA` | `HD89000001` / `GM89000001` | `HV1`, `CN91`, TT `2026-11-01`, `Đang hiệu lực`, `SoBuoiConLai=7` | FL-09 Case A/B + FL-14 |
| `HOA_DON` / `GOI_DA_MUA` | `HD89000002` / `GM89000002` | `HV1`, `CN91`, TT `2026-12-09`, `Chưa kích hoạt`, `SoBuoiConLai=10` | FL-09 Case B (gói 2 của HV1) + FL-14 (kích hoạt lần đầu & ca biên hủy) |
| `HOA_DON` / `GOI_DA_MUA` | `HD89000003` / `GM89000003` | `HV2`, `CN91`, TT `2026-12-09`, `Chưa kích hoạt`, `SoBuoiConLai=10` | FL-09 Case A (HV2 tranh PT với HV1) |
| `HOA_DON` / `GOI_DA_MUA` | `HD89000004` / `GM89000004` | `HV1`, `CN91`, TT `2026-12-10` (trong 7 ngày), `SoBuoiConLai=9` | **FL-10 Order 1** (`LH89000004` hoàn thành chặn hủy hóa đơn) |
| `HOA_DON` / `GOI_DA_MUA` | `HD89000005` / `GM89000005` | `HV2`, `CN91`, TT `2026-12-10` (trong 7 ngày), `SoBuoiConLai=9` | **FL-10 Order 2** (hủy hóa đơn chặn KB3.2 hoàn buổi lần 2) |
| `HOA_DON` / `GOI_DA_MUA` | `HD89000006` / `GM89000006` | `HV2`, `CN92`, TT `2026-11-10`, `Chưa kích hoạt`, `SoBuoiConLai=10` | **FL-14** (NV89001 dạy tại `CN92` sau khi chuyển chi nhánh) |
| `LICH_HEN_PT` | `LH89000001..05` | `LH1`: NV1@CN91 `10/11` (Hoàn thành); `LH2`: NV5@CN91 `12/11` (Hoàn thành); `LH3`: NV1@CN91 `16/11` (Đã đặt); `LH4`: NV2@CN91 `12/12 08:00` (Đã đặt); `LH5`: NV2@CN91 `15/12 10:00` (Đã đặt) | Phủ đủ điều chuyển, hoa hồng và đua khóa KB3.2 vs KB8 |

---

## 2. Cơ chế đồng bộ 2 phiên đồng thời (FL-09 & FL-10)

Tất cả các kịch bản 2 phiên (`race_FL09_*`, `race_FL10_*`) **không dựa vào thời gian chờ cố định (`Start-Sleep`)** mà đồng bộ xác định bằng `sys.sp_getapplock` + `APPLOCK_TEST`:
1. Phiên 1 chạy xong bước lấy khóa nghiệp vụ, bật `sp_getapplock` (`Exclusive`, `Transaction`) rồi giữ giao dịch 4 giây trước khi `COMMIT`.
2. Phiên 2 chờ bằng vòng lặp `APPLOCK_TEST(...) = 1` cho đến đúng thời điểm Phiên 1 đã giữ xong khóa rồi mới gửi yêu cầu tranh chấp → loại bỏ hoàn toàn rủi ro đảo thứ tự trên máy chậm.

---

## 3. Danh sách kịch bản, bước chạy & kết quả kỳ vọng

### FL-09 — Chứng minh 2 cơ chế chống đặt trùng PT dưới tải đồng thời
- **Hai tầng bảo vệ được chứng minh đầy đủ:**
  - *Tầng thủ tục (`usp_LichHenPT_DatLich` — Case A & Case B):* Khóa theo thứ tự `NHAN_VIEN → HOI_VIEN → GOI_DA_MUA → LICH_HEN_PT` nên phiên thua chờ khóa rồi bị chặn ở bước `EXISTS` với mã lỗi nghiệp vụ `52023` (trùng HLV) hoặc `52024` (trùng hội viên), số buổi gói thua giữ nguyên.
  - *Tầng lưu trữ (Filtered Unique Index — Case C, 3 phiên đồng thời):* Phiên 1 giữ giao dịch chưa commit cho 2 dòng `Đã đặt` (`LH89000018`, `LH89000019`); Phiên 2 và Phiên 3 chạy **song song cùng lúc** đụng đồng thời `UX_LICH_HEN_PT_CaHLV` và `UX_LICH_HEN_PT_CaHoiVien` → cả 2 phiên đều chờ khóa ~4s và nhận **lỗi `2601`**.
- **Các file:** `race_FL09_caseA_phien1.sql`, `race_FL09_caseA_phien2.sql`, `race_FL09_caseB_phien1.sql`, `race_FL09_caseB_phien2.sql`, `race_FL09_caseC_index_phien1.sql`, `race_FL09_caseC_index_phien2_PT.sql`, `race_FL09_caseC_index_phien3_HV.sql`, `race_FL09_verify.sql`, `run_FL09_race.ps1`.
- **Bước chạy & kỳ vọng:**
  1. **Case A (qua SP — 2 HV tranh 1 HLV/giờ):** Phiên 1 (`HV89000001` / `GM89000001`) đặt `NV89001` lúc `2026-12-18 18:00`; Phiên 2 (`HV89000002` / `GM89000003`) chờ khóa rồi bị từ chối (`52023`), `GM89000003.SoBuoiConLai` giữ nguyên `10`.
  2. **Case B (qua SP — 1 HV dùng 2 gói đặt 2 HLV cùng giờ):** Phiên 1 (`HV89000001` / `GM89000001`) đặt `NV89001` lúc `2026-12-18 19:00`; Phiên 2 (`HV89000001` / `GM89000002`) đặt `NV89002` cùng `19:00` → chờ khóa `HOI_VIEN` (0 deadlock), bị từ chối (`52024`), `GM89000002.SoBuoiConLai` giữ nguyên `10`.
  3. **Case C (`INSERT` đồng thời 3 phiên trực tiếp):** Phiên 2 (đua `UX_LICH_HEN_PT_CaHLV`: `NV89001`, `2026-12-19 18:00`) và Phiên 3 (đua `UX_LICH_HEN_PT_CaHoiVien`: `HV89000002`, `2026-12-19 19:00`) chạy song song trong khi Phiên 1 đang giữ khóa 4s → cả hai đều chờ khóa ~4s và trả đúng **lỗi `2601`**.
  4. **Đặt lại sau khi hủy (`race_FL09_verify.sql`):** Hủy `LH89000011` hoàn 1 buổi cho `GM89000001` (`=6`) và `HV89000002` đặt lại đúng khung `2026-12-18 18:00` thành công (`GM89000003 = 9`).
- **Lệnh chạy tự động (từ thư mục gốc repo):**
  ```powershell
  .\tests\pt_qlns\run_FL09_race.ps1 -Server "." -Database "FitLifeHub"
  ```

### FL-10 — Đua đồng thời KB3.2 (hoàn thành/hủy lịch PT) với KB8 (hủy hóa đơn)
- **Điều kiện tiên quyết:**
  - Database đã nạp bộ Stored Procedures trên `master` bằng `db/02_procs.sql` (bao gồm cả `db/02_procs_pt_qlns.sql` của **FL-02** và `db/02_procs_banle.sql` của **FL-04** chứa `dbo.usp_HuyHoaDonDaThanhToan` và `dbo.usp_DongBoMaBanLe`).
  - Trên DB đã nạp bộ dữ liệu `smoke`/`benchmark`, cần đồng bộ `dbo.seq_MaGD` bằng `EXEC dbo.usp_DongBoMaBanLe;` để KB8 không trùng PK `GD00000001` (lỗi `2627`). Script `run_FL10_race.ps1` tự động chạy bước này trước khi nạp fixture.
- **Các file:** `race_FL10_order1_phien1_KB32.sql`, `race_FL10_order1_phien2_KB8.sql`, `race_FL10_order2_phien1_KB8.sql`, `race_FL10_order2_phien2_KB32.sql`, `race_FL10_verify.sql`, `run_FL10_race.ps1`.
- **Bước chạy & kỳ vọng:**
  1. **Order 1 (KB3.2 chạy trước → KB8 chạy sau trên `HD89000004` / `GM89000004` / `LH89000004`):**
     - Phiên 1 (KB3.2) khóa `GOI_DA_MUA` trước `LICH_HEN_PT`, chuyển `LH89000004` sang `Đã hoàn thành`, giữ khóa 4s rồi commit.
     - Phiên 2 (KB8) chờ khóa `GOI_DA_MUA` → **0 deadlock**, bị chặn với **lỗi `51026`**; `HD89000004` giữ `Đã thanh toán`, `GM89000004` giữ `Đang hiệu lực` (`9` buổi).
  2. **Order 2 (KB8 chạy trước → KB3.2 chạy sau trên `HD89000005` / `GM89000005` / `LH89000005`):**
     - Phiên 1 (KB8) khóa `HOA_DON → HOI_VIEN → GOI_DA_MUA`, hủy `LH89000005`, hoàn 1 buổi (`9→10`), đặt `GM89000005 = Đã hủy`, `HD89000005 = Đã hủy`, giữ khóa 4s rồi commit.
     - Phiên 2 (KB3.2) đọc `MaGoiDaMua` bằng RCSI rồi chờ khóa `GOI_DA_MUA` → **0 deadlock**, thấy gói `Đã hủy` nên bị chặn với **lỗi `52035`**, không hoàn buổi lần 2 (`SoBuoiConLai` vẫn = `10`).
  3. **Đối soát (`race_FL10_verify.sql`):** Khớp 100% `HOI_VIEN.DiemHienCo` vs `LICH_SU_DIEM`, `TH_CHI_TIEU_NGAY` vs hóa đơn đã thanh toán, `TH_DOANH_THU_NGAY` (ngày TT `2026-12-10` giữ `+20M`, ngày hủy `2026-12-12` ghi `-10M / -1 HD`) và `GOI_DA_MUA.SoBuoiConLai`.
- **Lệnh chạy tự động:**
  ```powershell
  .\tests\pt_qlns\run_FL10_race.ps1 -Server "." -Database "FitLifeHub"
  ```

### FL-14 — Bộ fixture Demo PT & Nhân sự có thể reset và chạy lặp lại
- **Các file:** `fixture_pt_qlns_reset.sql`, `test_FL14_pt_hr_fixtures.sql`, `run_FL14_repeatability.ps1`.
- **22 ca kiểm thử SQL (A1–A7, B1–B6, C1–C9) + Assert trực tiếp 2 tập kết quả thủ tục KB4.1 (`usp_PT_TinhHoaHongThang`):**
  - **A1–A7 (KB3.1):** Đầu giờ (`52002`), quá khứ (`52003`), ngoài giờ mở cửa (`52012`), sai `MaCNApDung` (`52018`), kích hoạt gói lần đầu (`GM89000002`), trùng HLV (`52023`), trùng hội viên qua 2 gói (`52024`).
  - **B1–B6 (KB3.2):** `@TrangThaiMoi` NULL/rỗng (`52031`), hoàn thành sớm (`52038`), hủy đúng mốc **`2h00m00s`** (hoàn buổi & giữ nguyên mốc kích hoạt/hết hạn), hủy lặp (`52037`), đặt lại & hủy tại **`1h59m59s`** (không hoàn buổi), hủy do `PT` sát giờ (vẫn hoàn buổi).
  - **C1–C9 (KB3.3\*, KB4.2, KB4.1, KB4.3\*):** Chặn điều chuyển `NV89001` do còn `LH89000003` (`52086`), chuyển giao sang `NV89002` không trừ thêm buổi, điều chuyển `CN91→CN92` lúc `2026-11-15 12:00`, chặn đặt lại tại `CN91` (`52022`), chặn chồng khoảng quá khứ (`52087`), dạy & hoàn thành 1 buổi tại `CN92`, đối soát KB4.3\* ra **0 sai lệch**, kiểm chứng dữ liệu nguồn hoa hồng tháng 11, và điều chuyển quản lý `NV89003` tự động gỡ `CN91.MaNVQuanLy = NULL`.
  - **Assert trực tiếp đầu ra 2 tầng của `dbo.usp_PT_TinhHoaHongThang(2026, 11)` trong `run_FL14_repeatability.ps1`:**
    - Tầng 1: `NV89001@CN91` (`1` buổi, `300,000`), `NV89001@CN92` (`1` buổi, `300,000`), `NV89005@CN91` (`1` buổi, `300,000`), `NV89004` (`0` dòng).
    - Tầng 2: `NV89001` (`2` buổi, `600,000`, tổng `10,600,000` không cộng lặp lương CB); `NV89004` (`0` buổi, `0`, tổng `9,000,000`); `NV89005` (`1` buổi, `300,000`, tổng `8,300,000`).
- **Lệnh chạy 2 lần liên tiếp từ reset (throw lỗi ngay nếu lần #1 và lần #2 khác nhau):**
  ```powershell
  .\tests\pt_qlns\run_FL14_repeatability.ps1 -Server "." -Database "FitLifeHub"
  ```
- **Dọn sạch dữ liệu fixture khỏi DB sau khi demo xong:**
  ```powershell
  sqlcmd -S . -E -C -b -I -f 65001 -d FitLifeHub -v Action="CLEANUP" -i tests/pt_qlns/fixture_pt_qlns_reset.sql
  ```
