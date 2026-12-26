:r db/constants.sql
-- ============================================================================
-- FL-09 Case B — Phiên 1: HV89000001 dùng gói 1 (GM89000001) đặt HLV NV89001
-- lúc 2026-12-18 19:00:00, bật applock FL09_CASEB_HELD và giữ khóa 4 giây.
-- ============================================================================
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;
GO

DECLARE @bd DATETIME2(3) = SYSDATETIME();
DECLARE @MaLH CHAR(10) = 'LH89000013';

BEGIN TRY
    BEGIN TRANSACTION;

    EXEC dbo.usp_LichHenPT_DatLich
        @MaHV        = 'HV89000001',
        @MaPT        = 'NV89001',
        @MaCN        = 'CN91',
        @MaGoiDaMua  = 'GM89000001',
        @NgayGioTap  = '2026-12-18T19:00:00',
        @ThoiDiemDat = '2026-12-12T10:05:00',
        @MaLichHen   = @MaLH OUTPUT;

    EXEC sys.sp_getapplock
        @Resource    = N'FL09_CASEB_HELD',
        @LockMode    = N'Exclusive',
        @LockOwner   = N'Transaction',
        @LockTimeout = 5000;

    PRINT CONCAT(N'[FL-09 Case B - Phiên 1] Đã đặt ', @MaLH, N' (NV89001) và giữ khóa 4s (applock FL09_CASEB_HELD)...');
    WAITFOR DELAY '00:00:04';

    COMMIT TRANSACTION;
    PRINT CONCAT(N'[FL-09 Case B - Phiên 1] COMMIT thành công sau ', DATEDIFF(MILLISECOND, @bd, SYSDATETIME()), N' ms.');
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    PRINT CONCAT(N'[FL-09 Case B - Phiên 1] THẤT BẠI (Lỗi ', ERROR_NUMBER(), N'): ', ERROR_MESSAGE());
    THROW;
END CATCH;
GO
