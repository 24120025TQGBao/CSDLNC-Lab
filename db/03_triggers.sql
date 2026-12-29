:r db/constants.sql
-- ============================================================================
-- FitLife Hub — Guard Triggers (Cross-Table Integrity Enforcement)
-- Error code range: 54001–54099
-- Run with sqlcmd -b -I -f 65001 from the repository root after db/01_schema.sql.
-- Design rationale (docs/trigger-design.md):
--   * Guard triggers enforce cross-table invariants that CHECK/FK cannot express
--     on low-write tables without breaking the shared lock order or adding
--     overhead to hot tables (CHECK_IN).
--   * Denormalized summary tables (TH_DOANH_THU_NGAY, TH_CHI_TIEU_NGAY, HOI_VIEN)
--     remain updated atomically inside Stored Procedures (KB7/KB8/KB9).
-- ============================================================================
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;
GO

/* ----------------------------------------------------------------------------
   1. TRG_CHI_TIET_HOA_DON_ChanSuaSauChot (RB15, RB17, RB18)
      Chặn thêm, sửa hoặc xóa dòng chi tiết của hóa đơn đã thanh toán hoặc đã hủy.
      Tương thích KB7: KB7 cập nhật GiamGiaDong khi HOA_DON vẫn ở 'Chờ thanh toán'
      rồi mới đổi sang 'Đã thanh toán' ở bước cuối.
   ---------------------------------------------------------------------------- */
CREATE OR ALTER TRIGGER dbo.TRG_CHI_TIET_HOA_DON_ChanSuaSauChot
ON dbo.CHI_TIET_HOA_DON
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted)
        RETURN;

    IF EXISTS (
        SELECT 1
        FROM (
            SELECT MaHD FROM inserted
            UNION
            SELECT MaHD FROM deleted
        ) AS affected
        INNER JOIN dbo.HOA_DON AS h
            ON h.MaHD = affected.MaHD
        WHERE h.TrangThai <> N'$(InvoicePending)'
    )
    BEGIN
        THROW 54001, N'Không được thêm, sửa hoặc xóa dòng chi tiết của hóa đơn đã thanh toán hoặc đã hủy.', 1;
    END;
END;
GO

/* ----------------------------------------------------------------------------
   2. TRG_CHI_NHANH_KiemTraQuanLy (RB20)
      Khi gán MaNVQuanLy IS NOT NULL, bắt buộc nhân viên đó đang làm việc,
      có chức vụ 'Quản lý chi nhánh' và ChiNhanhHienTai = MaCN.
   ---------------------------------------------------------------------------- */
CREATE OR ALTER TRIGGER dbo.TRG_CHI_NHANH_KiemTraQuanLy
ON dbo.CHI_NHANH
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT UPDATE(MaNVQuanLy)
        RETURN;

    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        LEFT JOIN dbo.NHAN_VIEN AS nv
            ON nv.MaNV = i.MaNVQuanLy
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
GO

/* ----------------------------------------------------------------------------
   3. TRG_LICH_SU_CONG_TAC_ChongChongKhoang (RB23)
      Chặn chồng lấn khoảng thời gian nửa mở [TuLuc, DenLuc) của cùng một MaNV,
      bổ sung cho UX_LICH_SU_CONG_TAC_DotMo (vốn chỉ chặn 2 đợt đang mở).
   ---------------------------------------------------------------------------- */
CREATE OR ALTER TRIGGER dbo.TRG_LICH_SU_CONG_TAC_ChongChongKhoang
ON dbo.LICH_SU_CONG_TAC
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM inserted)
        RETURN;

    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        INNER JOIN dbo.LICH_SU_CONG_TAC AS cur
            ON cur.MaNV = i.MaNV
           AND cur.MaDot <> i.MaDot
           AND i.TuLuc < COALESCE(cur.DenLuc, CAST('9999-12-31T23:59:59' AS DATETIME2(0)))
           AND cur.TuLuc < COALESCE(i.DenLuc, CAST('9999-12-31T23:59:59' AS DATETIME2(0)))
    )
    BEGIN
        THROW 54003, N'Khoảng thời gian công tác [TuLuc, DenLuc) bị chồng lấn với đợt công tác khác của nhân viên.', 1;
    END;
END;
GO
