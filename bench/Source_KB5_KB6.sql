-- ============================================================================
-- FitLife Hub — FL-05 / FL-06 / CN-TVP5-6 Benchmark & Index Review Script
-- Nhánh làm việc: Kiem_thu_Dang (owner: Đăng)
--
-- MỤC ĐÍCH:
--   1. Review Clustered Index hiện tại: CHI_NHANH, TH_DOANH_THU_NGAY, CHECK_IN.
--   2. Đo KB5 trên 4 cấu hình (C1-C4):
--        C1: FitLifeHub            — Baseline (chưa chạy db/04_indexes.sql)
--        C2: FitLifeHubPartitioned — Baseline (chưa chạy db/04_indexes.sql)
--        C3: FitLifeHub            — Tuned    (sau khi chạy db/04_indexes.sql)
--        C4: FitLifeHubPartitioned — Tuned    (sau khi chạy db/04_indexes.sql)
--   3. Đo KB6: đường SUMMARY (TH_DOANH_THU_NGAY) vs đường SOURCE (HOA_DON +
--      CHI_TIET_HOA_DON) — ĐÃ SỬA lỗi đếm trùng TongHD của template cũ.
--   4. Kiểm tra trực tiếp Stored Procedures của db/proc_FL-05-06-07.sql.
--   5. Khối 4: Kiểm thử nghiệp vụ tự động PASS/FAIL cho FL-05, FL-06, FL-07
--      (bọc trong BEGIN TRAN ... ROLLBACK TRAN để KHÔNG thay đổi dữ liệu benchmark).
--
-- HƯỚNG DẪN CHẠY TRÊN SSMS:
--   - Chọn đúng DB (FitLifeHub hoặc FitLifeHubPartitioned).
--   - Bật "Include Actual Execution Plan" (Ctrl + M) và Results to Grid (Ctrl + D).
--   - Warm cache (khuyến nghị báo cáo): chạy 2 lần liên tiếp, bỏ lần 1, ghi lần 2.
--   - Cold cache (tùy chọn dev): bỏ comment dòng CHECKPOINT; DBCC DROPCLEANBUFFERS;
--     trước mỗi khối cần đo I/O vật lý (read-ahead reads).
--   - Lưu Actual Execution Plan (.sqlplan) vào thư mục bench/plans/ theo tiền tố
--     C1_, C2_, C3_, C4_ (xem ghi chú cuối mỗi câu).
-- ============================================================================
SET NOCOUNT ON;
SET STATISTICS IO ON;
SET STATISTICS TIME ON;
GO

/* ============================================================================
   KHỐI 0 — SNAPSHOT CẤU HÌNH DB, KÍCH THƯỚC INDEX & PHÂN BỔ PHÂN VÙNG
   (Chạy riêng hoặc đọc 1 lần ở mỗi cấu hình C1-C4 để đưa vào báo cáo)
   ============================================================================ */
PRINT N'=== [0A] Database & Index Footprint ===';
SELECT
    DB_NAME()                                                        AS DbName,
    OBJECT_NAME(i.object_id)                                         AS TableName,
    i.name                                                           AS IndexName,
    i.type_desc                                                      AS IndexType,
    i.is_unique                                                      AS IsUnique,
    i.has_filter                                                     AS IsFiltered,
    ds.name                                                          AS DataSpace,
    SUM(ps.row_count)                                                AS TotalRows,
    CAST(SUM(ps.used_page_count) * 8.0 / 1024 AS DECIMAL(10, 2))     AS UsedMB
FROM sys.indexes AS i
JOIN sys.data_spaces AS ds
    ON ds.data_space_id = i.data_space_id
JOIN sys.dm_db_partition_stats AS ps
    ON ps.object_id = i.object_id AND ps.index_id = i.index_id
WHERE i.object_id IN (
    OBJECT_ID(N'dbo.CHECK_IN'),
    OBJECT_ID(N'dbo.HOA_DON'),
    OBJECT_ID(N'dbo.CHI_TIET_HOA_DON'),
    OBJECT_ID(N'dbo.TH_DOANH_THU_NGAY'),
    OBJECT_ID(N'dbo.CHI_NHANH'),
    OBJECT_ID(N'dbo.CHI_NHANH_DICH_VU'),
    OBJECT_ID(N'dbo.CONG_QUET')
)
  AND i.index_id > 0
GROUP BY i.object_id, i.name, i.type_desc, i.is_unique, i.has_filter, ds.name
ORDER BY TableName, IndexName;
GO

PRINT N'=== [0B] CHECK_IN Partition Distribution (1 row = Unpartitioned, 15 = Partitioned) ===';
SELECT
    p.partition_number,
    prv.value AS BoundaryValue,
    p.rows    AS RowCountInPartition
FROM sys.partitions AS p
LEFT JOIN sys.partition_range_values AS prv
    ON prv.boundary_id = p.partition_number - 1
   AND prv.function_id = (
       SELECT function_id FROM sys.partition_functions WHERE name = N'pf_CheckIn_Thang'
   )
WHERE p.object_id = OBJECT_ID(N'dbo.CHECK_IN')
  AND p.index_id = 1
ORDER BY p.partition_number;
GO


/* ============================================================================
   KHỐI 1 — REVIEW CLUSTERED INDEX: CHI_NHANH, TH_DOANH_THU_NGAY, CN-TVP5/6
   ============================================================================ */
PRINT N'=== [1A] CHI_NHANH — PK_CHI_NHANH (MaCN) seek (12 rows) ===';
SELECT MaCN, TenCN, DiaChi, SDT, GioMoCua, GioDongCua, SucChua, TrangThai
FROM dbo.CHI_NHANH
WHERE MaCN = 'CN01';
GO

PRINT N'=== [1B] CN-TVP1 — Branch & Service catalog scan (12 + 60 + 5 rows) ===';
SELECT cn.MaCN, cn.TenCN, cn.GioMoCua, cn.GioDongCua, dv.MaDV, dv.TenDV
FROM dbo.CHI_NHANH AS cn
LEFT JOIN dbo.CHI_NHANH_DICH_VU AS cndv ON cndv.MaCN = cn.MaCN
LEFT JOIN dbo.DICH_VU AS dv ON dv.MaDV = cndv.MaDV
WHERE cn.TrangThai = N'Đang hoạt động'
ORDER BY cn.MaCN, dv.MaDV;
GO

PRINT N'=== [1C] TH_DOANH_THU_NGAY — PK (Ngay, MaCN) exact seek (reconciliation key) ===';
SELECT Ngay, MaCN, SoHoaDon, DoanhThuSP, DoanhThuGoi
FROM dbo.TH_DOANH_THU_NGAY
WHERE Ngay = '2026-12-09' AND MaCN = 'CN01';
GO

PRINT N'=== [1D] TH_DOANH_THU_NGAY — PK (Ngay, MaCN) leading-key range (KB6 all branches, 1 month) ===';
SELECT cn.MaCN, cn.TenCN, SUM(th.SoHoaDon) AS TongHD,
       SUM(th.DoanhThuGoi) AS DTGoi, SUM(th.DoanhThuSP) AS DTSP
