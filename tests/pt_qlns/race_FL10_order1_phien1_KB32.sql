:r db/constants.sql
-- ============================================================================
-- FL-10 Order 1 — Phiên 1 (KB3.2 chạy trước): Hoàn thành lịch LH89000004
-- trên gói GM89000004 (thuộc hóa đơn HD89000004), bật applock FL10_ORD1_HELD
-- và giữ khóa 4 giây để Phiên 2 (KB8 hủy hóa đơn HD89000004) chạy đồng thời.
-- Kỳ vọng: 0 deadlock; Phiên 1 COMMIT thành công (Đã hoàn thành).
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

BEGIN TRY
    BEGIN TRANSACTION;

    EXEC dbo.usp_LichHenPT_ChuyenTrangThai
        @MaLichHen        = 'LH89000004',
        @TrangThaiMoi     = N'$(PtCompleted)',
        @LyDoHuy          = NULL,
        @ThoiDiemThucHien = '2026-12-12T09:05:00'; -- NgayGioTap = 08:00 -> đã qua 60 phút

    EXEC sys.sp_getapplock
        @Resource    = N'FL10_ORD1_HELD',
        @LockMode    = N'Exclusive',
        @LockOwner   = N'Transaction',
        @LockTimeout = 5000;

    PRINT N'[FL-10 Order 1 - Phiên 1 (KB3.2)] Đã đánh dấu LH89000004 = Đã hoàn thành, giữ khóa GOI_DA_MUA 4s...';
    WAITFOR DELAY '00:00:04';

    COMMIT TRANSACTION;
    PRINT CONCAT(N'[FL-10 Order 1 - Phiên 1 (KB3.2)] COMMIT thành công sau ', DATEDIFF(MILLISECOND, @bd, SYSDATETIME()), N' ms.');
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    PRINT CONCAT(N'[FL-10 Order 1 - Phiên 1 (KB3.2)] THẤT BẠI (Lỗi ', ERROR_NUMBER(), N'): ', ERROR_MESSAGE());
    THROW;
END CATCH;
GO
