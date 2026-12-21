:r db/constants.sql
-- ============================================================================
-- FitLife Hub — Performance Indexes (Tuned Configuration)
-- Draft for Mốc 2 review & benchmark (docs/index-design.md)
--
-- Usage (run with sqlcmd from repository root AFTER db/01_schema.sql and,
-- for the partitioned DB, AFTER db/05_partition.sql):
--   sqlcmd -S tcp:127.0.0.1,1433 -U sa -C -b -I -f 65001 -d FitLifeHub -i db/04_indexes.sql
--   sqlcmd -S tcp:127.0.0.1,1433 -U sa -C -b -I -f 65001 -d FitLifeHubPartitioned -i db/04_indexes.sql
--
-- Notes:
--   * Business-rule filtered unique indexes already exist in db/01_schema.sql
--     and are kept identical across Baseline and Tuned configurations.
--   * On FitLifeHubPartitioned (where ps_CheckIn_Thang exists),
--     IX_CHECK_IN_MaCN_ThoiGianVao is created ALIGNED on ps_CheckIn_Thang(ThoiGianVao),
--     while IX_CHECK_IN_MaGoiDaMua stays NON-ALIGNED on [PRIMARY].
-- ============================================================================
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;
GO

/* ----------------------------------------------------------------------------
   I1. HOA_DON — Member invoice lookup (KB1 gate check-in, KB9 source, history)
   Non-filtered so parameterized predicates (WHERE MaHV = @MaHV) always seek.
   ---------------------------------------------------------------------------- */
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'dbo.HOA_DON') AND name = N'IX_HOA_DON_MaHV_TrangThai'
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_HOA_DON_MaHV_TrangThai
        ON dbo.HOA_DON (MaHV, TrangThai)
        INCLUDE (NgayThanhToan, NgayHuy, TongTien, GiamGia);
END;
GO

/* ----------------------------------------------------------------------------
   I2. GOI_DA_MUA — Covering lookup by invoice (KB1 package selection, KB8)
   Eliminates Key Lookups from UQ_GOI_DA_MUA_DongNguon (MaHD, MaDong).
   ---------------------------------------------------------------------------- */
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'dbo.GOI_DA_MUA') AND name = N'IX_GOI_DA_MUA_MaHD_Cover'
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_GOI_DA_MUA_MaHD_Cover
        ON dbo.GOI_DA_MUA (MaHD)
        INCLUDE (MaGoi, MaCNApDung, TrangThai, NgayKichHoat, NgayHetHan, SoBuoiConLai);
END;
GO

/* ----------------------------------------------------------------------------
   I3. CHECK_IN — Branch + arrival time covering index (KB5 hourly occupancy, FL-13)
   Aligned on ps_CheckIn_Thang(ThoiGianVao) when partitioning is present;
   otherwise created on [PRIMARY].
   ---------------------------------------------------------------------------- */
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'dbo.CHECK_IN') AND name = N'IX_CHECK_IN_MaCN_ThoiGianVao'
)
BEGIN
    IF EXISTS (SELECT 1 FROM sys.partition_schemes WHERE name = N'ps_CheckIn_Thang')
    BEGIN
        CREATE NONCLUSTERED INDEX IX_CHECK_IN_MaCN_ThoiGianVao
            ON dbo.CHECK_IN (MaCN, ThoiGianVao)
            INCLUDE (ThoiGianRa, MaHV)
            ON ps_CheckIn_Thang (ThoiGianVao);
    END
    ELSE
    BEGIN
        CREATE NONCLUSTERED INDEX IX_CHECK_IN_MaCN_ThoiGianVao
            ON dbo.CHECK_IN (MaCN, ThoiGianVao)
            INCLUDE (ThoiGianRa, MaHV)
            ON [PRIMARY];
    END;
END;
GO

/* ----------------------------------------------------------------------------
   I4. HOA_DON — Payment date + branch (KB6 source +1 branch & reconciliation)
   ---------------------------------------------------------------------------- */
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'dbo.HOA_DON') AND name = N'IX_HOA_DON_NgayThanhToan_MaCN'
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_HOA_DON_NgayThanhToan_MaCN
        ON dbo.HOA_DON (NgayThanhToan, MaCN)
        INCLUDE (MaHV, TongTien, GiamGia, TrangThai);
