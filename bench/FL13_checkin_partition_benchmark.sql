-- ============================================================================
-- FL-13: CHECK_IN Partitioning & Member Lookup Benchmark
-- Owner: Bảo (Depends on FL-01, FL-05)
--
-- Compares the EXACT same benchmark CSVs (6,423,103 CHECK_IN rows) across
-- 4 controlled configurations:
--   C1: FitLifeHub            (Unpartitioned, Baseline)
--   C2: FitLifeHubPartitioned (Partitioned,   Baseline)
--   C3: FitLifeHub            (Unpartitioned, + IX_CHECK_IN_MaCN_ThoiGianVao)
--   C4: FitLifeHubPartitioned (Partitioned,   + Aligned IX_CHECK_IN_MaCN_ThoiGianVao)
--
-- How to run in SSMS:
--   1. Enable "Include Actual Execution Plan" (Ctrl+M).
--   2. Run against FitLifeHub and FitLifeHubPartitioned before & after creating
--      IX_CHECK_IN_MaCN_ThoiGianVao.
--   3. Inspect Messages (STATISTICS IO/TIME) and Execution Plan -> Properties ->
--      Actual Partition Count / Actual Partitions Accessed.
-- ============================================================================
SET NOCOUNT ON;
SET STATISTICS IO ON;
SET STATISTICS TIME ON;
GO

/* ============================================================================
   0. Verify Consistency: Clustered Key, Global PK, Global Filtered Unique Index
   ============================================================================ */
PRINT N'=== [0a] CHECK_IN Index & Alignment Consistency ===';
SELECT
    DB_NAME()                AS DatabaseName,
    i.name                   AS IndexName,
    i.type_desc              AS IndexType,
    i.is_primary_key         AS IsPK,
    i.is_unique              AS IsUnique,
    i.has_filter             AS IsFiltered,
    i.filter_definition      AS FilterDef,
    ds.name                  AS DataSpace,
    STRING_AGG(CASE WHEN ic.is_included_column = 0 THEN c.name END, ', ')
        WITHIN GROUP (ORDER BY ic.key_ordinal) AS KeyCols,
    STRING_AGG(CASE WHEN ic.is_included_column = 1 THEN c.name END, ', ')
        WITHIN GROUP (ORDER BY ic.index_column_id) AS IncludeCols,
    SUM(ps.row_count)        AS TotalRows,
    CAST(SUM(ps.used_page_count) * 8.0 / 1024 AS DECIMAL(10, 2)) AS UsedMB
FROM sys.indexes AS i
JOIN sys.data_spaces AS ds ON ds.data_space_id = i.data_space_id
JOIN sys.index_columns AS ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id
JOIN sys.columns AS c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
CROSS APPLY (
    SELECT SUM(row_count) AS row_count, SUM(used_page_count) AS used_page_count
    FROM sys.dm_db_partition_stats
    WHERE object_id = i.object_id AND index_id = i.index_id
) AS ps
WHERE i.object_id = OBJECT_ID(N'dbo.CHECK_IN')
  AND i.index_id > 0
GROUP BY i.name, i.type_desc, i.is_primary_key, i.is_unique, i.has_filter, i.filter_definition, ds.name
ORDER BY i.name;
GO

PRINT N'=== [0b] CHECK_IN Partition Distribution ===';
SELECT
    p.partition_number,
    prv.value AS BoundaryValue,
    p.rows    AS RowCountInPartition
FROM sys.partitions AS p
LEFT JOIN sys.partition_range_values AS prv
    ON prv.boundary_id = p.partition_number - 1
   AND prv.function_id = (SELECT function_id FROM sys.partition_functions WHERE name = N'pf_CheckIn_Thang')
WHERE p.object_id = OBJECT_ID(N'dbo.CHECK_IN')
  AND p.index_id = 1
ORDER BY p.partition_number;
GO

/* ============================================================================
   1. Q1 — Single-Day Branch/Date Query (Mid-Month: 2026-11-15)
   Expected on Partitioned DB: Actual Partition Count = 1 (Partition 13)
   ============================================================================ */