FROM dbo.TH_DOANH_THU_NGAY AS th
JOIN dbo.CHI_NHANH AS cn ON cn.MaCN = th.MaCN
WHERE th.Ngay BETWEEN '2026-11-01' AND '2026-11-30'
GROUP BY cn.MaCN, cn.TenCN
ORDER BY SUM(th.DoanhThuGoi + th.DoanhThuSP) DESC;
GO

PRINT N'=== [1E] TH_DOANH_THU_NGAY — Filter on 2nd PK col MaCN (KB6 1 branch, 1 month) ===';
-- Lưu ý khi review Clustered Index: lọc theo MaCN (cột 2 của PK (Ngay, MaCN))
-- sẽ đọc 30 * 12 = 360 dòng trong khoảng ngày, nhưng tổng UsedMB cả bảng chỉ 0.24 MB.
SELECT th.Ngay, th.SoHoaDon, th.DoanhThuGoi, th.DoanhThuSP,
       (th.DoanhThuGoi + th.DoanhThuSP) AS TongDoanhThu
FROM dbo.TH_DOANH_THU_NGAY AS th
WHERE th.MaCN = 'CN01'
  AND th.Ngay BETWEEN '2026-11-01' AND '2026-11-30'
ORDER BY th.Ngay ASC;
GO


/* ============================================================================
   KHỐI 2 — KB5: TỶ LỆ LẤP ĐẦY THEO GIỜ TRÊN CHECK_IN (6.42M DÒNG)
   Mục tiêu kiểm chứng:
     - Ảnh hưởng của IX_CHECK_IN_MaCN_ThoiGianVao (I2, aligned trên ps_CheckIn_Thang).
     - Actual Partition Count & Partitions Accessed ở:
         * Ngày đầu năm (2026-01-15)
         * Ngày thường cuối năm (2026-11-15)
         * Ngày biên tháng (2026-12-01)
         * Ngày có lượt check-in đang mở lúc 21:00 (2026-12-11)
     - So sánh KB5a (không cận dưới — giữ lượt mở ngày trước) vs KB5b (có cận dưới).
   ============================================================================ */

-- CHECKPOINT; DBCC DROPCLEANBUFFERS; -- (chỉ mở khi đo Cold cache trên dev)

PRINT N'=== [2A-1] KB5a (no lower bound) — Early year 2026-01-15 (CN01) ===';
-- Save plan: <Cx>_KB5a_2026-01-15.sqlplan
DECLARE @K2a1_MaCN    CHAR(4)      = 'CN01';
DECLARE @K2a1_MocDau  DATETIME2(0) = '2026-01-15T06:00:00';
DECLARE @K2a1_MocCuoi DATETIME2(0) = '2026-01-15T21:00:00';

SELECT ci.MaHV, ci.ThoiGianVao, ci.ThoiGianRa
FROM dbo.CHECK_IN AS ci
WHERE ci.MaCN = @K2a1_MaCN
  AND ci.ThoiGianVao <= @K2a1_MocCuoi
  AND (ci.ThoiGianRa IS NULL OR ci.ThoiGianRa > @K2a1_MocDau);
GO

PRINT N'=== [2A-2] KB5a (no lower bound) — Regular day 2026-11-15 (CN01) ===';
-- Save plan: <Cx>_KB5a_2026-11-15.sqlplan
DECLARE @K2a2_MaCN    CHAR(4)      = 'CN01';
DECLARE @K2a2_MocDau  DATETIME2(0) = '2026-11-15T06:00:00';
DECLARE @K2a2_MocCuoi DATETIME2(0) = '2026-11-15T21:00:00';

SELECT ci.MaHV, ci.ThoiGianVao, ci.ThoiGianRa
FROM dbo.CHECK_IN AS ci
WHERE ci.MaCN = @K2a2_MaCN
  AND ci.ThoiGianVao <= @K2a2_MocCuoi
  AND (ci.ThoiGianRa IS NULL OR ci.ThoiGianRa > @K2a2_MocDau);
GO

PRINT N'=== [2A-3] KB5a (no lower bound) — Month boundary 2026-12-01 (CN01) ===';
-- Save plan: <Cx>_KB5a_2026-12-01.sqlplan
DECLARE @K2a3_MaCN    CHAR(4)      = 'CN01';
DECLARE @K2a3_MocDau  DATETIME2(0) = '2026-12-01T06:00:00';
DECLARE @K2a3_MocCuoi DATETIME2(0) = '2026-12-01T21:00:00';

SELECT ci.MaHV, ci.ThoiGianVao, ci.ThoiGianRa
FROM dbo.CHECK_IN AS ci
WHERE ci.MaCN = @K2a3_MaCN
  AND ci.ThoiGianVao <= @K2a3_MocCuoi
  AND (ci.ThoiGianRa IS NULL OR ci.ThoiGianRa > @K2a3_MocDau);
GO

PRINT N'=== [2A-4] KB5a (no lower bound) — Last day with open visit 2026-12-11 (CN01) ===';
-- Save plan: <Cx>_KB5a_2026-12-11.sqlplan
DECLARE @K2a4_MaCN    CHAR(4)      = 'CN01';
DECLARE @K2a4_MocDau  DATETIME2(0) = '2026-12-11T06:00:00';
DECLARE @K2a4_MocCuoi DATETIME2(0) = '2026-12-11T21:00:00';

SELECT ci.MaHV, ci.ThoiGianVao, ci.ThoiGianRa
FROM dbo.CHECK_IN AS ci
WHERE ci.MaCN = @K2a4_MaCN
  AND ci.ThoiGianVao <= @K2a4_MocCuoi
  AND (ci.ThoiGianRa IS NULL OR ci.ThoiGianRa > @K2a4_MocDau);
GO

PRINT N'=== [2B-1] KB5b (with lower bound) — Regular day 2026-11-15 (expect 1 partition) ===';
-- Save plan: <Cx>_KB5b_2026-11-15.sqlplan
DECLARE @K2b1_MaCN CHAR(4)      = 'CN01';
DECLARE @K2b1_Tu   DATETIME2(0) = '2026-11-15T00:00:00';
DECLARE @K2b1_Den  DATETIME2(0) = '2026-11-16T00:00:00';

SELECT COUNT(DISTINCT ci.MaHV) AS SoHoiVien, COUNT(*) AS SoLuot
FROM dbo.CHECK_IN AS ci
WHERE ci.MaCN = @K2b1_MaCN
  AND ci.ThoiGianVao >= @K2b1_Tu
  AND ci.ThoiGianVao <  @K2b1_Den;
GO

PRINT N'=== [2B-2] KB5b (with lower bound) — Month boundary 2026-11-30..2026-12-01 (expect 2 partitions) ===';
-- Save plan: <Cx>_KB5b_boundary.sqlplan
DECLARE @K2b2_MaCN CHAR(4)      = 'CN01';
DECLARE @K2b2_Tu   DATETIME2(0) = '2026-11-30T00:00:00';
DECLARE @K2b2_Den  DATETIME2(0) = '2026-12-02T00:00:00';

