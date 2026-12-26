:r db/constants.sql
-- ============================================================================
-- FL-08: Resettable Edge-Case Fixtures & Tests for Member / Check-in (KB1, KB2)
-- Owner: Bảo
-- Usage (run with sqlcmd from repo root after db/01_schema.sql & db/02_procs.sql):
--   sqlcmd -S tcp:127.0.0.1,1433 -U sa -C -b -I -f 65001 -d FitLifeHub -i tests/checkin/test_FL08_checkin_edge_cases.sql
--
-- Fixture ID range (completely isolated from smoke/benchmark datasets):
--   HOI_VIEN   : HV99990001..HV99990004
--   HOA_DON    : HD99990001..HD99990004
--   GOI_DA_MUA : GM99990001..GM99990005
--   CHECK_IN   : CI99990001..CI99990005
-- Safe to run multiple times in a row (resets its own fixture rows first).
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

/* ============================================================================
   0. Reset FL-08 fixtures (idempotent cleanup)
   ============================================================================ */
PRINT N'=== [FL-08] Resetting isolated fixture rows ===';
DELETE FROM dbo.CHECK_IN WHERE MaHV IN ('HV99990001','HV99990002','HV99990003','HV99990004');
DELETE FROM dbo.GOI_DA_MUA WHERE MaGoiDaMua LIKE 'GM9999%';
DELETE FROM dbo.CHI_TIET_HOA_DON WHERE MaHD LIKE 'HD9999%';
DELETE FROM dbo.HOA_DON WHERE MaHD LIKE 'HD9999%';
DELETE FROM dbo.HOI_VIEN WHERE MaHV IN ('HV99990001','HV99990002','HV99990003','HV99990004');
GO

/* ============================================================================
   1. Seed minimal isolated fixture rows
   Requires master data (CN01, CN02, NV00001, GYM12, SPA1, CONG_QUET) from seed.
   ============================================================================ */
DECLARE @MaNV CHAR(7) = (SELECT TOP (1) MaNV FROM dbo.NHAN_VIEN ORDER BY MaNV);
DECLARE @GateGymCN01 CHAR(6) = (SELECT TOP (1) MaThietBi FROM dbo.CONG_QUET WHERE MaCN = 'CN01' AND MaDV = 'GYM' ORDER BY MaThietBi);
DECLARE @GateGymCN02 CHAR(6) = (SELECT TOP (1) MaThietBi FROM dbo.CONG_QUET WHERE MaCN = 'CN02' AND MaDV = 'GYM' ORDER BY MaThietBi);
DECLARE @GateSpaCN01 CHAR(6) = (SELECT TOP (1) MaThietBi FROM dbo.CONG_QUET WHERE MaCN = 'CN01' AND MaDV = 'SPA' ORDER BY MaThietBi);
DECLARE @GateSpaCN02 CHAR(6) = (SELECT TOP (1) MaThietBi FROM dbo.CONG_QUET WHERE MaCN = 'CN02' AND MaDV = 'SPA' ORDER BY MaThietBi);

IF @MaNV IS NULL OR @GateGymCN01 IS NULL OR @GateGymCN02 IS NULL
    THROW 53900, N'FL-08 setup error: required master data (NHAN_VIEN/CONG_QUET) missing.', 1;

-- Members
INSERT INTO dbo.HOI_VIEN (MaHV, HoTen, SDT, NgaySinh, TrangThai)
VALUES
    ('HV99990001', N'FL08 Test Member Active 1', '0909990001', '1998-01-01', N'$(Active)'),
    ('HV99990002', N'FL08 Test Member Overnight', '0909990002', '1997-02-02', N'$(Active)'),
    ('HV99990003', N'FL08 Test Member Spa Scope', '0909990003', '1996-03-03', N'$(Active)'),
    ('HV99990004', N'FL08 Test Member Locked',   '0909990004', '1995-04-04', N'$(MemberLocked)');

-- Paid invoices
INSERT INTO dbo.HOA_DON (MaHD, MaCN, MaNVLap, MaHV, NgayLap, TrangThai, HinhThucThanhToan, NgayThanhToan, TongTien, GiamGia)
VALUES
    ('HD99990001', 'CN01', @MaNV, 'HV99990001', '2026-12-01T09:00:00', N'$(InvoicePaid)', N'Tiền mặt', '2026-12-01T09:00:00', 5000000, 0),
    ('HD99990002', 'CN01', @MaNV, 'HV99990002', '2026-12-01T09:00:00', N'$(InvoicePaid)', N'Tiền mặt', '2026-12-01T09:00:00', 5000000, 0),
    ('HD99990003', 'CN01', @MaNV, 'HV99990003', '2026-12-01T09:00:00', N'$(InvoicePaid)', N'Tiền mặt', '2026-12-01T09:00:00', 1000000, 0),
    ('HD99990004', 'CN01', @MaNV, 'HV99990004', '2026-12-01T09:00:00', N'$(InvoicePaid)', N'Tiền mặt', '2026-12-01T09:00:00', 5000000, 0);

