:r db/constants.sql
-- ============================================================================
-- FitLife Hub — Core Performance Indexes (Tuned Configuration)
-- Final lean set (4 high-ROI indexes) — see docs/index-design.md for full
-- rationale and rejected candidates (write penalty & partition tradeoffs).
--
-- Usage (run with sqlcmd from repository root AFTER db/01_schema.sql and,
-- for the partitioned DB, AFTER db/05_partition.sql):
--   sqlcmd -S tcp:127.0.0.1,1433 -U sa -C -b -I -f 65001 -d FitLifeHub -i db/04_indexes.sql
--   sqlcmd -S tcp:127.0.0.1,1433 -U sa -C -b -I -f 65001 -d FitLifeHubPartitioned -i db/04_indexes.sql
--
-- Notes:
--   * 5 business-rule filtered unique indexes already exist in db/01_schema.sql
--     and stay identical across Baseline and Tuned configurations.
--   * On FitLifeHubPartitioned (where ps_CheckIn_Thang exists),
--     IX_CHECK_IN_MaCN_ThoiGianVao is created ALIGNED on ps_CheckIn_Thang(ThoiGianVao).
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
   I1. HOA_DON — Member invoice lookup (KB1 gate check-in < 50 ms)
   No INCLUDE columns needed: MaHD is already in the leaf as the clustered key,
   so KB1's join to GOI_DA_MUA is 100% covered. Non-filtered so parameterized
   WHERE h.MaHV = @MaHV always seeks.
   ---------------------------------------------------------------------------- */
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'dbo.HOA_DON') AND name = N'IX_HOA_DON_MaHV_TrangThai'
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_HOA_DON_MaHV_TrangThai
        ON dbo.HOA_DON (MaHV, TrangThai);
END;
GO

/* ----------------------------------------------------------------------------
   I2. CHECK_IN — Branch + arrival time covering index (KB5 hourly occupancy, FL-13)
   Aligned on ps_CheckIn_Thang(ThoiGianVao) when partitioning is present;
   otherwise created on [PRIMARY]. ThoiGianRa is in INCLUDE (not key) so
   check-out updates stay in-place on the leaf page without B-tree movement.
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
   I3. LICH_HEN_PT — Completed PT sessions by date & trainer (KB4.1, KB4.3)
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
   I4. LICH_SU_DIEM — Invoice point ledger lookup (KB7 result & KB8 reversal)
   Prevents 174k-row scan on LICH_SU_DIEM at the end of every KB7 payment.
   Non-filtered so parameterized d.MaHD = @MaHD always seeks.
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

-- Refresh statistics on indexed tables
UPDATE STATISTICS dbo.HOA_DON;
UPDATE STATISTICS dbo.CHECK_IN;
UPDATE STATISTICS dbo.LICH_HEN_PT;
UPDATE STATISTICS dbo.LICH_SU_DIEM;
GO