SELECT COUNT(DISTINCT ci.MaHV) AS SoHoiVien, COUNT(*) AS SoLuot
FROM dbo.CHECK_IN AS ci
WHERE ci.MaCN = @K2b2_MaCN
  AND ci.ThoiGianVao >= @K2b2_Tu
  AND ci.ThoiGianVao <  @K2b2_Den;
GO

PRINT N'=== [2C-1] KB5-SP — EXEC usp_BaoCao_LapDayTheoGio 2026-11-15 (CN01) ===';
-- Kiểm tra trên Execution Plan: Number of Executions của toán tử trên CHECK_IN có = 1 hay 16?
-- Save plan: <Cx>_KB5_SP_2026-11-15.sqlplan
EXEC dbo.usp_BaoCao_LapDayTheoGio @MaCN = 'CN01', @NgayBaoCao = '2026-11-15';
GO

PRINT N'=== [2C-2] KB5-SP — EXEC usp_BaoCao_LapDayTheoGio 2026-12-01 (CN01) ===';
-- Save plan: <Cx>_KB5_SP_2026-12-01.sqlplan
EXEC dbo.usp_BaoCao_LapDayTheoGio @MaCN = 'CN01', @NgayBaoCao = '2026-12-01';
GO


/* ============================================================================
   KHỐI 3 — KB6: SUMMARY (TH_DOANH_THU_NGAY) VS SOURCE (HOA_DON + CHI_TIET_HOA_DON)
   (Đã sửa lỗi đếm trùng hóa đơn của bench/index_benchmark_template.sql bằng cách
    gom TheoHoaDon theo (MaHD, MaCN, Ngay, Dau) trước khi SUM(Dau)!)
   ============================================================================ */

PRINT N'=== [3.0] Sanity check: SUMMARY vs SOURCE exact match (2026-11, all branches) ===';
WITH SuKien AS (
    SELECT h.MaHD, h.MaCN, CONVERT(DATE, h.NgayThanhToan) AS Ngay, 1 AS Dau
    FROM dbo.HOA_DON AS h
    WHERE h.NgayThanhToan >= '2026-11-01T00:00:00' AND h.NgayThanhToan < '2026-12-01T00:00:00'
    UNION ALL
    SELECT h.MaHD, h.MaCN, CONVERT(DATE, h.NgayHuy) AS Ngay, -1 AS Dau
    FROM dbo.HOA_DON AS h
    WHERE h.NgayThanhToan IS NOT NULL
      AND h.NgayHuy >= '2026-11-01T00:00:00' AND h.NgayHuy < '2026-12-01T00:00:00'
),
TheoHoaDon AS (
    SELECT s.MaHD, s.MaCN, s.Ngay, s.Dau,
           SUM(CASE WHEN d.LoaiDong = 'SP'  THEN CAST(d.SoLuong AS BIGINT) * d.DonGiaChot - d.GiamGiaDong ELSE 0 END) AS DTSP,
           SUM(CASE WHEN d.LoaiDong = 'GOI' THEN CAST(d.SoLuong AS BIGINT) * d.DonGiaChot - d.GiamGiaDong ELSE 0 END) AS DTGoi
    FROM SuKien AS s
    JOIN dbo.CHI_TIET_HOA_DON AS d ON d.MaHD = s.MaHD
    GROUP BY s.MaHD, s.MaCN, s.Ngay, s.Dau
),
Src AS (
    SELECT Ngay, MaCN,
           SUM(Dau) AS SoHoaDon,
           CAST(SUM(Dau * DTSP) AS DECIMAL(12, 2))  AS DoanhThuSP,
           CAST(SUM(Dau * DTGoi) AS DECIMAL(12, 2)) AS DoanhThuGoi
    FROM TheoHoaDon
    GROUP BY Ngay, MaCN
),
SumTbl AS (
    SELECT Ngay, MaCN, SoHoaDon, DoanhThuSP, DoanhThuGoi
    FROM dbo.TH_DOANH_THU_NGAY
    WHERE Ngay BETWEEN '2026-11-01' AND '2026-11-30'
)
-- Kỳ vọng trả về 0 dòng (khớp 100%)
SELECT COUNT(*) AS MismatchRowCount
FROM SumTbl AS t
FULL JOIN Src AS s ON s.Ngay = t.Ngay AND s.MaCN = t.MaCN
WHERE COALESCE(t.SoHoaDon, 0)    <> COALESCE(s.SoHoaDon, 0)
   OR COALESCE(t.DoanhThuSP, 0)  <> COALESCE(s.DoanhThuSP, 0)
   OR COALESCE(t.DoanhThuGoi, 0) <> COALESCE(s.DoanhThuGoi, 0);
GO

/* --- 3A. Phạm vi 1 ngày, 1 chi nhánh (CN01, 2026-12-09 — có hủy khác ngày!) --- */
PRINT N'=== [3A-1] KB6 SUMMARY — 1 day, 1 branch (CN01, 2026-12-09) ===';
SELECT Ngay, MaCN, SoHoaDon, DoanhThuSP, DoanhThuGoi, (DoanhThuSP + DoanhThuGoi) AS TongDoanhThu
FROM dbo.TH_DOANH_THU_NGAY
WHERE MaCN = 'CN01' AND Ngay = '2026-12-09';
GO

PRINT N'=== [3A-2] KB6 SOURCE — 1 day, 1 branch (CN01, 2026-12-09) ===';
-- Save plan: <Cx>_KB6_Source_1d_CN01.sqlplan
DECLARE @K3a_MaCN CHAR(4)      = 'CN01';
DECLARE @K3a_Tu   DATETIME2(0) = '2026-12-09T00:00:00';
DECLARE @K3a_Den  DATETIME2(0) = '2026-12-10T00:00:00';

WITH SuKien AS (
    SELECT h.MaHD, h.MaCN, CONVERT(DATE, h.NgayThanhToan) AS Ngay, 1 AS Dau
    FROM dbo.HOA_DON AS h
    WHERE h.MaCN = @K3a_MaCN
      AND h.NgayThanhToan >= @K3a_Tu AND h.NgayThanhToan < @K3a_Den
    UNION ALL
    SELECT h.MaHD, h.MaCN, CONVERT(DATE, h.NgayHuy) AS Ngay, -1 AS Dau
    FROM dbo.HOA_DON AS h
    WHERE h.MaCN = @K3a_MaCN
      AND h.NgayThanhToan IS NOT NULL
      AND h.NgayHuy >= @K3a_Tu AND h.NgayHuy < @K3a_Den
),
TheoHoaDon AS (
    SELECT s.MaHD, s.MaCN, s.Ngay, s.Dau,
           SUM(CASE WHEN d.LoaiDong = 'SP'  THEN CAST(d.SoLuong AS BIGINT) * d.DonGiaChot - d.GiamGiaDong ELSE 0 END) AS DTSP,
           SUM(CASE WHEN d.LoaiDong = 'GOI' THEN CAST(d.SoLuong AS BIGINT) * d.DonGiaChot - d.GiamGiaDong ELSE 0 END) AS DTGoi
    FROM SuKien AS s
    JOIN dbo.CHI_TIET_HOA_DON AS d ON d.MaHD = s.MaHD
    GROUP BY s.MaHD, s.MaCN, s.Ngay, s.Dau
)
SELECT Ngay, MaCN,
       SUM(Dau) AS SoHoaDon,
       CAST(SUM(Dau * DTSP) AS DECIMAL(18, 2))  AS DoanhThuSP,
       CAST(SUM(Dau * DTGoi) AS DECIMAL(18, 2)) AS DoanhThuGoi,
       CAST(SUM(Dau * (DTSP + DTGoi)) AS DECIMAL(18, 2)) AS TongDoanhThu