-- Invoice lines
INSERT INTO dbo.CHI_TIET_HOA_DON (MaHD, MaDong, LoaiDong, MaSP, MaGoi, DonGiaChot, SoLuong, GiamGiaDong)
VALUES
    ('HD99990001', 1, '$(LinePackage)', NULL, 'GYM12', 5000000, 1, 0),
    ('HD99990002', 1, '$(LinePackage)', NULL, 'GYM12', 5000000, 1, 0),
    ('HD99990003', 1, '$(LinePackage)', NULL, 'SPA1',  1000000, 1, 0),
    ('HD99990004', 1, '$(LinePackage)', NULL, 'GYM12', 5000000, 1, 0);

-- Purchased packages
INSERT INTO dbo.GOI_DA_MUA (MaGoiDaMua, MaGoi, MaHD, MaDong, MaCNApDung, NgayKichHoat, NgayHetHan, SoBuoiConLai, TrangThai)
VALUES
    -- Inactive chain-wide GYM package (activated on first check-in)
    ('GM99990001', 'GYM12', 'HD99990001', 1, NULL,   NULL,                  NULL,                  NULL, N'$(PackageInactive)'),
    -- Active GYM package for overnight open visit
    ('GM99990002', 'GYM12', 'HD99990002', 1, NULL,   '2026-12-01T09:00:00', '2027-12-01T09:00:00', NULL, N'$(PackageActive)'),
    -- Branch-scoped SPA1 ticket for CN01 only (must be rejected at CN02)
    ('GM99990003', 'SPA1',  'HD99990003', 1, 'CN01', NULL,                  '2027-03-01T09:00:00', 1,    N'$(PackageInactive)'),
    -- Locked member's active GYM package
    ('GM99990004', 'GYM12', 'HD99990004', 1, NULL,   '2026-12-01T09:00:00', '2027-12-01T09:00:00', NULL, N'$(PackageActive)');

-- Existing overnight open visit for HV99990002 (opened previous day at 21:00)
INSERT INTO dbo.CHECK_IN (MaCheckIn, MaHV, MaCN, MaGoiDaMua, MaThietBi, ThoiGianVao, ThoiGianRa)
VALUES ('CI99990002', 'HV99990002', 'CN01', 'GM99990002', @GateGymCN01, '2026-12-10T21:00:00', NULL);

/* ============================================================================
   2. Test Case 1: First scan activates inactive package; cross-branch duplicate blocked
   ============================================================================ */
PRINT N'--- [Case 1] Check-in HV99990001 at CN01 (activates GM99990001) ---';
DECLARE @CI1 CHAR(10) = 'CI99990001';
EXEC dbo.usp_CheckIn_VaoCong
    @MaHV = 'HV99990001',
    @MaCN = 'CN01',
    @MaThietBi = @GateGymCN01,
    @ThoiGianVao = '2026-12-11T10:00:00',
    @MaCheckIn = @CI1 OUTPUT;

IF NOT EXISTS (SELECT 1 FROM dbo.GOI_DA_MUA WHERE MaGoiDaMua = 'GM99990001' AND TrangThai = N'$(PackageActive)' AND NgayKichHoat IS NOT NULL)
    THROW 53901, N'FAIL Case 1a: GM99990001 was not activated atomically.', 1;

PRINT N'--- [Case 1b] Duplicate scan HV99990001 at CN02 (expect THROW 53007) ---';
BEGIN TRY
    DECLARE @CI1_DUP CHAR(10) = 'CI99990005';
    EXEC dbo.usp_CheckIn_VaoCong
        @MaHV = 'HV99990001',
        @MaCN = 'CN02',
        @MaThietBi = @GateGymCN02,
        @ThoiGianVao = '2026-12-11T10:05:00',
        @MaCheckIn = @CI1_DUP OUTPUT;
    THROW 53902, N'FAIL Case 1b: Duplicate cross-branch scan should have failed.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 53007 THROW;
    PRINT N'PASS Case 1b: Blocked with error 53007 as expected.';
END CATCH;

/* ============================================================================
   3. Test Case 2: Overnight open visit lookup & close once
   ============================================================================ */
PRINT N'--- [Case 2a] Lookup overnight open visit HV99990002 ---';
EXEC dbo.usp_CheckIn_TraLuotMo @MaHV = 'HV99990002';

