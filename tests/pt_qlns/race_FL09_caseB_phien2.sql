:r db/constants.sql
-- ============================================================================
-- FL-09 Case B — Phiên 2: Cùng HV89000001 dùng gói 2 (GM89000002) đặt HLV khác
-- (NV89002) tại cùng khung giờ 2026-12-18 19:00:00.
-- Chờ tín hiệu applock FL09_CASEB_HELD từ Phiên 1 trước khi gọi KB3.1.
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
    SET @CanAcquire = APPLOCK_TEST('public', N'FL09_CASEB_HELD', 'Shared', 'Transaction');
    COMMIT TRANSACTION;
    IF @CanAcquire = 1
    BEGIN
        WAITFOR DELAY '00:00:00.100';
        SET @WaitLoops += 1;
    END;
END;
IF @CanAcquire = 1
    THROW 52902, N'Hết thời gian chờ tín hiệu khóa từ Phiên 1 (FL09_CASEB_HELD).', 1;

DECLARE @bd DATETIME2(3) = SYSDATETIME();
DECLARE @MaLH CHAR(10) = 'LH89000014';
DECLARE @Err INT = 0, @Msg NVARCHAR(4000) = N'';

BEGIN TRY
    EXEC dbo.usp_LichHenPT_DatLich
        @MaHV        = 'HV89000001',
        @MaPT        = 'NV89002',
        @MaCN        = 'CN91',
        @MaGoiDaMua  = 'GM89000002',
        @NgayGioTap  = '2026-12-18T19:00:00',
        @ThoiDiemDat = '2026-12-12T10:05:00',
        @MaLichHen   = @MaLH OUTPUT;

    PRINT N'[FL-09 Case B - Phiên 2] CẢNH BÁO: Đặt thành công ngoài kỳ vọng!';
END TRY
BEGIN CATCH
    SELECT @Err = ERROR_NUMBER(), @Msg = ERROR_MESSAGE();
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    PRINT CONCAT(
        N'[FL-09 Case B - Phiên 2] Bị từ chối đúng kỳ vọng sau ',
        DATEDIFF(MILLISECOND, @bd, SYSDATETIME()),
        N' ms | Lỗi ', @Err, N': ', @Msg
    );
END CATCH;

SELECT N'FL09_CaseB_Phien2' AS KichBan,
       @Err AS MaLoi,
       CASE WHEN @Err IN (52024, 2601) THEN N'PASS' ELSE N'FAIL' END AS KetQua,
       g.MaGoiDaMua, g.SoBuoiConLai, g.TrangThai
FROM dbo.GOI_DA_MUA AS g
WHERE g.MaGoiDaMua = 'GM89000002';
GO