FROM TheoHoaDon
GROUP BY Ngay, MaCN;
GO

/* --- 3B. Phạm vi 1 tháng, 1 chi nhánh (CN01, 2026-11) --- */
PRINT N'=== [3B-1] KB6 SUMMARY — 1 month, 1 branch (CN01, 2026-11) ===';
-- Save plan: <Cx>_KB6_Summary_1m_CN01.sqlplan
SELECT Ngay, MaCN, SoHoaDon, DoanhThuSP, DoanhThuGoi, (DoanhThuSP + DoanhThuGoi) AS TongDoanhThu
FROM dbo.TH_DOANH_THU_NGAY
WHERE MaCN = 'CN01'
  AND Ngay BETWEEN '2026-11-01' AND '2026-11-30'
ORDER BY Ngay ASC;
GO

PRINT N'=== [3B-2] KB6 SOURCE — 1 month, 1 branch (CN01, 2026-11) ===';
-- Save plan: <Cx>_KB6_Source_1m_CN01.sqlplan
DECLARE @K3b_MaCN CHAR(4)      = 'CN01';
DECLARE @K3b_Tu   DATETIME2(0) = '2026-11-01T00:00:00';
DECLARE @K3b_Den  DATETIME2(0) = '2026-12-01T00:00:00';

WITH SuKien AS (
    SELECT h.MaHD, h.MaCN, CONVERT(DATE, h.NgayThanhToan) AS Ngay, 1 AS Dau
    FROM dbo.HOA_DON AS h
    WHERE h.MaCN = @K3b_MaCN
      AND h.NgayThanhToan >= @K3b_Tu AND h.NgayThanhToan < @K3b_Den
    UNION ALL
    SELECT h.MaHD, h.MaCN, CONVERT(DATE, h.NgayHuy) AS Ngay, -1 AS Dau
    FROM dbo.HOA_DON AS h
    WHERE h.MaCN = @K3b_MaCN
      AND h.NgayThanhToan IS NOT NULL
      AND h.NgayHuy >= @K3b_Tu AND h.NgayHuy < @K3b_Den
),
TheoHoaDon AS (
    SELECT s.MaHD, s.MaCN, s.Ngay, s.Dau,
           SUM(CASE WHEN d.LoaiDong = 'SP'  THEN CAST(d.SoLuong AS BIGINT) * d.DonGiaChot - d.GiamGiaDong ELSE 0 END) AS DTSP,
           SUM(CASE WHEN d.LoaiDong = 'GOI' THEN CAST(d.SoLuong AS BIGINT) * d.DonGiaChot - d.GiamGiaDong ELSE 0 END) AS DTGoi
    FROM SuKien AS s
    JOIN dbo.CHI_TIET_HOA_DON AS d ON d.MaHD = s.MaHD
    GROUP BY s.MaHD, s.MaCN, s.Ngay, s.Dau
)
SELECT Ngay, MaCN,
       SUM(Dau) AS SoHoaDon,
       CAST(SUM(Dau * DTSP) AS DECIMAL(18, 2))  AS DoanhThuSP,
       CAST(SUM(Dau * DTGoi) AS DECIMAL(18, 2)) AS DoanhThuGoi,
       CAST(SUM(Dau * (DTSP + DTGoi)) AS DECIMAL(18, 2)) AS TongDoanhThu
FROM TheoHoaDon
GROUP BY Ngay, MaCN
ORDER BY Ngay ASC;
GO

/* --- 3C. Phạm vi 1 tháng, toàn hệ thống (2026-11) --- */
PRINT N'=== [3C-1] KB6 SUMMARY — 1 month, all branches (2026-11) ===';
SELECT cn.MaCN, cn.TenCN, SUM(th.SoHoaDon) AS TongHD,
       SUM(th.DoanhThuSP) AS DTSP, SUM(th.DoanhThuGoi) AS DTGoi,
       SUM(th.DoanhThuSP + th.DoanhThuGoi) AS TongDoanhThu
FROM dbo.TH_DOANH_THU_NGAY AS th
JOIN dbo.CHI_NHANH AS cn ON cn.MaCN = th.MaCN
WHERE th.Ngay BETWEEN '2026-11-01' AND '2026-11-30'
GROUP BY cn.MaCN, cn.TenCN
ORDER BY TongDoanhThu DESC;
GO

PRINT N'=== [3C-2] KB6 SOURCE — 1 month, all branches (2026-11) ===';
DECLARE @K3c_Tu  DATETIME2(0) = '2026-11-01T00:00:00';
DECLARE @K3c_Den DATETIME2(0) = '2026-12-01T00:00:00';

WITH SuKien AS (
    SELECT h.MaHD, h.MaCN, CONVERT(DATE, h.NgayThanhToan) AS Ngay, 1 AS Dau
    FROM dbo.HOA_DON AS h
    WHERE h.NgayThanhToan >= @K3c_Tu AND h.NgayThanhToan < @K3c_Den
    UNION ALL
    SELECT h.MaHD, h.MaCN, CONVERT(DATE, h.NgayHuy) AS Ngay, -1 AS Dau
    FROM dbo.HOA_DON AS h
    WHERE h.NgayThanhToan IS NOT NULL
      AND h.NgayHuy >= @K3c_Tu AND h.NgayHuy < @K3c_Den
),
TheoHoaDon AS (
    SELECT s.MaHD, s.MaCN, s.Ngay, s.Dau,
           SUM(CASE WHEN d.LoaiDong = 'SP'  THEN CAST(d.SoLuong AS BIGINT) * d.DonGiaChot - d.GiamGiaDong ELSE 0 END) AS DTSP,
           SUM(CASE WHEN d.LoaiDong = 'GOI' THEN CAST(d.SoLuong AS BIGINT) * d.DonGiaChot - d.GiamGiaDong ELSE 0 END) AS DTGoi
    FROM SuKien AS s
    JOIN dbo.CHI_TIET_HOA_DON AS d ON d.MaHD = s.MaHD
    GROUP BY s.MaHD, s.MaCN, s.Ngay, s.Dau
)
SELECT cn.MaCN, cn.TenCN,
       SUM(t.Dau) AS TongHD,
       CAST(SUM(t.Dau * t.DTSP) AS DECIMAL(18, 2))  AS DTSP,
       CAST(SUM(t.Dau * t.DTGoi) AS DECIMAL(18, 2)) AS DTGoi,
       CAST(SUM(t.Dau * (t.DTSP + t.DTGoi)) AS DECIMAL(18, 2)) AS TongDoanhThu
FROM TheoHoaDon AS t
JOIN dbo.CHI_NHANH AS cn ON cn.MaCN = t.MaCN
GROUP BY cn.MaCN, cn.TenCN
ORDER BY TongDoanhThu DESC;
GO

/* --- 3D. Phạm vi 12 tháng, toàn hệ thống (2025-12-12 .. 2026-12-11) --- */
PRINT N'=== [3D-1] KB6 SUMMARY — 12 months, all branches ===';
SELECT cn.MaCN, cn.TenCN, SUM(th.SoHoaDon) AS TongHD,
       SUM(th.DoanhThuSP) AS DTSP, SUM(th.DoanhThuGoi) AS DTGoi,
       SUM(th.DoanhThuSP + th.DoanhThuGoi) AS TongDoanhThu
FROM dbo.TH_DOANH_THU_NGAY AS th
JOIN dbo.CHI_NHANH AS cn ON cn.MaCN = th.MaCN
WHERE th.Ngay BETWEEN '2025-12-12' AND '2026-12-11'
GROUP BY cn.MaCN, cn.TenCN
ORDER BY TongDoanhThu DESC;
GO

PRINT N'=== [3D-2] KB6 SOURCE — 12 months, all branches ===';
DECLARE @K3d_Tu  DATETIME2(0) = '2025-12-12T00:00:00';
DECLARE @K3d_Den DATETIME2(0) = '2026-12-12T00:00:00';

WITH SuKien AS (
    SELECT h.MaHD, h.MaCN, CONVERT(DATE, h.NgayThanhToan) AS Ngay, 1 AS Dau
    FROM dbo.HOA_DON AS h
    WHERE h.NgayThanhToan >= @K3d_Tu AND h.NgayThanhToan < @K3d_Den
    UNION ALL
    SELECT h.MaHD, h.MaCN, CONVERT(DATE, h.NgayHuy) AS Ngay, -1 AS Dau
    FROM dbo.HOA_DON AS h
    WHERE h.NgayThanhToan IS NOT NULL
      AND h.NgayHuy >= @K3d_Tu AND h.NgayHuy < @K3d_Den
),
TheoHoaDon AS (
    SELECT s.MaHD, s.MaCN, s.Ngay, s.Dau,
           SUM(CASE WHEN d.LoaiDong = 'SP'  THEN CAST(d.SoLuong AS BIGINT) * d.DonGiaChot - d.GiamGiaDong ELSE 0 END) AS DTSP,
           SUM(CASE WHEN d.LoaiDong = 'GOI' THEN CAST(d.SoLuong AS BIGINT) * d.DonGiaChot - d.GiamGiaDong ELSE 0 END) AS DTGoi
    FROM SuKien AS s
    JOIN dbo.CHI_TIET_HOA_DON AS d ON d.MaHD = s.MaHD
    GROUP BY s.MaHD, s.MaCN, s.Ngay, s.Dau
)
SELECT cn.MaCN, cn.TenCN,
       SUM(t.Dau) AS TongHD,
       CAST(SUM(t.Dau * t.DTSP) AS DECIMAL(18, 2))  AS DTSP,
       CAST(SUM(t.Dau * t.DTGoi) AS DECIMAL(18, 2)) AS DTGoi,
       CAST(SUM(t.Dau * (t.DTSP + t.DTGoi)) AS DECIMAL(18, 2)) AS TongDoanhThu
FROM TheoHoaDon AS t
JOIN dbo.CHI_NHANH AS cn ON cn.MaCN = t.MaCN
GROUP BY cn.MaCN, cn.TenCN
ORDER BY TongDoanhThu DESC;
GO

/* --- 3E. Đo trực tiếp qua SP usp_BaoCao_DoanhThuNgay (2 chế độ) --- */
PRINT N'=== [3E-1] KB6-SP SUMMARY — CN01, 2026-11 ===';
EXEC dbo.usp_BaoCao_DoanhThuNgay
    @MaCN = 'CN01', @TuNgay = '2026-11-01', @DenNgay = '2026-11-30', @CheDoNguon = 'SUMMARY';
GO

PRINT N'=== [3E-2] KB6-SP SOURCE — CN01, 2026-11 ===';
EXEC dbo.usp_BaoCao_DoanhThuNgay
    @MaCN = 'CN01', @TuNgay = '2026-11-01', @DenNgay = '2026-11-30', @CheDoNguon = 'SOURCE';
GO

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO


/* ============================================================================
   KHỐI 4 — KIỂM THỬ NGHIỆP VỤ TỰ ĐỘNG (FL-05, FL-06, FL-07)
   - Mọi thao tác ghi đều chạy trong BEGIN TRAN ... ROLLBACK TRAN để giữ sạch
     dữ liệu benchmark 6.42M dòng CHECK_IN.
   - Bảng #TestResults in tổng hợp PASS / FAIL cho từng ca kiểm thử.
   ============================================================================ */
PRINT N'=== [KHỐI 4] BẮT ĐẦU KIỂM THỬ NGHIỆP VỤ FL-05 / FL-06 / FL-07 ===';
SET NOCOUNT ON;

DECLARE @TestResults TABLE (
    TestID   VARCHAR(10)   NOT NULL,
    TestName NVARCHAR(120) NOT NULL,
    Status   VARCHAR(4)    NOT NULL,
    Detail   NVARCHAR(250) NOT NULL
);

