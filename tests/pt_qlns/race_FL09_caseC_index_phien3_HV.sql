:r db/constants.sql
-- ============================================================================
-- FL-09 Case C — Phiên 3 (đua trực tiếp index UX_LICH_HEN_PT_CaHoiVien):
-- Chờ tín hiệu applock FL09_CASEC_HELD rồi INSERT trùng (MaHV='HV89000002',
-- 2026-12-19 19:00) với HLV khác trong khi Phiên 1 đang giữ khóa chưa commit
-- -> chờ khóa ~4s và nhận lỗi 2601 từ UX_LICH_HEN_PT_CaHoiVien.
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
    SET @CanAcquire = APPLOCK_TEST('public', N'FL09_CASEC_HELD', 'Shared', 'Transaction');
    COMMIT TRANSACTION;
    IF @CanAcquire = 1
    BEGIN
        WAITFOR DELAY '00:00:00.100';
        SET @WaitLoops += 1;
    END;
END;
IF @CanAcquire = 1
    THROW 52904, N'Hết thời gian chờ tín hiệu khóa từ Phiên 1 (FL09_CASEC_HELD).', 1;

DECLARE @bd DATETIME2(3) = SYSDATETIME();
DECLARE @ErrHV INT = 0, @MsgHV NVARCHAR(4000) = N'';

BEGIN TRY
    INSERT INTO dbo.LICH_HEN_PT (MaLichHen, MaHV, MaPT, MaCN, MaGoiDaMua, NgayGioTap, TrangThai)
    VALUES ('LH89000029', 'HV89000002', 'NV89001', 'CN91', 'GM89000003', '2026-12-19T19:00:00', N'$(PtBooked)');
END TRY
BEGIN CATCH
    SELECT @ErrHV = ERROR_NUMBER(), @MsgHV = ERROR_MESSAGE();
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
END CATCH;

PRINT CONCAT(
    N'[FL-09 Case C - Phiên 3 (CaHoiVien)] Nhận kết quả sau ',
    DATEDIFF(MILLISECOND, @bd, SYSDATETIME()),
    N' ms | Lỗi=', @ErrHV, N': ', LEFT(@MsgHV, 220)
);

SELECT N'FL09_CaseC_CaHoiVien' AS KichBan,
       @ErrHV AS MaLoi,
       CASE WHEN @ErrHV = 2601 THEN N'PASS' ELSE N'FAIL' END AS KetQua;

IF @ErrHV <> 2601
    THROW 52907, N'FL-09 Case C (CaHoiVien) thất bại: không nhận đúng lỗi 2601.', 1;
GO
