:r db/constants.sql
-- ============================================================================
-- FL-10 Order 2 — Phiên 1 (KB8 chạy trước): Hủy hóa đơn HD89000005 (chứa gói
-- GM89000005 và lịch Đã đặt LH89000005), bật applock FL10_ORD2_HELD và giữ
-- khóa 4 giây để Phiên 2 (KB3.2 hủy lịch LH89000005) chạy đồng thời.
-- Kỳ vọng: 0 deadlock; Phiên 1 COMMIT thành công (HD=Đã hủy, GM=Đã hủy, LH=Hủy, SoBuoi=10).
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

    EXEC dbo.usp_HuyHoaDonDaThanhToan
        @MaHD       = 'HD89000005',
        @MaNVQuanLy = 'NV89003',
        @ThoiDiem   = '2026-12-12T10:00:00',
        @TraKetQua  = 0;

    EXEC sys.sp_getapplock
        @Resource    = N'FL10_ORD2_HELD',
        @LockMode    = N'Exclusive',
        @LockOwner   = N'Transaction',
        @LockTimeout = 5000;

    PRINT N'[FL-10 Order 2 - Phiên 1 (KB8)] Đã hủy HD89000005/GM89000005/LH89000005, giữ khóa GOI_DA_MUA 4s...';
    WAITFOR DELAY '00:00:04';

    COMMIT TRANSACTION;
    PRINT CONCAT(N'[FL-10 Order 2 - Phiên 1 (KB8)] COMMIT thành công sau ', DATEDIFF(MILLISECOND, @bd, SYSDATETIME()), N' ms.');
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    PRINT CONCAT(N'[FL-10 Order 2 - Phiên 1 (KB8)] THẤT BẠI (Lỗi ', ERROR_NUMBER(), N'): ', ERROR_MESSAGE());
    THROW;
END CATCH;
GO