/* --- [T4.1] FL-05: Ca biên giờ vào (=), giờ ra (=) và lượt mở từ hôm trước --- */
BEGIN TRY
    BEGIN TRANSACTION;

    -- Tạo chi nhánh tạm CN99 + cổng TB9999 để cô lập hoàn toàn dữ liệu test
    EXEC dbo.usp_ChiNhanh_TaoMoi
        @MaCN = 'CN99', @TenCN = N'CN Test FL05', @DiaChi = N'1 Test Street',
        @SDT = '02855559999', @GioMoCua = '06:00:00', @GioDongCua = '22:00:00',
        @SucChua = 100, @DanhSachMaDV = 'GYM';
    INSERT INTO dbo.CONG_QUET (MaCN, MaThietBi, MaDV) VALUES ('CN99', 'TB9999', 'GYM');

    -- Lấy 3 hội viên không có lượt check-in mở kèm gói hợp lệ có sẵn (lọc 2 ngày gần nhất để Seek nhanh)
    DECLARE @HV1 CHAR(10), @GM1 CHAR(10), @HV2 CHAR(10), @GM2 CHAR(10), @HV3 CHAR(10), @GM3 CHAR(10);
    ;WITH UngVien AS (
        SELECT c.MaHV, MIN(c.MaGoiDaMua) AS MaGoiDaMua,
               ROW_NUMBER() OVER (ORDER BY c.MaHV) AS rn
        FROM dbo.CHECK_IN AS c
        WHERE c.ThoiGianVao >= '2026-12-10T00:00:00'
          AND NOT EXISTS (SELECT 1 FROM dbo.CHECK_IN AS o WHERE o.MaHV = c.MaHV AND o.ThoiGianRa IS NULL)
        GROUP BY c.MaHV
    )
    SELECT @HV1 = MAX(CASE WHEN rn = 1 THEN MaHV END), @GM1 = MAX(CASE WHEN rn = 1 THEN MaGoiDaMua END),
           @HV2 = MAX(CASE WHEN rn = 2 THEN MaHV END), @GM2 = MAX(CASE WHEN rn = 2 THEN MaGoiDaMua END),
           @HV3 = MAX(CASE WHEN rn = 3 THEN MaHV END), @GM3 = MAX(CASE WHEN rn = 3 THEN MaGoiDaMua END)
    FROM UngVien WHERE rn <= 3;

    -- Visit A: vào ĐÚNG 08:00, ra 09:00 -> tính ở 08:00, loại ở 09:00
    -- Visit B: vào 07:30, ra ĐÚNG 08:00 -> loại ở 08:00 và 09:00
    -- Visit C: vào hôm trước 2026-12-19 21:00, chưa check-out -> tính ở cả 08:00 và 09:00
    INSERT INTO dbo.CHECK_IN (MaCheckIn, MaHV, MaCN, MaGoiDaMua, MaThietBi, ThoiGianVao, ThoiGianRa)
    VALUES
        ('CI99999901', @HV1, 'CN99', @GM1, 'TB9999', '2026-12-20T08:00:00', '2026-12-20T09:00:00'),
        ('CI99999902', @HV2, 'CN99', @GM2, 'TB9999', '2026-12-20T07:30:00', '2026-12-20T08:00:00'),
        ('CI99999903', @HV3, 'CN99', @GM3, 'TB9999', '2026-12-19T21:00:00', NULL);

    DECLARE @FL05Out TABLE (
        MaCN CHAR(4), TenCN NVARCHAR(100), NgayBaoCao DATE, Gio TINYINT,
        MocThoiGian DATETIME2(0), SoHoiVienHienDien INT, SucChuaToiDa SMALLINT,
        TyLeLapDayPhanTram DECIMAL(6, 2)
    );
    INSERT INTO @FL05Out EXEC dbo.usp_BaoCao_LapDayTheoGio @MaCN = 'CN99', @NgayBaoCao = '2026-12-20';

    DECLARE @RowCnt INT = (SELECT COUNT(*) FROM @FL05Out);
    DECLARE @H8 INT     = (SELECT SoHoiVienHienDien FROM @FL05Out WHERE Gio = 8);
    DECLARE @H9 INT     = (SELECT SoHoiVienHienDien FROM @FL05Out WHERE Gio = 9);
    DECLARE @Pct8 DECIMAL(6,2) = (SELECT TyLeLapDayPhanTram FROM @FL05Out WHERE Gio = 8);

    IF @RowCnt = 16 AND @H8 = 2 AND @H9 = 1 AND @Pct8 = 2.00
        INSERT INTO @TestResults VALUES ('T4.1', N'FL-05: 16 mốc giờ, biên vào/ra đúng giờ & lượt mở ngày trước', 'PASS',
            CONCAT(N'Rows=', @RowCnt, N', 08h=', @H8, N' (', @Pct8, N'%), 09h=', @H9));
    ELSE
        INSERT INTO @TestResults VALUES ('T4.1', N'FL-05: 16 mốc giờ, biên vào/ra đúng giờ & lượt mở ngày trước', 'FAIL',
            CONCAT(N'Expected 16/2/1/2.00, got Rows=', @RowCnt, N', 08h=', @H8, N', 09h=', @H9, N', pct8=', @Pct8));

    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT INTO @TestResults VALUES ('T4.1', N'FL-05: 16 mốc giờ, biên vào/ra đúng giờ & lượt mở ngày trước', 'FAIL', ERROR_MESSAGE());
END CATCH;

/* --- [T4.2] FL-06: Protected Repair khôi phục dòng lệch & chạy lặp idempotent --- */
BEGIN TRY
    BEGIN TRANSACTION;

    DECLARE @OrigSP DECIMAL(12,2), @OrigGoi DECIMAL(12,2), @OrigHD INT;
    SELECT @OrigSP = DoanhThuSP, @OrigGoi = DoanhThuGoi, @OrigHD = SoHoaDon
    FROM dbo.TH_DOANH_THU_NGAY WHERE MaCN = 'CN01' AND Ngay = '2026-12-09';

    -- Giả lập lệch số liệu trên bảng tổng hợp
    UPDATE dbo.TH_DOANH_THU_NGAY
    SET DoanhThuSP = 0, DoanhThuGoi = 0, SoHoaDon = 0
    WHERE MaCN = 'CN01' AND Ngay = '2026-12-09';

    DECLARE @Rep1 TABLE (
        MaCN CHAR(4), NgayDoiSoat DATE, TrangThaiXuLy VARCHAR(15),
        SoHoaDonCu INT, SoHoaDonMoi INT,
        DoanhThuSPCu DECIMAL(12,2), DoanhThuSPMoi DECIMAL(12,2),
        DoanhThuGoiCu DECIMAL(12,2), DoanhThuGoiMoi DECIMAL(12,2)
    );
    DECLARE @Rep2 TABLE (
        MaCN CHAR(4), NgayDoiSoat DATE, TrangThaiXuLy VARCHAR(15),
        SoHoaDonCu INT, SoHoaDonMoi INT,
        DoanhThuSPCu DECIMAL(12,2), DoanhThuSPMoi DECIMAL(12,2),
        DoanhThuGoiCu DECIMAL(12,2), DoanhThuGoiMoi DECIMAL(12,2)
    );

    INSERT INTO @Rep1 EXEC dbo.usp_DoiSoat_DoanhThuNgay @MaCN = 'CN01', @NgayDoiSoat = '2026-12-09';
    INSERT INTO @Rep2 EXEC dbo.usp_DoiSoat_DoanhThuNgay @MaCN = 'CN01', @NgayDoiSoat = '2026-12-09';

    DECLARE @St1 VARCHAR(15) = (SELECT TrangThaiXuLy FROM @Rep1);
    DECLARE @St2 VARCHAR(15) = (SELECT TrangThaiXuLy FROM @Rep2);
    DECLARE @NewSP DECIMAL(12,2)  = (SELECT DoanhThuSP FROM dbo.TH_DOANH_THU_NGAY WHERE MaCN = 'CN01' AND Ngay = '2026-12-09');
    DECLARE @NewGoi DECIMAL(12,2) = (SELECT DoanhThuGoi FROM dbo.TH_DOANH_THU_NGAY WHERE MaCN = 'CN01' AND Ngay = '2026-12-09');
    DECLARE @NewHD INT            = (SELECT SoHoaDon FROM dbo.TH_DOANH_THU_NGAY WHERE MaCN = 'CN01' AND Ngay = '2026-12-09');

    IF @St1 = 'UPDATED' AND @St2 = 'NO_CHANGE' AND @NewSP = @OrigSP AND @NewGoi = @OrigGoi AND @NewHD = @OrigHD
        INSERT INTO @TestResults VALUES ('T4.2', N'FL-06: Đối soát khôi phục đúng & chạy lần 2 idempotent (NO_CHANGE)', 'PASS',
            CONCAT(N'Run1=', @St1, N', Run2=', @St2, N', HD=', @NewHD));
    ELSE
        INSERT INTO @TestResults VALUES ('T4.2', N'FL-06: Đối soát khôi phục đúng & chạy lần 2 idempotent (NO_CHANGE)', 'FAIL',
            CONCAT(N'Run1=', @St1, N', Run2=', @St2));

    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT INTO @TestResults VALUES ('T4.2', N'FL-06: Đối soát khôi phục đúng & chạy lần 2 idempotent (NO_CHANGE)', 'FAIL', ERROR_MESSAGE());
