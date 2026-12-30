:r db/constants.sql
-- ============================================================================
-- FitLife Hub — User-Defined Functions (UDFs)
-- Run with sqlcmd -b -I -f 65001 from the repository root after db/01_schema.sql.
-- Note: Inline TVF dbo.fn_FL06_NguonDoanhThuNgay is also defined in
--       db/proc_FL-05-06-07.sql (used by KB6 report & reconciliation).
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
   1. Deterministic Scalar UDF (inlineable in SQL Server 2022):
      dbo.fn_TinhHangHoiVien(@ChiTieu12Thang)
      Quy đổi tổng chi tiêu 12 tháng sang hạng hội viên (RB05):
        - >= 50.000.000 VNĐ -> Platinum
        - >= 20.000.000 VNĐ -> Gold
        - <  20.000.000 VNĐ -> Silver
   ---------------------------------------------------------------------------- */
CREATE OR ALTER FUNCTION dbo.fn_TinhHangHoiVien
(
    @ChiTieu12Thang DECIMAL(12, 2)
)
RETURNS VARCHAR(8)
WITH SCHEMABINDING
AS
BEGIN
    RETURN (
        CASE
            WHEN COALESCE(@ChiTieu12Thang, 0) >= 50000000 THEN '$(TierPlatinum)'
            WHEN COALESCE(@ChiTieu12Thang, 0) >= 20000000 THEN '$(TierGold)'
            ELSE '$(TierSilver)'
        END
    );
END;
GO

/* ----------------------------------------------------------------------------
   2. Inline Table-Valued Function (zero scalar overhead, optimizer-inlined):
      dbo.fn_GoiHopLeVaoCong(@MaHV, @MaCN, @MaDV, @ThoiDiem)
      Trả về danh sách các gói đã mua hợp lệ để hội viên vào cổng dịch vụ @MaDV
      tại chi nhánh @MaCN tại mốc @ThoiDiem (RB08, RB09), kèm thứ tự ưu tiên:
        - UuTienLoai = 0 cho gói không giới hạn lượt, 1 cho vé Spa lẻ
        - UuTienHan  = 0 cho gói đã có hạn (đang hiệu lực), 1 cho gói chưa kích hoạt
          (tránh SQL Server xếp NULL trước khi ORDER BY NgayHetHan ASC).
   ---------------------------------------------------------------------------- */
CREATE OR ALTER FUNCTION dbo.fn_GoiHopLeVaoCong
(
    @MaHV     CHAR(10),
    @MaCN     CHAR(4),
    @MaDV     VARCHAR(10),
    @ThoiDiem DATETIME2(0)
)
RETURNS TABLE
AS
RETURN
(
    SELECT
        g.MaGoiDaMua,
        g.MaGoi,
        d.TenGoi,
        d.MaDV,
        d.ThoiHanThang,
        d.SoBuoi,
        g.MaCNApDung,
        g.NgayKichHoat,
        g.NgayHetHan,
        g.SoBuoiConLai,
        g.TrangThai,
        CASE WHEN d.SoBuoi IS NULL THEN 0 ELSE 1 END AS UuTienLoai,
        CASE WHEN g.NgayHetHan IS NULL THEN 1 ELSE 0 END AS UuTienHan
    FROM dbo.GOI_DA_MUA AS g
    INNER JOIN dbo.HOA_DON AS h
        ON h.MaHD = g.MaHD
    INNER JOIN dbo.GOI_DICH_VU AS d
        ON d.MaGoi = g.MaGoi
    WHERE h.MaHV = @MaHV
      AND h.TrangThai = N'$(InvoicePaid)'
      AND d.MaDV = @MaDV
      AND d.MaDV <> '$(ServicePt)'
      AND (g.MaCNApDung IS NULL OR g.MaCNApDung = @MaCN)
      AND (
            (d.SoBuoi IS NULL AND g.SoBuoiConLai IS NULL)
            OR (d.MaDV = '$(ServiceSpa)' AND d.SoBuoi IS NOT NULL AND g.SoBuoiConLai > 0)
          )
      AND (
            (g.TrangThai = N'$(PackageActive)' AND g.NgayKichHoat <= @ThoiDiem AND @ThoiDiem < g.NgayHetHan)
            OR (
                g.TrangThai = N'$(PackageInactive)'
                AND g.NgayKichHoat IS NULL
                AND (
                    (d.SoBuoi IS NULL AND g.NgayHetHan IS NULL)
                    OR (g.NgayHetHan IS NOT NULL AND @ThoiDiem < g.NgayHetHan)
                )
            )
          )
);
GO
