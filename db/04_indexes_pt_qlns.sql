:r db/constants.sql
-- ============================================================================
-- FL-17: Nonclustered Index cho Phân hệ Lịch hẹn PT & Quản lý nhân sự
-- Người phụ trách: Thư
-- Đồng bộ với: db/04_indexes.sql — Index lõi I3.
-- Lưu ý: Đây là tập con riêng của phân hệ PT & QLNS, được giữ lại cho script
-- benchmark độc lập bench/run_FL17_benchmark.ps1. Đối với cấu hình Tuned hợp
-- nhất toàn hệ thống (I1–I6), sử dụng script chính db/04_indexes.sql.
--
-- Cách cài đặt (chạy bằng sqlcmd từ thư mục gốc repository sau db/01_schema.sql):
--   sqlcmd -S . -E -C -b -I -f 65001 -d FitLifeHub -i db/04_indexes_pt_qlns.sql
--   sqlcmd -S . -E -C -b -I -f 65001 -d FitLifeHubPartitioned -i db/04_indexes_pt_qlns.sql
--
-- Lý do chọn I3 (xem chi tiết tại docs/FL17-pt-qlns-index-report.md):
--   * Phục vụ trực tiếp 2 kịch bản lõi KB4.1 (tính hoa hồng PT theo tháng) và
--     KB4.3* (đối soát lịch sử công tác & chi nhánh buổi tập).
--   * Lọc bằng hằng literal TrangThai = N'$(PtCompleted)' khớp hoàn toàn với
--     mệnh đề WHERE trong usp_PT_TinhHoaHongThang và usp_PT_DoiSoatLichSuCongTac.
--   * Chuyển Clustered Index Scan (~160.061 dòng) sang Filtered Covering Index Seek
--     đúng 1 tháng (~10.000–13.000 dòng, 0 Key Lookup).
--   * Giữ write penalty tối thiểu:
--       - KB3.1 INSERT (Đã đặt)        : 0 ghi vào I3
--       - KB3.2 UPDATE -> Hủy          : 0 ghi vào I3
--       - PT-TVP3 UPDATE DanhGia       : 0 ghi vào I3 (không INCLUDE DanhGia)
--       - KB3.2 UPDATE -> Đã hoàn thành: chỉ chèn 1 dòng gọn vào I3
-- ============================================================================

SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;
GO

/* ----------------------------------------------------------------------------
   I3. LICH_HEN_PT — Completed PT sessions by date & trainer (KB4.1, KB4.3*)
   Filtered on literal N'$(PtCompleted)' to match KB4.1 / KB4.3* predicates.
   ---------------------------------------------------------------------------- */
IF NOT EXISTS (
    SELECT 1
    FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'dbo.LICH_HEN_PT')
      AND name = N'IX_LICH_HEN_PT_HoanThanh_NgayGioTap'
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_LICH_HEN_PT_HoanThanh_NgayGioTap
        ON dbo.LICH_HEN_PT (NgayGioTap, MaPT)
        INCLUDE (MaCN, MaGoiDaMua)
        WHERE TrangThai = N'$(PtCompleted)';
END;
GO

UPDATE STATISTICS dbo.LICH_HEN_PT;
GO