END CATCH;

/* --- [T4.3] FL-07: Tạo CN mới khởi tạo đủ dịch vụ & TON_KHO = 0 (BR 7) --- */
BEGIN TRY
    BEGIN TRANSACTION;

    DECLARE @OnSaleCnt INT = (SELECT COUNT(*) FROM dbo.SAN_PHAM WHERE TrangThai = N'Đang bán');
    EXEC dbo.usp_ChiNhanh_TaoMoi
        @MaCN = 'CN98', @TenCN = N'CN Test BR7', @DiaChi = N'2 Test Street',
        @SDT = '+84901234567', @GioMoCua = '06:00:00', @GioDongCua = '22:00:00',
        @SucChua = 150, @DanhSachMaDV = 'GYM,SPA';

    DECLARE @DvCnt INT = (SELECT COUNT(*) FROM dbo.CHI_NHANH_DICH_VU WHERE MaCN = 'CN98');
    DECLARE @TkCnt INT = (SELECT COUNT(*) FROM dbo.TON_KHO WHERE MaCN = 'CN98' AND SoLuongTon = 0);

    IF @DvCnt = 2 AND @TkCnt = @OnSaleCnt
        INSERT INTO @TestResults VALUES ('T4.3', N'FL-07: Tạo CN mới đủ CHI_NHANH_DICH_VU & TON_KHO=0 (BR 7)', 'PASS',
            CONCAT(N'DV=', @DvCnt, N', TON_KHO=0: ', @TkCnt, N'/', @OnSaleCnt));
    ELSE
        INSERT INTO @TestResults VALUES ('T4.3', N'FL-07: Tạo CN mới đủ CHI_NHANH_DICH_VU & TON_KHO=0 (BR 7)', 'FAIL',
            CONCAT(N'DV=', @DvCnt, N', TON_KHO=0: ', @TkCnt, N'/', @OnSaleCnt));

    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT INTO @TestResults VALUES ('T4.3', N'FL-07: Tạo CN mới đủ CHI_NHANH_DICH_VU & TON_KHO=0 (BR 7)', 'FAIL', ERROR_MESSAGE());
END CATCH;

/* --- [T4.4] FL-07: Từ chối tạo chi nhánh khi SDT sai định dạng (THROW 50703) --- */
BEGIN TRY
    BEGIN TRANSACTION;
    EXEC dbo.usp_ChiNhanh_TaoMoi
        @MaCN = 'CN97', @TenCN = N'CN Bad Phone', @DiaChi = N'3 Test Street',
        @SDT = 'abc123', @GioMoCua = '06:00:00', @GioDongCua = '22:00:00',
        @SucChua = 100, @DanhSachMaDV = 'GYM';
    ROLLBACK TRANSACTION;
    INSERT INTO @TestResults VALUES ('T4.4', N'FL-07: Chặn tạo CN khi SDT sai định dạng (50703)', 'FAIL', N'Không ném lỗi như kỳ vọng.');
END TRY
BEGIN CATCH
    DECLARE @Err44 INT = ERROR_NUMBER();
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    IF @Err44 = 50703
        INSERT INTO @TestResults VALUES ('T4.4', N'FL-07: Chặn tạo CN khi SDT sai định dạng (50703)', 'PASS', CONCAT(N'Error=', @Err44));
    ELSE
        INSERT INTO @TestResults VALUES ('T4.4', N'FL-07: Chặn tạo CN khi SDT sai định dạng (50703)', 'FAIL', CONCAT(N'Unexpected Error=', @Err44, N': ', ERROR_MESSAGE()));
END CATCH;

/* --- [T4.5] FL-07: Thêm & gỡ dịch vụ không gắn cổng quét thành công --- */
BEGIN TRY
    BEGIN TRANSACTION;
    EXEC dbo.usp_ChiNhanh_TaoMoi
        @MaCN = 'CN96', @TenCN = N'CN Test Service', @DiaChi = N'4 Test Street',
        @SDT = '02855558888', @GioMoCua = '06:00:00', @GioDongCua = '22:00:00',
        @SucChua = 100, @DanhSachMaDV = 'GYM';

    EXEC dbo.usp_ChiNhanh_CapNhatThongTinVaDichVu @MaCN = 'CN96', @HanhDongDV = 'ADD', @MaDV = 'YOGA';
    DECLARE @AfterAdd INT = (SELECT COUNT(*) FROM dbo.CHI_NHANH_DICH_VU WHERE MaCN = 'CN96' AND MaDV = 'YOGA');
    EXEC dbo.usp_ChiNhanh_CapNhatThongTinVaDichVu @MaCN = 'CN96', @HanhDongDV = 'REMOVE', @MaDV = 'YOGA';
    DECLARE @AfterRem INT = (SELECT COUNT(*) FROM dbo.CHI_NHANH_DICH_VU WHERE MaCN = 'CN96' AND MaDV = 'YOGA');

    IF @AfterAdd = 1 AND @AfterRem = 0
        INSERT INTO @TestResults VALUES ('T4.5', N'FL-07: Thêm & gỡ dịch vụ chưa gắn cổng thành công', 'PASS', N'Add=1, Remove=0');
    ELSE
        INSERT INTO @TestResults VALUES ('T4.5', N'FL-07: Thêm & gỡ dịch vụ chưa gắn cổng thành công', 'FAIL', CONCAT(N'Add=', @AfterAdd, N', Remove=', @AfterRem));

    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT INTO @TestResults VALUES ('T4.5', N'FL-07: Thêm & gỡ dịch vụ chưa gắn cổng thành công', 'FAIL', ERROR_MESSAGE());
END CATCH;

/* --- [T4.6] FL-07: Chặn gỡ dịch vụ đang còn CONG_QUET tham chiếu (THROW 50005) --- */
BEGIN TRY
    BEGIN TRANSACTION;
    EXEC dbo.usp_ChiNhanh_CapNhatThongTinVaDichVu @MaCN = 'CN01', @HanhDongDV = 'REMOVE', @MaDV = 'GYM';
    ROLLBACK TRANSACTION;
    INSERT INTO @TestResults VALUES ('T4.6', N'FL-07: Chặn gỡ dịch vụ còn CONG_QUET tham chiếu (50005)', 'FAIL', N'Không ném lỗi như kỳ vọng.');
END TRY
BEGIN CATCH
    DECLARE @Err46 INT = ERROR_NUMBER();
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    IF @Err46 = 50005
        INSERT INTO @TestResults VALUES ('T4.6', N'FL-07: Chặn gỡ dịch vụ còn CONG_QUET tham chiếu (50005)', 'PASS', CONCAT(N'Error=', @Err46));
    ELSE
        INSERT INTO @TestResults VALUES ('T4.6', N'FL-07: Chặn gỡ dịch vụ còn CONG_QUET tham chiếu (50005)', 'FAIL', CONCAT(N'Unexpected Error=', @Err46, N': ', ERROR_MESSAGE()));
