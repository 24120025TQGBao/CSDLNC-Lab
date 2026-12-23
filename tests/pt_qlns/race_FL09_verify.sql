:r db/constants.sql
-- ============================================================================
-- FL-09 Verify: Kiểm chứng kết quả Case A, Case B, Case C (2601 đồng thời trên
-- cả 2 filtered unique index) và khả năng đặt lại khung giờ sau khi hủy lịch.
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

IF OBJECT_ID('tempdb..#FL09_KQ') IS NOT NULL DROP TABLE #FL09_KQ;
CREATE TABLE #FL09_KQ (
    STT     INT IDENTITY(1, 1) PRIMARY KEY,
    KiemTra NVARCHAR(180) NOT NULL,
    KetQua  NVARCHAR(10)  NOT NULL,
    ChiTiet NVARCHAR(500) NOT NULL
);

DECLARE @CntA INT, @CntB INT, @CntC1 INT, @CntC2 INT;
DECLARE @BuoiGM1 SMALLINT, @BuoiGM2 SMALLINT, @BuoiGM3 SMALLINT;
DECLARE @TTGM2 NVARCHAR(20), @TTGM3 NVARCHAR(20);
DECLARE @Err INT = 0, @Msg NVARCHAR(4000) = N'';

-- 1. Kết quả sau 2 phiên đồng thời Case A (tranh cùng HLV NV89001 lúc 18:00)
SELECT @CntA = COUNT(*)
FROM dbo.LICH_HEN_PT
WHERE MaPT = 'NV89001'
  AND NgayGioTap = '2026-12-18T18:00:00'
  AND TrangThai = N'$(PtBooked)';

SELECT @BuoiGM3 = SoBuoiConLai, @TTGM3 = TrangThai
FROM dbo.GOI_DA_MUA WHERE MaGoiDaMua = 'GM89000003';

INSERT INTO #FL09_KQ (KiemTra, KetQua, ChiTiet)
VALUES (
    N'Case A (qua SP): 2 hội viên tranh cùng HLV/giờ -> đúng 1 lịch thành công, gói thua giữ nguyên',
    CASE WHEN @CntA = 1 AND @BuoiGM3 = 10 AND @TTGM3 = N'$(PackageInactive)' THEN N'PASS' ELSE N'FAIL' END,
    CONCAT(N'SoLichDaDat=', @CntA, N', GM89000003.SoBuoiConLai=', @BuoiGM3, N', TrangThai=', @TTGM3)
);

-- 2. Kết quả sau 2 phiên đồng thời Case B (1 HV dùng 2 gói đặt 2 HLV lúc 19:00)
SELECT @CntB = COUNT(*)
FROM dbo.LICH_HEN_PT
WHERE MaHV = 'HV89000001'
  AND NgayGioTap = '2026-12-18T19:00:00'
  AND TrangThai = N'$(PtBooked)';

SELECT @BuoiGM1 = SoBuoiConLai FROM dbo.GOI_DA_MUA WHERE MaGoiDaMua = 'GM89000001';
SELECT @BuoiGM2 = SoBuoiConLai, @TTGM2 = TrangThai FROM dbo.GOI_DA_MUA WHERE MaGoiDaMua = 'GM89000002';

INSERT INTO #FL09_KQ (KiemTra, KetQua, ChiTiet)
VALUES (
    N'Case B (qua SP): 1 hội viên dùng 2 gói đặt 2 HLV cùng giờ -> đúng 1 lịch thành công, gói 2 giữ nguyên',
    CASE WHEN @CntB = 1 AND @BuoiGM1 = 5 AND @BuoiGM2 = 10 AND @TTGM2 = N'$(PackageInactive)' THEN N'PASS' ELSE N'FAIL' END,
    CONCAT(N'SoLichDaDat=', @CntB, N', GM89000001.SoBuoiConLai=', @BuoiGM1, N', GM89000002.SoBuoiConLai=', @BuoiGM2, N', TrangThai=', @TTGM2)
);