PRINT N'=== [Q1] Branch/Date Single Day (CN01, 2026-11-15) ===';
SELECT COUNT(DISTINCT ci.MaHV) AS SoHoiVien,
       COUNT(*)                AS SoLuot
FROM dbo.CHECK_IN AS ci
WHERE ci.MaCN = 'CN01'
  AND ci.ThoiGianVao >= CAST('2026-11-15T00:00:00' AS DATETIME2(0))
  AND ci.ThoiGianVao <  CAST('2026-11-16T00:00:00' AS DATETIME2(0));
GO

/* ============================================================================
   2. Q2 — Month-Boundary Branch/Date Query (2026-11-30 to 2026-12-01)
   Crosses boundary '2026-12-01' -> Expected Actual Partition Count = 2 (P13, P14)
   ============================================================================ */
PRINT N'=== [Q2] Branch/Date Month Boundary (CN01, 2026-11-30..2026-12-01) ===';
SELECT COUNT(DISTINCT ci.MaHV) AS SoHoiVien,
       COUNT(*)                AS SoLuot
FROM dbo.CHECK_IN AS ci
WHERE ci.MaCN = 'CN01'
  AND ci.ThoiGianVao >= CAST('2026-11-30T00:00:00' AS DATETIME2(0))
  AND ci.ThoiGianVao <  CAST('2026-12-02T00:00:00' AS DATETIME2(0));
GO

/* ============================================================================
   3. Q3 — FL-05 / KB5 Hourly Occupancy Report (Month Boundary: 2026-12-01)
   Note: KB5 intentionally has NO lower bound on ThoiGianVao to include
   overnight open visits from prior days, so partition elimination only prunes
   partitions AFTER 2026-12-01 (Actual Partition Count = 14 on Partitioned DB).
   ============================================================================ */
PRINT N'=== [Q3] KB5 Hourly Occupancy (usp_BaoCao_LapDayTheoGio, CN01, 2026-12-01) ===';
EXEC dbo.usp_BaoCao_LapDayTheoGio @MaCN = 'CN01', @NgayBaoCao = '2026-12-01';
GO

/* ============================================================================
   4. Q4 — KB2 Open-Visit Lookup (Member WITH an open visit)
   Expected: Seek global UX_CHECK_IN_LuotMo (MaHV) + 1 Key Lookup;
             NO date-based partition elimination.
   ============================================================================ */
PRINT N'=== [Q4] KB2 Open-Visit Lookup (usp_CheckIn_TraLuotMo, has open visit) ===';
DECLARE @OpenMaHV CHAR(10) = (SELECT TOP (1) MaHV FROM dbo.CHECK_IN WHERE ThoiGianRa IS NULL ORDER BY MaHV);
EXEC dbo.usp_CheckIn_TraLuotMo @MaHV = @OpenMaHV;
GO

/* ============================================================================
   5. Q5 — KB1 Open-Visit Guard Check (Member WITHOUT an open visit)
   Expected: Pure Index Seek on global UX_CHECK_IN_LuotMo (MaHV), 0 Key Lookups;
             NO date-based partition elimination.
   ============================================================================ */
PRINT N'=== [Q5] KB1 Open-Visit Guard (no open visit) ===';
DECLARE @ClosedMaHV CHAR(10) = (
    SELECT TOP (1) h.MaHV
    FROM dbo.HOI_VIEN AS h
    WHERE h.TrangThai = N'Đang hoạt động'
      AND NOT EXISTS (SELECT 1 FROM dbo.CHECK_IN AS c WHERE c.MaHV = h.MaHV AND c.ThoiGianRa IS NULL)
    ORDER BY h.MaHV
);
SELECT CASE WHEN EXISTS (
    SELECT 1 FROM dbo.CHECK_IN WHERE MaHV = @ClosedMaHV AND ThoiGianRa IS NULL
) THEN 1 ELSE 0 END AS CoLuotMo;
GO

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO
