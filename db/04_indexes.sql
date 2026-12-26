:r db/constants.sql
-- ============================================================================
-- FitLife Hub — Final Consolidated Performance Indexes (Tuned Configuration)
-- Consolidated from all 4 modules after Mốc 2 SSMS benchmarks:
--   * I1 (Bảo)       : IX_HOA_DON_MaHV_TrangThai (KB1 < 50 ms)
--   * I2 (Bảo, Đăng) : IX_CHECK_IN_MaCN_ThoiGianVao (KB5, FL-13 — aligned when partitioned)
--   * I3 (Thư)       : IX_LICH_HEN_PT_HoanThanh_NgayGioTap (KB4.1, KB4.3)
--   * I4 (Dung)      : IX_LICH_SU_DIEM_MaHD (KB7, KB8)
--   * I5 (Dung)      : IX_LICH_SU_DIEM_MaHV_ThoiDiem (BL-TV5)
--   * I6 (Dung)      : IX_HOI_VIEN_SDT (BL-TV1, no INCLUDE to avoid KB7 write penalty)
--
-- Usage (run with sqlcmd from repository root AFTER db/01_schema.sql and,
-- for the partitioned DB, AFTER db/05_partition.sql):
--   sqlcmd -S tcp:127.0.0.1,1433 -U sa -C -b -I -f 65001 -d FitLifeHub -i db/04_indexes.sql
--   sqlcmd -S tcp:127.0.0.1,1433 -U sa -C -b -I -f 65001 -d FitLifeHubPartitioned -i db/04_indexes.sql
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
   I2. CHECK_IN — Branch + arrival time covering index (KB5, FL-13)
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
   I3. LICH_HEN_PT — Completed PT sessions by date & trainer (KB4.1, KB4.3)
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
   I4. LICH_SU_DIEM — Invoice point ledger lookup (KB7, KB8)
   ---------------------------------------------------------------------------- */
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'dbo.LICH_SU_DIEM') AND name = N'IX_LICH_SU_DIEM_MaHD'
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_LICH_SU_DIEM_MaHD
        ON dbo.LICH_SU_DIEM (MaHD)
        INCLUDE (Loai, SoDiem)
        WHERE MaHD IS NOT NULL;
END;
GO

/* ----------------------------------------------------------------------------
   I5. LICH_SU_DIEM — Member recent point history (BL-TV5, 0 Sort / 0 Key Lookup)
   ---------------------------------------------------------------------------- */
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'dbo.LICH_SU_DIEM') AND name = N'IX_LICH_SU_DIEM_MaHV_ThoiDiem'
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_LICH_SU_DIEM_MaHV_ThoiDiem
        ON dbo.LICH_SU_DIEM (MaHV, ThoiDiem DESC)
        INCLUDE (Loai, SoDiem, MaHD);
END;
GO

/* ----------------------------------------------------------------------------
   I6. HOI_VIEN — Reception phone lookup (BL-TV1, no INCLUDE to protect KB7)
   ---------------------------------------------------------------------------- */
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'dbo.HOI_VIEN') AND name = N'IX_HOI_VIEN_SDT'
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_HOI_VIEN_SDT
        ON dbo.HOI_VIEN (SDT);
END;
GO

-- Refresh statistics on all indexed tables
UPDATE STATISTICS dbo.HOA_DON;
UPDATE STATISTICS dbo.CHECK_IN;
UPDATE STATISTICS dbo.LICH_HEN_PT;
UPDATE STATISTICS dbo.LICH_SU_DIEM;
UPDATE STATISTICS dbo.HOI_VIEN;
GO