END CATCH;

/* --- [T4.7] FL-07: Chặn đổi trạng thái Tạm ngưng khi còn gói riêng hiệu lực / check-in mở (BR 37) --- */
BEGIN TRY
    BEGIN TRANSACTION;
    EXEC dbo.usp_ChiNhanh_DoiTrangThai @MaCN = 'CN01', @TrangThaiMoi = N'Tạm ngưng';
    ROLLBACK TRANSACTION;
    INSERT INTO @TestResults VALUES ('T4.7', N'FL-07: Chặn Tạm ngưng khi vi phạm BR 37 (50718/50719/50720)', 'FAIL', N'Không ném lỗi như kỳ vọng.');
END TRY
BEGIN CATCH
    DECLARE @Err47 INT = ERROR_NUMBER();
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    IF @Err47 IN (50718, 50719, 50720)
        INSERT INTO @TestResults VALUES ('T4.7', N'FL-07: Chặn Tạm ngưng khi vi phạm BR 37 (50718/50719/50720)', 'PASS', CONCAT(N'Error=', @Err47));
    ELSE
        INSERT INTO @TestResults VALUES ('T4.7', N'FL-07: Chặn Tạm ngưng khi vi phạm BR 37 (50718/50719/50720)', 'FAIL', CONCAT(N'Unexpected Error=', @Err47, N': ', ERROR_MESSAGE()));
END CATCH;

/* --- [T4.8] FL-07: Gói quá hạn không chặn Tạm ngưng; gói Chưa kích hoạt có chặn (50718) --- */
BEGIN TRY
    BEGIN TRANSACTION;

    EXEC dbo.usp_ChiNhanh_TaoMoi
        @MaCN = 'CN95', @TenCN = N'CN Test Expiry Guard', @DiaChi = N'5 Test Street',
        @SDT = '02855559999', @GioMoCua = '06:00:00', @GioDongCua = '22:00:00',
        @SucChua = 80, @DanhSachMaDV = 'SPA';

    DECLARE @NV95 CHAR(7) = (SELECT TOP (1) MaNV FROM dbo.NHAN_VIEN);
    DECLARE @HV95 CHAR(10) = (SELECT TOP (1) MaHV FROM dbo.HOI_VIEN);
    DECLARE @SpaGoi VARCHAR(10) = (SELECT TOP (1) MaGoi FROM dbo.GOI_DICH_VU WHERE MaDV = 'SPA' AND SoBuoi IS NOT NULL);

    -- Tạo 1 hóa đơn với 1 gói SPA đã quá hạn (TrangThai còn Đang hiệu lực nhưng NgayHetHan < hiện tại)
    INSERT INTO dbo.HOA_DON (MaHD, MaCN, MaNVLap, MaHV, NgayLap, TrangThai, HinhThucThanhToan, NgayThanhToan, TongTien, GiamGia)
    VALUES ('HD99999501', 'CN95', @NV95, @HV95, '2025-01-01T08:00:00', N'Đã thanh toán', N'Tiền mặt', '2025-01-01T08:00:00', 500000, 0);

    INSERT INTO dbo.CHI_TIET_HOA_DON (MaHD, MaDong, LoaiDong, MaGoi, DonGiaChot, SoLuong, GiamGiaDong)
    VALUES ('HD99999501', 1, 'GOI', @SpaGoi, 500000, 1, 0);

    INSERT INTO dbo.GOI_DA_MUA (MaGoiDaMua, MaGoi, MaHD, MaDong, MaCNApDung, NgayKichHoat, NgayHetHan, SoBuoiConLai, TrangThai)
    VALUES ('GM99999501', @SpaGoi, 'HD99999501', 1, 'CN95', '2025-01-02T08:00:00', '2025-04-02T08:00:00', 1, N'Đang hiệu lực');

    -- Gói quá hạn không được chặn Tạm ngưng
    EXEC dbo.usp_ChiNhanh_DoiTrangThai @MaCN = 'CN95', @TrangThaiMoi = N'Tạm ngưng';
    DECLARE @StAfterExpired NVARCHAR(20) = (SELECT TrangThai FROM dbo.CHI_NHANH WHERE MaCN = 'CN95');

    -- Mở lại và thêm 1 gói Chưa kích hoạt gắn CN95 -> phải chặn với lỗi 50718
    EXEC dbo.usp_ChiNhanh_DoiTrangThai @MaCN = 'CN95', @TrangThaiMoi = N'Đang hoạt động';

    INSERT INTO dbo.HOA_DON (MaHD, MaCN, MaNVLap, MaHV, NgayLap, TrangThai, HinhThucThanhToan, NgayThanhToan, TongTien, GiamGia)
    VALUES ('HD99999502', 'CN95', @NV95, @HV95, SYSDATETIME(), N'Đã thanh toán', N'Tiền mặt', SYSDATETIME(), 500000, 0);

    INSERT INTO dbo.CHI_TIET_HOA_DON (MaHD, MaDong, LoaiDong, MaGoi, DonGiaChot, SoLuong, GiamGiaDong)
    VALUES ('HD99999502', 1, 'GOI', @SpaGoi, 500000, 1, 0);

    INSERT INTO dbo.GOI_DA_MUA (MaGoiDaMua, MaGoi, MaHD, MaDong, MaCNApDung, NgayKichHoat, NgayHetHan, SoBuoiConLai, TrangThai)
    VALUES ('GM99999502', @SpaGoi, 'HD99999502', 1, 'CN95', NULL, DATEADD(MONTH, 3, SYSDATETIME()), 1, N'Chưa kích hoạt');

    DECLARE @Err48 INT = 0;
    BEGIN TRY
        EXEC dbo.usp_ChiNhanh_DoiTrangThai @MaCN = 'CN95', @TrangThaiMoi = N'Tạm ngưng';
    END TRY
    BEGIN CATCH
        SET @Err48 = ERROR_NUMBER();
    END CATCH;

    IF @StAfterExpired = N'Tạm ngưng' AND @Err48 = 50718
        INSERT INTO @TestResults VALUES ('T4.8', N'FL-07: Gói quá hạn không chặn; gói Chưa kích hoạt chặn (50718)', 'PASS', N'ExpiredAllowed=YES, InactiveBlocked=50718');
    ELSE
        INSERT INTO @TestResults VALUES ('T4.8', N'FL-07: Gói quá hạn không chặn; gói Chưa kích hoạt chặn (50718)', 'FAIL',
            CONCAT(N'StAfterExpired=', COALESCE(@StAfterExpired, N'NULL'), N', Err48=', @Err48));

    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT INTO @TestResults VALUES ('T4.8', N'FL-07: Gói quá hạn không chặn; gói Chưa kích hoạt chặn (50718)', 'FAIL', ERROR_MESSAGE());
END CATCH;

SELECT TestID, TestName, Status, Detail FROM @TestResults ORDER BY TestID;
SELECT COUNT(*) AS TotalTests,
       SUM(CASE WHEN Status = 'PASS' THEN 1 ELSE 0 END) AS Passed,
       SUM(CASE WHEN Status = 'FAIL' THEN 1 ELSE 0 END) AS Failed
FROM @TestResults;
GO
