-- ============================================================================
-- FitLife Hub — Before / After Index & Partition Benchmark Harness
-- Run in SSMS (enable "Include Actual Execution Plan" Ctrl+M) or sqlcmd
-- on BOTH FitLifeHub (unpartitioned) and FitLifeHubPartitioned (partitioned):
--   1. Baseline (only db/01_schema.sql [+ db/05_partition.sql])
--   2. Tuned    (after applying db/04_indexes.sql)
--
-- Tip for cold-cache vs warm-cache measurements:
--   * Cold run: uncomment CHECKPOINT; DBCC DROPCLEANBUFFERS; (dev server only!)
--   * Warm run: run each query twice and record the 2nd run's logical reads,
--               CPU time (ms), and elapsed time (ms).
-- ============================================================================
SET NOCOUNT ON;
SET STATISTICS IO ON;
SET STATISTICS TIME ON;
GO

/* ============================================================================
   0. Inspect current index footprint & CHECK_IN partition distribution
   ============================================================================ */
SELECT
    OBJECT_NAME(i.object_id) AS TableName,
    i.name                   AS IndexName,
    i.type_desc              AS IndexType,
    i.is_unique              AS IsUnique,
    i.has_filter             AS IsFiltered,
    ds.name                  AS DataSpace,
    SUM(ps.row_count)        AS TotalRows,
    CAST(SUM(ps.used_page_count) * 8.0 / 1024 AS DECIMAL(10, 2)) AS UsedMB
FROM sys.indexes AS i
JOIN sys.data_spaces AS ds ON ds.data_space_id = i.data_space_id
JOIN sys.dm_db_partition_stats AS ps
    ON ps.object_id = i.object_id AND ps.index_id = i.index_id
WHERE i.object_id IN (
    OBJECT_ID(N'dbo.CHECK_IN'),
    OBJECT_ID(N'dbo.HOA_DON'),
    OBJECT_ID(N'dbo.CHI_TIET_HOA_DON'),
    OBJECT_ID(N'dbo.GOI_DA_MUA'),
    OBJECT_ID(N'dbo.LICH_HEN_PT'),
    OBJECT_ID(N'dbo.LICH_SU_DIEM'),
    OBJECT_ID(N'dbo.TH_CHI_TIEU_NGAY'),
    OBJECT_ID(N'dbo.TH_DOANH_THU_NGAY'),
    OBJECT_ID(N'dbo.HOI_VIEN')
)
  AND i.index_id > 0
GROUP BY i.object_id, i.name, i.type_desc, i.is_unique, i.has_filter, ds.name
ORDER BY TableName, IndexName;
GO

-- CHECK_IN rows per partition (1 row on FitLifeHub, 15 partitions on FitLifeHubPartitioned)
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
   1. KB1 — Eligible package selection for a member at gate (Target: I1 + I2)
   ============================================================================ */
PRINT N'=== [KB1] Eligible package selection for member ===';
DECLARE @KB1_MaHV CHAR(10) = (SELECT TOP (1) MaHV FROM dbo.HOI_VIEN WHERE TrangThai = N'Đang hoạt động' ORDER BY MaHV);
DECLARE @KB1_MaCN CHAR(4)  = 'CN01';
DECLARE @KB1_MaDV VARCHAR(10) = 'GYM';
DECLARE @KB1_Now  DATETIME2(0) = '2026-12-11T18:00:00';

SELECT TOP (1)
       g.MaGoiDaMua, g.MaGoi, g.MaCNApDung, g.TrangThai, g.NgayKichHoat, g.NgayHetHan, g.SoBuoiConLai
FROM dbo.GOI_DA_MUA AS g
JOIN dbo.HOA_DON AS h ON h.MaHD = g.MaHD
JOIN dbo.GOI_DICH_VU AS d ON d.MaGoi = g.MaGoi
WHERE h.MaHV = @KB1_MaHV
  AND h.TrangThai = N'Đã thanh toán'
  AND d.MaDV = @KB1_MaDV
  AND d.MaDV <> 'PT'
  AND (g.MaCNApDung IS NULL OR g.MaCNApDung = @KB1_MaCN)
  AND (
        (d.SoBuoi IS NULL AND g.SoBuoiConLai IS NULL)
        OR (d.MaDV = 'SPA' AND d.SoBuoi IS NOT NULL AND g.SoBuoiConLai > 0)
      )
  AND (
        (g.TrangThai = N'Đang hiệu lực' AND g.NgayKichHoat <= @KB1_Now AND @KB1_Now < g.NgayHetHan)
        OR (g.TrangThai = N'Chưa kích hoạt' AND g.NgayKichHoat IS NULL)
      )
