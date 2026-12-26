:r db/constants.sql
-- ============================================================================
-- FL-09 Case C — Phiên 1 (Chứng minh 2 filtered unique index dưới tải đồng thời):
-- INSERT trực tiếp (không qua khóa NHAN_VIEN/HOI_VIEN của thủ tục) 2 lịch
-- Đã đặt và giữ giao dịch mở 4s bằng applock FL09_CASEC_HELD để Phiên 2
-- INSERT đồng thời đụng trực tiếp UX_LICH_HEN_PT_CaHLV và UX_LICH_HEN_PT_CaHoiVien
-- -> bắt buộc trả lỗi 2601 ở tầng lưu trữ.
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

    -- Chèn 2 dòng thử nghiệm trực tiếp vào LICH_HEN_PT
    INSERT INTO dbo.LICH_HEN_PT (MaLichHen, MaHV, MaPT, MaCN, MaGoiDaMua, NgayGioTap, TrangThai)
    VALUES
        ('LH89000018', 'HV89000001', 'NV89001', 'CN91', 'GM89000001', '2026-12-19T18:00:00', N'$(PtBooked)'),
        ('LH89000019', 'HV89000002', 'NV89002', 'CN91', 'GM89000003', '2026-12-19T19:00:00', N'$(PtBooked)');

    EXEC sys.sp_getapplock
        @Resource    = N'FL09_CASEC_HELD',
        @LockMode    = N'Exclusive',
        @LockOwner   = N'Transaction',
        @LockTimeout = 5000;

    PRINT N'[FL-09 Case C - Phiên 1] Đã INSERT trực tiếp LH89000018 & LH89000019, giữ khóa index 4s...';
    WAITFOR DELAY '00:00:04';

    COMMIT TRANSACTION;
    PRINT CONCAT(N'[FL-09 Case C - Phiên 1] COMMIT thành công sau ', DATEDIFF(MILLISECOND, @bd, SYSDATETIME()), N' ms.');
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    PRINT CONCAT(N'[FL-09 Case C - Phiên 1] THẤT BẠI (Lỗi ', ERROR_NUMBER(), N'): ', ERROR_MESSAGE());
    THROW;
END CATCH;
GO