PRINT N'--- [Case 2b] Check-out overnight visit next morning ---';
EXEC dbo.usp_CheckIn_CheckOut
    @MaHV = 'HV99990002',
    @MaCheckIn = 'CI99990002',
    @ThoiGianRa = '2026-12-11T08:30:00';

PRINT N'--- [Case 2c] Repeated check-out on same visit (expect THROW 53020) ---';
BEGIN TRY
    EXEC dbo.usp_CheckIn_CheckOut
        @MaHV = 'HV99990002',
        @MaCheckIn = 'CI99990002',
        @ThoiGianRa = '2026-12-11T08:35:00';
    THROW 53903, N'FAIL Case 2c: Repeated check-out should have failed.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 53020 THROW;
    PRINT N'PASS Case 2c: Blocked repeated check-out with error 53020 as expected.';
END CATCH;

/* ============================================================================
   4. Test Case 3: Branch-scoped SPA ticket (rejected at CN02, allowed & deducted at CN01)
   ============================================================================ */
IF @GateSpaCN01 IS NOT NULL AND @GateSpaCN02 IS NOT NULL
BEGIN
    PRINT N'--- [Case 3a] Branch-scoped SPA1 at wrong branch CN02 (expect THROW 53008) ---';
    BEGIN TRY
        DECLARE @CI3_BAD CHAR(10) = 'CI99990003';
        EXEC dbo.usp_CheckIn_VaoCong
            @MaHV = 'HV99990003',
            @MaCN = 'CN02',
            @MaThietBi = @GateSpaCN02,
            @ThoiGianVao = '2026-12-11T11:00:00',
            @MaCheckIn = @CI3_BAD OUTPUT;
        THROW 53904, N'FAIL Case 3a: Wrong-branch SPA check-in should have failed.', 1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 53008 THROW;
        PRINT N'PASS Case 3a: Wrong-branch SPA blocked with error 53008 as expected.';
    END CATCH;

    PRINT N'--- [Case 3b] Branch-scoped SPA1 at CN01 (deducts 1 session atomically) ---';
    DECLARE @CI3_OK CHAR(10) = 'CI99990003';
    EXEC dbo.usp_CheckIn_VaoCong
        @MaHV = 'HV99990003',
        @MaCN = 'CN01',
        @MaThietBi = @GateSpaCN01,
        @ThoiGianVao = '2026-12-11T11:05:00',
        @MaCheckIn = @CI3_OK OUTPUT;

    IF NOT EXISTS (SELECT 1 FROM dbo.GOI_DA_MUA WHERE MaGoiDaMua = 'GM99990003' AND SoBuoiConLai = 0)
        THROW 53905, N'FAIL Case 3b: SPA1 session was not deducted.', 1;
    PRINT N'PASS Case 3b: SPA1 session deducted to 0.';
END;

/* ============================================================================
   5. Test Case 4: Locked member & outside opening hours
   ============================================================================ */
PRINT N'--- [Case 4a] Locked member HV99990004 (expect THROW 53002) ---';
BEGIN TRY
    DECLARE @CI4 CHAR(10) = 'CI99990004';
    EXEC dbo.usp_CheckIn_VaoCong
        @MaHV = 'HV99990004',
        @MaCN = 'CN01',
        @MaThietBi = @GateGymCN01,
        @ThoiGianVao = '2026-12-11T12:00:00',
        @MaCheckIn = @CI4 OUTPUT;
    THROW 53906, N'FAIL Case 4a: Locked member check-in should have failed.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 53002 THROW;
    PRINT N'PASS Case 4a: Locked member blocked with error 53002 as expected.';
END CATCH;

PRINT N'--- [Case 4b] Outside opening hours 03:00 (expect THROW 53006) ---';
BEGIN TRY
    EXEC dbo.usp_CheckIn_CheckOut @MaHV = 'HV99990001', @ThoiGianRa = '2026-12-11T10:30:00';
    DECLARE @CI4B CHAR(10) = 'CI99990004';
    EXEC dbo.usp_CheckIn_VaoCong
        @MaHV = 'HV99990001',
        @MaCN = 'CN01',
        @MaThietBi = @GateGymCN01,
        @ThoiGianVao = '2026-12-12T03:00:00',
        @MaCheckIn = @CI4B OUTPUT;
    THROW 53907, N'FAIL Case 4b: Outside-hours check-in should have failed.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 53006 THROW;
    PRINT N'PASS Case 4b: Outside opening hours blocked with error 53006 as expected.';
END CATCH;

PRINT N'=== [FL-08] All edge-case assertions PASSED ===';
GO