ORDER BY
    CASE WHEN d.SoBuoi IS NULL THEN 0 ELSE 1 END,
    CASE WHEN g.NgayHetHan IS NULL THEN 1 ELSE 0 END,
    g.NgayHetHan ASC,
    g.MaGoiDaMua ASC;
GO

/* ============================================================================
   2. KB2 — Open-visit lookup by member (UX_CHECK_IN_LuotMo, FL-13)
   Verify: Seek on UX_CHECK_IN_LuotMo + 1 Key Lookup; NO date partition elimination.
   ============================================================================ */
PRINT N'=== [KB2] Open-visit lookup by member ===';
DECLARE @KB2_MaHV CHAR(10) = (SELECT TOP (1) MaHV FROM dbo.CHECK_IN WHERE ThoiGianRa IS NULL ORDER BY MaHV);

SELECT MaCheckIn, MaHV, MaCN, MaGoiDaMua, MaThietBi, ThoiGianVao
FROM dbo.CHECK_IN
WHERE MaHV = @KB2_MaHV
  AND ThoiGianRa IS NULL;
GO

/* ============================================================================
   3. KB5 / FL-13 — Hourly occupancy for 1 branch on 1 day (Target: I3 + Partitioning)
   Test both mid-month (2026-11-15) and month-boundary (2026-12-01).
   Compare:
     (3a) General query with overnight visits (no lower bound on ThoiGianVao)
     (3b) Bounded single-day window (demonstrates 1-partition elimination on Partitioned DB)
   ============================================================================ */
PRINT N'=== [KB5a] Hourly occupancy — general query (with overnight check-ins) ===';
DECLARE @KB5_MaCN CHAR(4) = 'CN01';
DECLARE @KB5_MocDau  DATETIME2(0) = '2026-12-01T06:00:00';
DECLARE @KB5_MocCuoi DATETIME2(0) = '2026-12-01T21:00:00';

SELECT ci.MaHV, ci.ThoiGianVao, ci.ThoiGianRa
FROM dbo.CHECK_IN AS ci
WHERE ci.MaCN = @KB5_MaCN
  AND ci.ThoiGianVao <= @KB5_MocCuoi
  AND (ci.ThoiGianRa IS NULL OR ci.ThoiGianRa > @KB5_MocDau);
GO

PRINT N'=== [KB5b] Branch/date range query (month boundary, full partition elimination) ===';
DECLARE @KB5b_MaCN CHAR(4) = 'CN01';
DECLARE @KB5b_Tu   DATETIME2(0) = '2026-11-30T00:00:00';
DECLARE @KB5b_Den  DATETIME2(0) = '2026-12-02T00:00:00';

SELECT COUNT(DISTINCT ci.MaHV) AS SoHoiVien, COUNT(*) AS SoLuot
FROM dbo.CHECK_IN AS ci
WHERE ci.MaCN = @KB5b_MaCN
  AND ci.ThoiGianVao >= @KB5b_Tu
  AND ci.ThoiGianVao <  @KB5b_Den;
GO

/* ============================================================================
   4. KB4.1 — Monthly PT commission across all trainers (Target: I6)
   ============================================================================ */
PRINT N'=== [KB4.1] Monthly PT commission (2026-11) ===';
DECLARE @KB4_Tu  DATETIME2(0) = '2026-11-01T00:00:00';
DECLARE @KB4_Den DATETIME2(0) = '2026-12-01T00:00:00';

SELECT lh.MaPT, lh.MaCN, COUNT(*) AS SoBuoiCN,
       SUM(CAST(0.30 * (CAST(ct.SoLuong AS BIGINT) * ct.DonGiaChot - ct.GiamGiaDong) / gdv.SoBuoi AS DECIMAL(19, 2))) AS HoaHongCN
FROM dbo.LICH_HEN_PT AS lh
JOIN dbo.GOI_DA_MUA AS gdm      ON gdm.MaGoiDaMua = lh.MaGoiDaMua
JOIN dbo.GOI_DICH_VU AS gdv     ON gdv.MaGoi = gdm.MaGoi
JOIN dbo.CHI_TIET_HOA_DON AS ct ON ct.MaHD = gdm.MaHD AND ct.MaDong = gdm.MaDong
WHERE lh.TrangThai = N'Đã hoàn thành'
  AND lh.NgayGioTap >= @KB4_Tu
  AND lh.NgayGioTap <  @KB4_Den
GROUP BY lh.MaPT, lh.MaCN;
GO