-- 3. Kết quả sau 2 phiên đồng thời Case C (INSERT trực tiếp đụng 2 filtered unique index -> 2601)
SELECT @CntC1 = COUNT(*) FROM dbo.LICH_HEN_PT
WHERE MaPT = 'NV89001' AND NgayGioTap = '2026-12-19T18:00:00' AND TrangThai = N'$(PtBooked)';
SELECT @CntC2 = COUNT(*) FROM dbo.LICH_HEN_PT
WHERE MaHV = 'HV89000002' AND NgayGioTap = '2026-12-19T19:00:00' AND TrangThai = N'$(PtBooked)';

INSERT INTO #FL09_KQ (KiemTra, KetQua, ChiTiet)
VALUES (
    N'Case C (INSERT đồng thời): UX_LICH_HEN_PT_CaHLV và UX_LICH_HEN_PT_CaHoiVien giữ đúng 1 dòng mỗi khung',
    CASE WHEN @CntC1 = 1 AND @CntC2 = 1 THEN N'PASS' ELSE N'FAIL' END,
    CONCAT(N'Active_NV1_19Dec18h=', @CntC1, N', Active_HV2_19Dec19h=', @CntC2)
);

-- 4. Hủy lịch LH89000011 (Case A) và chứng minh khung giờ đã hủy có thể đặt lại
SET @Err = 0; SET @Msg = N'';
DECLARE @RebookLH CHAR(10) = 'LH89000017';
BEGIN TRY
    EXEC dbo.usp_LichHenPT_ChuyenTrangThai
        @MaLichHen        = 'LH89000011',
        @TrangThaiMoi     = N'$(PtCanceled)',
        @LyDoHuy          = 'HOI_VIEN',
        @ThoiDiemThucHien = '2026-12-18T15:00:00'; -- trước 3 giờ -> hoàn 1 buổi

    EXEC dbo.usp_LichHenPT_DatLich
        @MaHV        = 'HV89000002',
        @MaPT        = 'NV89001',
        @MaCN        = 'CN91',
        @MaGoiDaMua  = 'GM89000003',
        @NgayGioTap  = '2026-12-18T18:00:00',
        @ThoiDiemDat = '2026-12-18T15:10:00',
        @MaLichHen   = @RebookLH OUTPUT;
END TRY
BEGIN CATCH
    SELECT @Err = ERROR_NUMBER(), @Msg = ERROR_MESSAGE();
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
END CATCH;

SELECT @BuoiGM1 = SoBuoiConLai FROM dbo.GOI_DA_MUA WHERE MaGoiDaMua = 'GM89000001';
SELECT @BuoiGM3 = SoBuoiConLai, @TTGM3 = TrangThai FROM dbo.GOI_DA_MUA WHERE MaGoiDaMua = 'GM89000003';
SELECT @CntA = COUNT(*) FROM dbo.LICH_HEN_PT
WHERE MaPT = 'NV89001' AND NgayGioTap = '2026-12-18T18:00:00' AND TrangThai = N'$(PtBooked)';

INSERT INTO #FL09_KQ (KiemTra, KetQua, ChiTiet)
VALUES (
    N'Đặt lại sau khi hủy: Hủy LH89000011 hoàn buổi GM1 (=6) và HV2 đặt lại khung 18:00 thành công (GM3=9)',
    CASE WHEN @Err = 0 AND @CntA = 1 AND @BuoiGM1 = 6 AND @BuoiGM3 = 9 AND @TTGM3 = N'$(PackageActive)' THEN N'PASS' ELSE N'FAIL' END,
    CONCAT(N'Err=', @Err, N', ActiveAt18h=', @CntA, N', GM1=', @BuoiGM1, N', GM3=', @BuoiGM3, N' (', @TTGM3, N') ', @Msg)
);

SELECT STT, KiemTra, KetQua, ChiTiet FROM #FL09_KQ ORDER BY STT;

IF EXISTS (SELECT 1 FROM #FL09_KQ WHERE KetQua <> N'PASS')
    THROW 52909, N'FL-09 có ít nhất 1 bước kiểm tra FAIL.', 1;
GO