END;
GO

/* ----------------------------------------------------------------------------
   I5. HOA_DON — Paid-then-canceled date + branch (KB6 source -1 branch)
   Filtered index: tiny footprint and near-zero write penalty on normal KB7.
   Matches explicit predicate: NgayThanhToan IS NOT NULL AND NgayHuy >= ...
   ---------------------------------------------------------------------------- */
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'dbo.HOA_DON') AND name = N'IX_HOA_DON_NgayHuy_MaCN'
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_HOA_DON_NgayHuy_MaCN
        ON dbo.HOA_DON (NgayHuy, MaCN)
        WHERE NgayHuy IS NOT NULL AND NgayThanhToan IS NOT NULL;
END;
GO

/* ----------------------------------------------------------------------------
   I6. LICH_HEN_PT — Completed PT sessions by date & trainer (KB4.1, KB4.3)
   Filtered on literal N'$(PtCompleted)' to match KB4.1 / KB4.3 predicates.
   ---------------------------------------------------------------------------- */
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'dbo.LICH_HEN_PT') AND name = N'IX_LICH_HEN_PT_HoanThanh_NgayGioTap'
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_LICH_HEN_PT_HoanThanh_NgayGioTap
        ON dbo.LICH_HEN_PT (NgayGioTap, MaPT)
        INCLUDE (MaCN, MaGoiDaMua)
        WHERE TrangThai = N'$(PtCompleted)';
END;
GO

/* ----------------------------------------------------------------------------
   I7. CHECK_IN — Package usage check for paid-invoice cancellation (KB8)
   Prevents 6.42M-row scan on CHECK_IN when verifying if a package was used.
   Kept global (non-aligned) on [PRIMARY] so KB8 seeks without partition scan.
   ---------------------------------------------------------------------------- */
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'dbo.CHECK_IN') AND name = N'IX_CHECK_IN_MaGoiDaMua'
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_CHECK_IN_MaGoiDaMua
        ON dbo.CHECK_IN (MaGoiDaMua)
        ON [PRIMARY];
END;
GO

/* ----------------------------------------------------------------------------
   I8. LICH_HEN_PT — Package usage & appointment cancel lookup (KB8)
   ---------------------------------------------------------------------------- */
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'dbo.LICH_HEN_PT') AND name = N'IX_LICH_HEN_PT_MaGoiDaMua'
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_LICH_HEN_PT_MaGoiDaMua
        ON dbo.LICH_HEN_PT (MaGoiDaMua)
        INCLUDE (TrangThai, NgayGioTap, MaPT);
END;
GO

/* ----------------------------------------------------------------------------
   I9. LICH_SU_DIEM — Invoice point ledger lookup (KB7 result & KB8 reversal)
   Prevents 174k-row scan on LICH_SU_DIEM during every KB7 payment.
   Non-filtered so parameterized JOIN/WHERE (d.MaHD = @MaHD) always seeks.
   ---------------------------------------------------------------------------- */
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'dbo.LICH_SU_DIEM') AND name = N'IX_LICH_SU_DIEM_MaHD'
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_LICH_SU_DIEM_MaHD
        ON dbo.LICH_SU_DIEM (MaHD)
        INCLUDE (Loai, SoDiem);
END;
GO

/* ----------------------------------------------------------------------------
   I10. HOI_VIEN — Reception phone number lookup (HV-TVP1)
   ---------------------------------------------------------------------------- */
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'dbo.HOI_VIEN') AND name = N'IX_HOI_VIEN_SDT'
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_HOI_VIEN_SDT
        ON dbo.HOI_VIEN (SDT)
        INCLUDE (HoTen, TrangThai, HangHoiVien, DiemHienCo);
END;
GO

-- Refresh statistics on all indexed tables after index creation
UPDATE STATISTICS dbo.HOA_DON;
UPDATE STATISTICS dbo.GOI_DA_MUA;
UPDATE STATISTICS dbo.CHECK_IN;
UPDATE STATISTICS dbo.LICH_HEN_PT;
UPDATE STATISTICS dbo.LICH_SU_DIEM;
UPDATE STATISTICS dbo.HOI_VIEN;
GO
