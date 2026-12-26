:r db/constants.sql
-- ============================================================================
-- FL-09 Case A — Phiên 1: HV89000001 đặt HLV NV89001 lúc 2026-12-18 18:00:00
-- Sau khi giữ khóa nghiệp vụ, bật tín hiệu applock FL09_CASEA_HELD và giữ 4s
-- để Phiên 2 (HV89000002) chắc chắn chạy tranh chấp đúng thứ tự.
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
DECLARE @MaLH CHAR(10) = 'LH89000011';

BEGIN TRY
    BEGIN TRANSACTION;

    EXEC dbo.usp_LichHenPT_DatLich
        @MaHV        = 'HV89000001',
        @MaPT        = 'NV89001',
        @MaCN        = 'CN91',
        @MaGoiDaMua  = 'GM89000001',
        @NgayGioTap  = '2026-12-18T18:00:00',
        @ThoiDiemDat = '2026-12-12T10:00:00',
        @MaLichHen   = @MaLH OUTPUT;

    -- Bật tín hiệu applock báo Phiên 1 đã giữ xong toàn bộ khóa nghiệp vụ
    EXEC sys.sp_getapplock
        @Resource    = N'FL09_CASEA_HELD',
        @LockMode    = N'Exclusive',
        @LockOwner   = N'Transaction',
        @LockTimeout = 5000;

    PRINT CONCAT(N'[FL-09 Case A - Phiên 1] Đã đặt ', @MaLH, N' và giữ khóa 4s (applock FL09_CASEA_HELD)...');
    WAITFOR DELAY '00:00:04';

    COMMIT TRANSACTION;
    PRINT CONCAT(N'[FL-09 Case A - Phiên 1] COMMIT thành công sau ', DATEDIFF(MILLISECOND, @bd, SYSDATETIME()), N' ms.');
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    PRINT CONCAT(N'[FL-09 Case A - Phiên 1] THẤT BẠI (Lỗi ', ERROR_NUMBER(), N'): ', ERROR_MESSAGE());
    THROW;
END CATCH;
GO