/* ============================================================================
   5. KB6 — Daily revenue: Summary table vs Signed Source query (Target: I4 + I5)
   ============================================================================ */
PRINT N'=== [KB6a] Revenue from TH_DOANH_THU_NGAY (1 month, all branches) ===';
DECLARE @KB6_Tu  DATE = '2026-11-01';
DECLARE @KB6_Den DATE = '2026-11-30';

SELECT th.MaCN, SUM(th.SoHoaDon) AS TongHD, SUM(th.DoanhThuGoi) AS DTGoi, SUM(th.DoanhThuSP) AS DTSP
FROM dbo.TH_DOANH_THU_NGAY AS th
WHERE th.Ngay BETWEEN @KB6_Tu AND @KB6_Den
GROUP BY th.MaCN;
GO

PRINT N'=== [KB6b] Revenue from HOA_DON + CHI_TIET_HOA_DON source (1 month, all branches) ===';
DECLARE @KB6s_Tu  DATETIME2(0) = '2026-11-01T00:00:00';
DECLARE @KB6s_Den DATETIME2(0) = '2026-12-01T00:00:00';

WITH SuKien AS (
    SELECT h.MaHD, h.MaCN, 1 AS Dau
    FROM dbo.HOA_DON AS h
    WHERE h.NgayThanhToan >= @KB6s_Tu AND h.NgayThanhToan < @KB6s_Den
    UNION ALL
    SELECT h.MaHD, h.MaCN, -1 AS Dau
    FROM dbo.HOA_DON AS h
    WHERE h.NgayThanhToan IS NOT NULL
      AND h.NgayHuy >= @KB6s_Tu AND h.NgayHuy < @KB6s_Den
)
SELECT s.MaCN,
       SUM(s.Dau) AS TongHD,
       SUM(s.Dau * CASE WHEN d.LoaiDong = 'GOI' THEN CAST(d.SoLuong AS BIGINT) * d.DonGiaChot - d.GiamGiaDong ELSE 0 END) AS DTGoi,
       SUM(s.Dau * CASE WHEN d.LoaiDong = 'SP'  THEN CAST(d.SoLuong AS BIGINT) * d.DonGiaChot - d.GiamGiaDong ELSE 0 END) AS DTSP
FROM SuKien AS s
JOIN dbo.CHI_TIET_HOA_DON AS d ON d.MaHD = s.MaHD
GROUP BY s.MaCN;
GO

/* ============================================================================
   6. KB7 / KB8 — Invoice point lookup & package usage checks (Target: I7, I8, I9)
   ============================================================================ */
PRINT N'=== [KB7/KB8] Point ledger lookup by MaHD (Target: I9) ===';
DECLARE @KB7_MaHD CHAR(10) = (SELECT TOP (1) MaHD FROM dbo.LICH_SU_DIEM WHERE MaHD IS NOT NULL ORDER BY MaHD);

SELECT MaHD, Loai, SoDiem
FROM dbo.LICH_SU_DIEM
WHERE MaHD = @KB7_MaHD;
GO

PRINT N'=== [KB8] Package usage check on CHECK_IN (6.42M rows, Target: I7) ===';
DECLARE @KB8_MaGoiDaMua CHAR(10) = (SELECT TOP (1) MaGoiDaMua FROM dbo.GOI_DA_MUA ORDER BY MaGoiDaMua);

SELECT CASE WHEN EXISTS (SELECT 1 FROM dbo.CHECK_IN WHERE MaGoiDaMua = @KB8_MaGoiDaMua) THEN 1 ELSE 0 END AS DaCheckIn;
GO

PRINT N'=== [KB8] Package appointment check on LICH_HEN_PT (160k rows, Target: I8) ===';
DECLARE @KB8p_MaGoiDaMua CHAR(10) = (SELECT TOP (1) MaGoiDaMua FROM dbo.LICH_HEN_PT ORDER BY MaGoiDaMua);

SELECT MaLichHen, TrangThai, NgayGioTap, MaPT
FROM dbo.LICH_HEN_PT
WHERE MaGoiDaMua = @KB8p_MaGoiDaMua;
GO

/* ============================================================================
   7. HV-TVP1 — Member lookup by phone number (Target: I10)
   ============================================================================ */
PRINT N'=== [HV-TVP1] Member lookup by SDT (Target: I10) ===';
DECLARE @HV_SDT VARCHAR(12) = (SELECT TOP (1) SDT FROM dbo.HOI_VIEN ORDER BY MaHV);

SELECT MaHV, HoTen, TrangThai, HangHoiVien, DiemHienCo
FROM dbo.HOI_VIEN
WHERE SDT = @HV_SDT;
GO

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO
