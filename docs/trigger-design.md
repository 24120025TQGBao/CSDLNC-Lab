# Thiết kế Trigger & Tài liệu Thảo luận — FitLife Hub

Tài liệu này phân tích phạm vi nên và **không nên** sử dụng Trigger trong giai đoạn 2 (`db/03_triggers.sql`), giúp nhóm chốt phương án an toàn khi tích hợp với các Stored Procedures (`KB1`–`KB9`) và chuẩn bị câu trả lời vấn đáp GĐ2.

Tham chiếu: [docs/schema.md](schema.md), [docs/demo-contract.md](demo-contract.md), [docs/index-design.md](index-design.md), [db/01_schema.sql](../db/01_schema.sql).

---

## 1. Nguyên tắc chung

> **Chỉ dùng Trigger để bảo vệ ràng buộc toàn vẹn liên bảng (*cross-table invariants*) trên bảng ít ghi — KHÔNG dùng Trigger để tự động cập nhật bảng tổng hợp / cột hạ chuẩn hay luồng nghiệp vụ nóng.**

Lý do:
- `CHECK` constraint trong SQL Server chỉ kiểm tra được **trên cùng 1 dòng của 1 bảng**.
- Các quy tắc liên bảng không thể biểu diễn bằng `FK` + `CHECK` (ví dụ: không sửa chi tiết khi hóa đơn cha đã chốt, chống chồng lấn khoảng thời gian công tác đã đóng, kiểm tra chức vụ của quản lý chi nhánh) là nơi Trigger phát huy đúng giá trị mà không gây hại hiệu năng.

---

## 2. Vì sao KHÔNG dùng Trigger cho Bảng tổng hợp / Hạ chuẩn?

Không gắn trigger trên `HOA_DON`, `CHI_TIET_HOA_DON`, `GOI_DA_MUA`, hay `CHECK_IN` để tự động cập nhật `TH_DOANH_THU_NGAY`, `TH_CHI_TIEU_NGAY`, `HOI_VIEN` (`DiemHienCo`, `ChiTieu12Thang`, `HangHoiVien`) hoặc `TON_KHO`:

1. **Phá vỡ thứ tự khóa chống deadlock ([docs/demo-contract.md](demo-contract.md)):**
   - KB7 và KB8 khóa tường minh theo thứ tự `HOA_DON → HOI_VIEN → TON_KHO → GOI_DA_MUA → ... → TH_CHI_TIEU_NGAY → TH_DOANH_THU_NGAY`.
   - Nếu trigger tự kích hoạt giữa chừng khi `UPDATE HOA_DON` / `CHI_TIET_HOA_DON` rồi xin khóa sang bảng tổng hợp hoặc `HOI_VIEN` ngoài thứ tự đã định → dễ phát sinh **deadlock** khi chạy kiểm thử đồng thời (`FL-10`, `FL-11`).
2. **Trùng lặp logic với Stored Procedures:**
   - `usp_ThanhToanHoaDon` (KB7), `usp_HuyHoaDonDaThanhToan` (KB8), `usp_XetHangHangDem` (KB9) đã cập nhật toàn bộ bảng tổng hợp và cột cache nguyên tử trong cùng 1 transaction ACID.
3. **Làm nhiễu đo hiệu năng & gây overhead trên bảng nóng:**
   - `CHECK_IN` có 6,42 triệu dòng (~20.000 lượt ghi/ngày) với mục tiêu `< 50 ms`; mọi trigger trên bảng này đều cộng thêm chi phí ẩn vào mỗi giao dịch và làm Execution Plan khó phân tích hơn.
4. **Hành vi `BULK INSERT`:**
   - Mặc định SQL Server bỏ qua trigger khi `BULK INSERT` (trừ khi bật `FIRE_TRIGGERS`), nên dữ liệu nạp benchmark vốn đã được `data-gen/verify.sql` đối soát tổng thể.

> **Điểm nhấn vấn đáp GĐ2:** Nếu giảng viên hỏi *"Tại sao không dùng Trigger để đồng bộ `TH_DOANH_THU_NGAY` / `HOI_VIEN`?"*, nhóm trả lời rõ 3 lý do: **(1) kiểm soát thứ tự khóa tường minh chống deadlock**, **(2) gom nghiệp vụ nguyên tử trong SP (kèm `sp_getapplock` với KB9)**, và **(3) minh bạch chi phí IO/Time khi đo benchmark**.

---

## 3. Ba Guard Trigger đề xuất cho `db/03_triggers.sql`

Cả 3 trigger dưới đây đều là **validation/guard trigger** (không ghi chéo sang bảng khác), chạy trên bảng nhỏ hoặc ít ghi, **0 xung đột** với `KB1`–`KB9` và `data-gen/load.sql`:

