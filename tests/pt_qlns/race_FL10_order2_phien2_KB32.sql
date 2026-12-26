:r db/constants.sql
-- ============================================================================
-- FL-10 Order 2 — Phiên 2 (KB3.2 chạy sau): Chờ tín hiệu applock FL10_ORD2_HELD
-- rồi hủy lịch LH89000005 (hội viên hủy trước > 2 giờ) trong khi Phiên 1 (KB8)
-- đang giữ khóa GOI_DA_MUA(GM89000005) để hủy hóa đơn HD89000005.
-- Kỳ vọng: 0 deadlock (<> 1205), bị chặn với lỗi 52035, KHÔNG hoàn buổi lần 2.
-- ============================================================================
SET NOCOUNT ON;
SET XACT_ABORT OFF;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;
GO

DECLARE @WaitLoops INT = 0, @CanAcquire INT = 1;
WHILE @CanAcquire = 1 AND @WaitLoops < 150
BEGIN
    BEGIN TRANSACTION;
    SET @CanAcquire = APPLOCK_TEST('public', N'FL10_ORD2_HELD', 'Shared', 'Transaction');
    COMMIT TRANSACTION;
    IF @CanAcquire = 1
    BEGIN
        WAITFOR DELAY '00:00:00.100';
        SET @WaitLoops += 1;
    END;
END;
IF @CanAcquire = 1
    THROW 52912, N'Hết thời gian chờ tín hiệu khóa từ Phiên 1 (FL10_ORD2_HELD).', 1;

DECLARE @bd DATETIME2(3) = SYSDATETIME();
DECLARE @Err INT = 0, @Msg NVARCHAR(4000) = N'';

BEGIN TRY
    EXEC dbo.usp_LichHenPT_ChuyenTrangThai
        @MaLichHen        = 'LH89000005',
        @TrangThaiMoi     = N'$(PtCanceled)',
        @LyDoHuy          = 'HOI_VIEN',
        @ThoiDiemThucHien = '2026-12-12T10:01:00'; -- NgayGioTap = 2026-12-15 10:00 (> 2h)

    PRINT N'[FL-10 Order 2 - Phiên 2 (KB3.2)] CẢNH BÁO: Hủy/hoàn buổi thành công ngoài kỳ vọng!';
END TRY
BEGIN CATCH
    SELECT @Err = ERROR_NUMBER(), @Msg = ERROR_MESSAGE();
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    PRINT CONCAT(
        N'[FL-10 Order 2 - Phiên 2 (KB3.2)] Bị chặn sau ',
        DATEDIFF(MILLISECOND, @bd, SYSDATETIME()),
        N' ms | Deadlock=', CASE WHEN @Err = 1205 THEN N'YES' ELSE N'NO' END,
        N' | Lỗi ', @Err, N': ', @Msg
    );
END CATCH;

SELECT N'FL10_Order2_Phien2_KB32' AS KichBan,
       @Err AS MaLoi,
       CASE WHEN @Err = 1205 THEN 1 ELSE 0 END AS CoDeadlock,
       CASE WHEN @Err = 52035 THEN N'PASS' ELSE N'FAIL' END AS KetQua;
GO
