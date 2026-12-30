-- Experiment: Isolate Partitioning from I2 + Test KB5 with 24h lower bound
-- Measures logical reads, CPU, elapsed time, and Actual Partition Count
SET NOCOUNT ON;
SET STATISTICS IO ON;
SET STATISTICS TIME ON;
GO

PRINT '=== 1A. 1-day range query (2026-11-15, CN01) ===';
SELECT COUNT(*) AS SoLuot_1Day
FROM dbo.CHECK_IN AS ci
WHERE ci.MaCN = 'CN01'
  AND ci.ThoiGianVao >= CAST('2026-11-15T00:00:00' AS DATETIME2(0))
  AND ci.ThoiGianVao <  CAST('2026-11-16T00:00:00' AS DATETIME2(0));

PRINT '=== 1B. Month-boundary range query (2026-11-30..2026-12-02, CN01) ===';
SELECT COUNT(*) AS SoLuot_Boundary
FROM dbo.CHECK_IN AS ci
WHERE ci.MaCN = 'CN01'
  AND ci.ThoiGianVao >= CAST('2026-11-30T00:00:00' AS DATETIME2(0))
  AND ci.ThoiGianVao <  CAST('2026-12-02T00:00:00' AS DATETIME2(0));

PRINT '=== 2A. KB5 Original (unbounded lower bound, CN01, 2026-11-15) ===';
EXEC dbo.usp_BaoCao_LapDayTheoGio @MaCN = 'CN01', @NgayBaoCao = '2026-11-15';

PRINT '=== 2B. KB5 Original (unbounded lower bound, CN01, 2026-12-01 boundary) ===';
EXEC dbo.usp_BaoCao_LapDayTheoGio @MaCN = 'CN01', @NgayBaoCao = '2026-12-01';

PRINT '=== 3A. KB5 With 24h Operational Lower Bound (CN01, 2026-11-15) ===';
DECLARE @Ngay1 DATE = '2026-11-15';
DECLARE @MocDau1 DATETIME2(0) = CAST('2026-11-15T06:00:00' AS DATETIME2(0));
DECLARE @MocCuoi1 DATETIME2(0) = CAST('2026-11-15T21:00:00' AS DATETIME2(0));
DECLARE @GioiHanDuoi1 DATETIME2(0) = DATEADD(HOUR, -24, @MocDau1);
;WITH KhungGio AS (
    SELECT CAST(v.Gio AS TINYINT) AS Gio,
           DATEADD(HOUR, v.Gio, CAST(@Ngay1 AS DATETIME2(0))) AS MocThoiGian
    FROM (VALUES (6),(7),(8),(9),(10),(11),(12),(13),(14),(15),(16),(17),(18),(19),(20),(21)) AS v(Gio)
),
LuotLienQuan AS (
    SELECT ci.MaHV, ci.ThoiGianVao, ci.ThoiGianRa
    FROM dbo.CHECK_IN AS ci
    WHERE ci.MaCN = 'CN01'
      AND ci.ThoiGianVao >= @GioiHanDuoi1
      AND ci.ThoiGianVao <= @MocCuoi1
      AND (ci.ThoiGianRa IS NULL OR ci.ThoiGianRa > @MocDau1)
)
SELECT kg.Gio, COUNT(DISTINCT l.MaHV) AS SoHoiVienHienDien
FROM KhungGio AS kg
LEFT JOIN LuotLienQuan AS l
  ON l.ThoiGianVao <= kg.MocThoiGian
 AND (l.ThoiGianRa IS NULL OR l.ThoiGianRa > kg.MocThoiGian)
GROUP BY kg.Gio
ORDER BY kg.Gio ASC
OPTION (RECOMPILE);

PRINT '=== 3B. KB5 With 24h Operational Lower Bound (CN01, 2026-12-01 boundary) ===';
DECLARE @Ngay2 DATE = '2026-12-01';
DECLARE @MocDau2 DATETIME2(0) = CAST('2026-12-01T06:00:00' AS DATETIME2(0));
DECLARE @MocCuoi2 DATETIME2(0) = CAST('2026-12-01T21:00:00' AS DATETIME2(0));
DECLARE @GioiHanDuoi2 DATETIME2(0) = DATEADD(HOUR, -24, @MocDau2);
;WITH KhungGio AS (
    SELECT CAST(v.Gio AS TINYINT) AS Gio,
           DATEADD(HOUR, v.Gio, CAST(@Ngay2 AS DATETIME2(0))) AS MocThoiGian
    FROM (VALUES (6),(7),(8),(9),(10),(11),(12),(13),(14),(15),(16),(17),(18),(19),(20),(21)) AS v(Gio)
),
LuotLienQuan AS (
    SELECT ci.MaHV, ci.ThoiGianVao, ci.ThoiGianRa
    FROM dbo.CHECK_IN AS ci
    WHERE ci.MaCN = 'CN01'
      AND ci.ThoiGianVao >= @GioiHanDuoi2
      AND ci.ThoiGianVao <= @MocCuoi2
      AND (ci.ThoiGianRa IS NULL OR ci.ThoiGianRa > @MocDau2)
)
SELECT kg.Gio, COUNT(DISTINCT l.MaHV) AS SoHoiVienHienDien
FROM KhungGio AS kg
LEFT JOIN LuotLienQuan AS l
  ON l.ThoiGianVao <= kg.MocThoiGian
 AND (l.ThoiGianRa IS NULL OR l.ThoiGianRa > kg.MocThoiGian)
GROUP BY kg.Gio
ORDER BY kg.Gio ASC
OPTION (RECOMPILE);
GO