| STT | Tên Trigger đề xuất | Bảng & Sự kiện | Quy tắc bảo vệ | Chi phí & Tương thích SP |
|---:|---|---|---|---|
| **1** | `TRG_CHI_TIET_HOA_DON_ChanSuaSauChot` | `CHI_TIET_HOA_DON` (`AFTER INSERT, UPDATE, DELETE`) | Chặn thêm/sửa/xóa dòng hóa đơn nếu `HOA_DON` cha đã ở trạng thái `Đã thanh toán` hoặc `Đã hủy` (bảo vệ tính bất biến của chứng từ đã chốt). | **Khớp 100% với KB7/KB8:** KB7 cập nhật `GiamGiaDong` ở bước 4 khi `HOA_DON` vẫn đang `Chờ thanh toán`, rồi mới đổi sang `Đã thanh toán` ở bước 9; KB8 chỉ đọc `CHI_TIET_HOA_DON`. |
| **2** | `TRG_CHI_NHANH_KiemTraQuanLy` | `CHI_NHANH` (`AFTER INSERT, UPDATE`) | Khi gán `MaNVQuanLy IS NOT NULL`, bắt buộc nhân viên đó đang làm việc (`Đang làm`), có chức vụ `Quản lý chi nhánh` và `ChiNhanhHienTai = MaCN` (**BR 64**). | Bảng chỉ có **12 dòng** → 0 overhead. Khớp KB4.2 (điều chuyển quản lý sẽ set `MaNVQuanLy = NULL`). |
| **3** | `TRG_LICH_SU_CONG_TAC_ChongChongKhoang` | `LICH_SU_CONG_TAC` (`AFTER INSERT, UPDATE`) | Chặn chồng lấn khoảng thời gian `[TuLuc, DenLuc)` của cùng 1 `MaNV` (**BR 63**), bổ sung cho `UX_LICH_SU_CONG_TAC_DotMo` (vốn chỉ chặn được 2 đợt đang mở `DenLuc IS NULL`). | Bảng chỉ có **148 dòng** → 0 overhead. Khớp KB4.2 (`usp_NhanVien_DieuChuyenChiNhanh` đóng đợt cũ `DenLuc = @MocChuyen` trước khi mở đợt mới `TuLuc = @MocChuyen`). |

---

## 4. Phác thảo logic SQL (để nhóm review trước khi tạo `db/03_triggers.sql`)

### 4.1. `TRG_CHI_TIET_HOA_DON_ChanSuaSauChot`
```sql
CREATE OR ALTER TRIGGER dbo.TRG_CHI_TIET_HOA_DON_ChanSuaSauChot
ON dbo.CHI_TIET_HOA_DON
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM (
            SELECT MaHD FROM inserted
            UNION
            SELECT MaHD FROM deleted
        ) AS affected
        JOIN dbo.HOA_DON AS h ON h.MaHD = affected.MaHD
        WHERE h.TrangThai <> N'$(InvoicePending)'
    )
    BEGIN
        THROW 54001, N'Không được thêm, sửa hoặc xóa dòng chi tiết của hóa đơn đã thanh toán hoặc đã hủy.', 1;
    END;
END;
```

### 4.2. `TRG_CHI_NHANH_KiemTraQuanLy`
```sql
CREATE OR ALTER TRIGGER dbo.TRG_CHI_NHANH_KiemTraQuanLy
ON dbo.CHI_NHANH
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT UPDATE(MaNVQuanLy) RETURN;

    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        LEFT JOIN dbo.NHAN_VIEN AS nv ON nv.MaNV = i.MaNVQuanLy
        WHERE i.MaNVQuanLy IS NOT NULL
          AND (
              nv.MaNV IS NULL
              OR nv.ChucVu <> N'$(RoleManager)'
              OR nv.TrangThaiLamViec <> N'$(EmployeeWorking)'
              OR nv.ChiNhanhHienTai <> i.MaCN
          )
    )
    BEGIN
        THROW 54002, N'Quản lý chi nhánh phải là nhân viên chức vụ Quản lý chi nhánh đang làm việc tại chính chi nhánh đó.', 1;
    END;
END;
```

### 4.3. `TRG_LICH_SU_CONG_TAC_ChongChongKhoang`
```sql
CREATE OR ALTER TRIGGER dbo.TRG_LICH_SU_CONG_TAC_ChongChongKhoang
ON dbo.LICH_SU_CONG_TAC
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        JOIN dbo.LICH_SU_CONG_TAC AS cur
          ON cur.MaNV = i.MaNV
         AND cur.MaDot <> i.MaDot
         AND i.TuLuc < COALESCE(cur.DenLuc, '9999-12-31T23:59:59')
         AND cur.TuLuc < COALESCE(i.DenLuc, '9999-12-31T23:59:59')
    )
    BEGIN
        THROW 54003, N'Khoảng thời gian công tác [TuLuc, DenLuc) bị chồng lấn với đợt công tác khác của nhân viên.', 1;
    END;
END;
```

---

## 5. Điểm cần chốt trong buổi họp nhóm

1. Xác nhận **không** dùng trigger cho bảng tổng hợp / hạ chuẩn (giữ nguyên trong SP).
2. Chốt có đưa `db/03_triggers.sql` (3 guard trigger trên, dải mã lỗi `54001–54099`) vào `docker/init-db.sh` hay không.
3. Kiểm tra lại một lần với `tests/banle/test_FL03_thanh_toan.sql`, `test_FL04_huy_hoa_don.sql` và kịch bản KB4.2 sau khi bật trigger để chắc chắn 100% không cản trở bất kỳ test case nào.
