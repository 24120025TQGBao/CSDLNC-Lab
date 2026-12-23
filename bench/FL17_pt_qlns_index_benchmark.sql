-- ============================================================================
-- FL-17: PT & HR Index Benchmark (KB3.1, KB3.2, KB4.1, KB4.2, KB4.3*, Write Penalty)
-- Owner: Thư
-- Target DBs:
--   * FitLifeHub (Baseline: db/01_schema.sql; Tuned: + db/04_indexes_pt_qlns.sql [I3])
--   * (Tùy chọn đối chứng) FitLifeHubPartitioned — LICH_HEN_PT giữ nguyên khối nên
--     kết quả Baseline/Tuned trên 2 DB tương đương nhau.
--
-- Cách chạy trên SSMS (mở trực tiếp, KHÔNG cần bật SQLCMD Mode):
--   1. Kết nối vào FitLifeHub (đã nạp bộ benchmark: 160.061 dòng LICH_HEN_PT).
--   2. Bật "Include Actual Execution Plan" (Ctrl+M).
--   3. Chạy lần 1 ở cấu hình BASELINE (chưa có IX_LICH_HEN_PT_HoanThanh_NgayGioTap):
--        - Ghi lại tab Messages (STATISTICS IO logical reads, STATISTICS TIME CPU/elapsed ms).
--        - Chạy 2 lần liên tiếp và ghi số đo lần 2 cho warm-cache (muốn đo cold-cache
--          trên máy dev thì bỏ comment cặp CHECKPOINT; DBCC DROPCLEANBUFFERS;).
--        - Lưu Execution Plan vào bench/plans/FL17_Baseline_<query>.sqlplan.
--   4. Cài đặt Nonclustered Index I3 bằng db/04_indexes_pt_qlns.sql, rồi chạy lại
--      script này ở cấu hình TUNED và lưu bench/plans/FL17_Tuned_<query>.sqlplan.
-- ============================================================================

SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;
SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

/* ============================================================================
   0. Index Footprint trên các bảng thuộc phân hệ PT & QLNS (không tính IO/TIME)
   ============================================================================ */
PRINT N'=== [0] Index footprint on LICH_HEN_PT, NHAN_VIEN, LICH_SU_CONG_TAC, GOI_DA_MUA, CHI_TIET_HOA_DON ===';
SELECT
    OBJECT_NAME(i.object_id) AS TableName,
    i.name                   AS IndexName,
    i.type_desc              AS IndexType,
    i.is_unique              AS IsUnique,
    i.has_filter             AS IsFiltered,
    i.filter_definition      AS FilterDefinition,
    SUM(ps.row_count)        AS TotalRows,
    CAST(SUM(ps.used_page_count) * 8.0 / 1024 AS DECIMAL(10, 2)) AS UsedMB
FROM sys.indexes AS i
JOIN sys.dm_db_partition_stats AS ps
    ON ps.object_id = i.object_id AND ps.index_id = i.index_id
WHERE i.object_id IN (
    OBJECT_ID(N'dbo.LICH_HEN_PT'),
    OBJECT_ID(N'dbo.NHAN_VIEN'),
    OBJECT_ID(N'dbo.LICH_SU_CONG_TAC'),
    OBJECT_ID(N'dbo.GOI_DA_MUA'),
    OBJECT_ID(N'dbo.CHI_TIET_HOA_DON')
)
  AND i.index_id > 0
GROUP BY i.object_id, i.name, i.type_desc, i.is_unique, i.has_filter, i.filter_definition
ORDER BY TableName, IndexName;
GO

/* ============================================================================
   1. KB3.1 — Kiểm tra chống đặt trùng PT & Hội viên (2 Filtered Unique Indexes)
   Kỳ vọng ở CẢ Baseline và Tuned:
     * Câu 1a: Index Seek trực tiếp UX_LICH_HEN_PT_CaHLV (~2–3 logical reads)
     * Câu 1b: Index Seek trực tiếp UX_LICH_HEN_PT_CaHoiVien (~2–3 logical reads)
   ============================================================================ */
SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
DECLARE @KB31_MaPT CHAR(7)      = (SELECT TOP (1) MaPT FROM dbo.LICH_HEN_PT WHERE TrangThai = N'Đã đặt' ORDER BY NgayGioTap);
DECLARE @KB31_Slot DATETIME2(0) = (SELECT TOP (1) NgayGioTap FROM dbo.LICH_HEN_PT WHERE MaPT = @KB31_MaPT AND TrangThai = N'Đã đặt' ORDER BY NgayGioTap);

PRINT N'=== [1a] KB3.1 — EXISTS trùng lịch HLV (UX_LICH_HEN_PT_CaHLV) ===';
SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT CASE WHEN EXISTS (
    SELECT 1
    FROM dbo.LICH_HEN_PT
    WHERE MaPT = @KB31_MaPT
      AND NgayGioTap = @KB31_Slot
      AND TrangThai = N'Đã đặt'
) THEN 1 ELSE 0 END AS TrungHLV;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
DECLARE @KB31_MaHV  CHAR(10)     = (SELECT TOP (1) MaHV FROM dbo.LICH_HEN_PT WHERE TrangThai = N'Đã đặt' ORDER BY NgayGioTap);
DECLARE @KB31_Slot2 DATETIME2(0) = (SELECT TOP (1) NgayGioTap FROM dbo.LICH_HEN_PT WHERE MaHV = @KB31_MaHV AND TrangThai = N'Đã đặt' ORDER BY NgayGioTap);

PRINT N'=== [1b] KB3.1 — EXISTS trùng lịch Hội viên (UX_LICH_HEN_PT_CaHoiVien) ===';
SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT CASE WHEN EXISTS (
    SELECT 1
    FROM dbo.LICH_HEN_PT
    WHERE MaHV = @KB31_MaHV
      AND NgayGioTap = @KB31_Slot2
      AND TrangThai = N'Đã đặt'
) THEN 1 ELSE 0 END AS TrungHoiVien;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

/* ============================================================================
   2. KB4.1 — Tính hoa hồng & tổng thu nhập tháng PT (TARGET CHÍNH CỦA I3)
   Tháng đo: 11/2026 (2026-11-01 <= NgayGioTap < 2026-12-01, ~10k–13k buổi hoàn thành)
   Kỳ vọng:
     * Baseline: Clustered Index Scan trên PK_LICH_HEN_PT (160.061 dòng)
     * Tuned   : Filtered Covering Index Seek trên IX_LICH_HEN_PT_HoanThanh_NgayGioTap
                 (0 Key Lookup vào LICH_HEN_PT, giảm ~85–92% logical reads trên LICH_HEN_PT)
   ============================================================================ */
-- (Tùy chọn cold-cache trên máy dev): CHECKPOINT; DBCC DROPCLEANBUFFERS;
DECLARE @KB41_Tu  DATETIME2(0) = '2026-11-01T00:00:00';
DECLARE @KB41_Den DATETIME2(0) = '2026-12-01T00:00:00';

PRINT N'=== [2a] KB4.1 — Truy vấn tổng hợp hoa hồng tháng 11/2026 (Target: I3) ===';
SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT lh.MaPT,
       lh.MaCN,
       COUNT(*) AS SoBuoiCN,
       SUM(
           CAST(
               0.30 * (CAST(ct.SoLuong AS BIGINT) * ct.DonGiaChot - ct.GiamGiaDong) / gdv.SoBuoi
               AS DECIMAL(19, 2)
           )
       ) AS HoaHongCN
FROM dbo.LICH_HEN_PT AS lh
JOIN dbo.GOI_DA_MUA AS gdm      ON gdm.MaGoiDaMua = lh.MaGoiDaMua
JOIN dbo.GOI_DICH_VU AS gdv     ON gdv.MaGoi = gdm.MaGoi
JOIN dbo.CHI_TIET_HOA_DON AS ct ON ct.MaHD = gdm.MaHD AND ct.MaDong = gdm.MaDong
WHERE lh.TrangThai = N'Đã hoàn thành'
  AND lh.NgayGioTap >= @KB41_Tu
  AND lh.NgayGioTap <  @KB41_Den
GROUP BY lh.MaPT, lh.MaCN
ORDER BY lh.MaPT, lh.MaCN;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

IF OBJECT_ID(N'dbo.usp_PT_TinhHoaHongThang', N'P') IS NOT NULL
BEGIN
    PRINT N'=== [2b] KB4.1 (E2E SP) — EXEC dbo.usp_PT_TinhHoaHongThang (2026, 11) ===';
    SET STATISTICS IO ON;
    SET STATISTICS TIME ON;
    EXEC dbo.usp_PT_TinhHoaHongThang @Nam = 2026, @Thang = 11;
    SET STATISTICS IO OFF;
    SET STATISTICS TIME OFF;
END
ELSE
    PRINT N'SKIP [2b]: Chưa nạp db/02_procs_pt_qlns.sql.';
GO

/* ============================================================================
   3. KB4.3* — Đối soát lịch sử công tác & chi nhánh buổi tập PT (TARGET CỦA I3)
   Kỳ vọng:
     * Baseline: Clustered Index Scan trên PK_LICH_HEN_PT (160.061 dòng)
     * Tuned   : Filtered Covering Index Seek trên IX_LICH_HEN_PT_HoanThanh_NgayGioTap
                 (0 Key Lookup vào LICH_HEN_PT), trả về 0 dòng sai lệch
   ============================================================================ */
DECLARE @KB43_Tu  DATETIME2(0) = '2026-11-01T00:00:00';
DECLARE @KB43_Den DATETIME2(0) = '2026-12-01T00:00:00';

PRINT N'=== [3a] KB4.3* — Truy vấn đối soát lịch sử công tác tháng 11/2026 (Target: I3) ===';
SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT lh.MaLichHen,
       lh.MaPT,
       nv.HoTen,
       lh.NgayGioTap,
       lh.MaCN AS MaCN_LichHen,
       ls.MaCN AS MaCN_CongTac,
       ls.TuLuc,
       ls.DenLuc
FROM dbo.LICH_HEN_PT AS lh
JOIN dbo.NHAN_VIEN AS nv ON nv.MaNV = lh.MaPT
LEFT JOIN dbo.LICH_SU_CONG_TAC AS ls
       ON ls.MaNV = lh.MaPT
      AND lh.NgayGioTap >= ls.TuLuc
      AND (ls.DenLuc IS NULL OR lh.NgayGioTap < ls.DenLuc)
WHERE lh.TrangThai = N'Đã hoàn thành'
  AND lh.NgayGioTap >= @KB43_Tu
  AND lh.NgayGioTap <  @KB43_Den
  AND (ls.MaCN IS NULL OR ls.MaCN <> lh.MaCN)
ORDER BY lh.MaPT, lh.NgayGioTap;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

IF OBJECT_ID(N'dbo.usp_PT_DoiSoatLichSuCongTac', N'P') IS NOT NULL
BEGIN
    PRINT N'=== [3b] KB4.3* (E2E SP) — EXEC dbo.usp_PT_DoiSoatLichSuCongTac (2026, 11) ===';
    SET STATISTICS IO ON;
    SET STATISTICS TIME ON;
    EXEC dbo.usp_PT_DoiSoatLichSuCongTac @Nam = 2026, @Thang = 11;
    SET STATISTICS IO OFF;
    SET STATISTICS TIME OFF;
END
ELSE
    PRINT N'SKIP [3b]: Chưa nạp db/02_procs_pt_qlns.sql.';
GO

/* ============================================================================
   4. KB4.2 — Kiểm tra lịch Đã đặt tương lai của HLV trước khi điều chuyển
   Kỳ vọng ở CẢ Baseline và Tuned:
     * Index Seek trực tiếp UX_LICH_HEN_PT_CaHLV theo (MaPT, NgayGioTap >= @Moc)
   ============================================================================ */
SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
DECLARE @KB42_MaPT CHAR(7)      = (SELECT TOP (1) MaPT FROM dbo.LICH_HEN_PT WHERE TrangThai = N'Đã đặt' ORDER BY MaPT);
DECLARE @KB42_MaCN CHAR(4)      = (SELECT ChiNhanhHienTai FROM dbo.NHAN_VIEN WHERE MaNV = @KB42_MaPT);
DECLARE @KB42_Moc  DATETIME2(0) = '2026-12-12T00:00:00';

PRINT N'=== [4] KB4.2 — Kiểm tra lịch tồn đọng tương lai của HLV (UX_LICH_HEN_PT_CaHLV) ===';
SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT CASE WHEN EXISTS (
    SELECT 1
    FROM dbo.LICH_HEN_PT
    WHERE MaPT = @KB42_MaPT
      AND MaCN = @KB42_MaCN
      AND TrangThai = N'Đã đặt'
      AND NgayGioTap >= @KB42_Moc
) THEN 1 ELSE 0 END AS ConLichTonDong;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

/* ============================================================================
   5. Write-Penalty Probe trên LICH_HEN_PT (Baseline vs Tuned I3)
   Chạy hoàn toàn trong TRANSACTION rồi ROLLBACK để giữ sạch bộ benchmark.
   STATISTICS IO/TIME chỉ bật quanh đúng từng lệnh DML cần đo (5a, 5b, 5c, 5d):
     * 5a. KB3.1 INSERT (Đã đặt)             -> kỳ vọng I3 = 0 write penalty
     * 5b. KB3.2 UPDATE Đã đặt -> Hoàn thành -> đo write penalty khi chèn vào I3
     * 5c. PT-TVP3 UPDATE DanhGia = 5        -> kỳ vọng I3 = 0 write penalty (không INCLUDE DanhGia)
     * 5d. KB3.2 UPDATE Đã đặt -> Hủy        -> kỳ vọng I3 = 0 write penalty
   ============================================================================ */
SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
DECLARE @WP_MaHV    CHAR(10);
DECLARE @WP_MaPT    CHAR(7);
DECLARE @WP_MaCN    CHAR(4);
DECLARE @WP_MaGoi   CHAR(10);
DECLARE @WP_Slot1   DATETIME2(0) = '2027-01-15T18:00:00'; -- Ngoài cửa sổ seed (+14 ngày từ 2026-12-12) -> chắc chắn trống
DECLARE @WP_Slot2   DATETIME2(0) = '2027-01-15T19:00:00';
DECLARE @WP_LH1     CHAR(10)     = 'LH99999991';
DECLARE @WP_LH2     CHAR(10)     = 'LH99999992';

SELECT TOP (1)
       @WP_MaHV  = h.MaHV,
       @WP_MaCN  = COALESCE(g.MaCNApDung, h.MaCN),
       @WP_MaGoi = g.MaGoiDaMua
FROM dbo.GOI_DA_MUA AS g
JOIN dbo.HOA_DON AS h     ON h.MaHD = g.MaHD
JOIN dbo.GOI_DICH_VU AS d ON d.MaGoi = g.MaGoi
WHERE h.TrangThai = N'Đã thanh toán'
  AND d.MaDV = 'PT'
  AND g.TrangThai = N'Đang hiệu lực'
  AND g.SoBuoiConLai > 0;

SELECT TOP (1) @WP_MaPT = nv.MaNV
FROM dbo.NHAN_VIEN AS nv
WHERE nv.ChucVu = N'HLV'
  AND nv.TrangThaiLamViec = N'Đang làm'
  AND nv.ChiNhanhHienTai = @WP_MaCN;

IF @WP_MaHV IS NULL OR @WP_MaPT IS NULL
BEGIN
    PRINT N'WARNING: Không tìm thấy dữ liệu phù hợp để chạy Write-Penalty Probe.';
END
ELSE
BEGIN
    BEGIN TRANSACTION;

    PRINT N'--- Step 5a: KB3.1 INSERT (TrangThai = Đã đặt) ---';
    SET STATISTICS IO ON;
    SET STATISTICS TIME ON;
    INSERT INTO dbo.LICH_HEN_PT (MaLichHen, MaHV, MaPT, MaCN, MaGoiDaMua, NgayGioTap, TrangThai)
    VALUES (@WP_LH1, @WP_MaHV, @WP_MaPT, @WP_MaCN, @WP_MaGoi, @WP_Slot1, N'Đã đặt');
    SET STATISTICS IO OFF;
    SET STATISTICS TIME OFF;

    PRINT N'--- Step 5b: KB3.2 UPDATE (Đã đặt -> Đã hoàn thành; rời 2 UX_* và vào I3) ---';
    SET STATISTICS IO ON;
    SET STATISTICS TIME ON;
    UPDATE dbo.LICH_HEN_PT
    SET TrangThai = N'Đã hoàn thành'
    WHERE MaLichHen = @WP_LH1
      AND TrangThai = N'Đã đặt';
    SET STATISTICS IO OFF;
    SET STATISTICS TIME OFF;

    PRINT N'--- Step 5c: PT-TVP3 UPDATE DanhGia = 5 (I3 không INCLUDE DanhGia -> không ghi I3) ---';
    SET STATISTICS IO ON;
    SET STATISTICS TIME ON;
    UPDATE dbo.LICH_HEN_PT
    SET DanhGia = 5
    WHERE MaLichHen = @WP_LH1
      AND TrangThai = N'Đã hoàn thành'
      AND DanhGia IS NULL;
    SET STATISTICS IO OFF;
    SET STATISTICS TIME OFF;

    -- Setup dòng @WP_LH2 ở trạng thái Đã đặt (tắt STATISTICS để không lẫn vào Step 5c/5d)
    INSERT INTO dbo.LICH_HEN_PT (MaLichHen, MaHV, MaPT, MaCN, MaGoiDaMua, NgayGioTap, TrangThai)
    VALUES (@WP_LH2, @WP_MaHV, @WP_MaPT, @WP_MaCN, @WP_MaGoi, @WP_Slot2, N'Đã đặt');

    PRINT N'--- Step 5d: KB3.2 UPDATE (Đã đặt -> Hủy; rời 2 UX_* và không chạm I3) ---';
    SET STATISTICS IO ON;
    SET STATISTICS TIME ON;
    UPDATE dbo.LICH_HEN_PT
    SET TrangThai = N'Hủy', ThoiDiemHuy = '2027-01-15T15:00:00'
    WHERE MaLichHen = @WP_LH2
      AND TrangThai = N'Đã đặt';
    SET STATISTICS IO OFF;
    SET STATISTICS TIME OFF;

    ROLLBACK TRANSACTION;
    PRINT N'Write-Penalty Probe rolled back cleanly.';
END;
GO

/* ============================================================================
   6. Tham khảo thêm — Truy vấn phụ PT-TVP5 (Hiệu suất HLV theo chi nhánh/tháng)
   Ghi nhận Baseline vs Tuned I3 (cho thấy I3 cũng tăng tốc luôn PT-TVP5 hoặc
   làm cơ sở đánh đổi có cần thêm H3 (MaCN, NgayGioTap) hay không).
   ============================================================================ */
DECLARE @TVP5_MaCN CHAR(4)      = 'CN02'; -- CN02 có đầy đủ dữ liệu buổi tập PT trong bộ benchmark
DECLARE @TVP5_Tu   DATETIME2(0) = '2026-11-01T00:00:00';
DECLARE @TVP5_Den  DATETIME2(0) = '2026-12-01T00:00:00';

PRINT N'=== [6] PT-TVP5 — Hiệu suất HLV tại CN02 tháng 11/2026 (đối chứng I3 vs H3) ===';
SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT lh.MaPT,
       nv.HoTen,
       COUNT(*) AS SoBuoiHoanThanh,
       COUNT(lh.DanhGia) AS SoLuotDanhGia,
       AVG(CAST(lh.DanhGia AS DECIMAL(4, 2))) AS DiemDanhGiaTB
FROM dbo.LICH_HEN_PT AS lh
JOIN dbo.NHAN_VIEN AS nv ON nv.MaNV = lh.MaPT
WHERE lh.MaCN = @TVP5_MaCN
  AND lh.TrangThai = N'Đã hoàn thành'
  AND lh.NgayGioTap >= @TVP5_Tu
  AND lh.NgayGioTap <  @TVP5_Den
GROUP BY lh.MaPT, nv.HoTen
ORDER BY SoBuoiHoanThanh DESC, DiemDanhGiaTB DESC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

/* ============================================================================
   7. Đối chứng ứng viên loại bỏ — Tra cứu LICH_HEN_PT theo MaGoiDaMua (KB8)
   Đo chi phí quét thực tế trên 160.061 dòng khi KHÔNG tạo index (MaGoiDaMua)
   để chứng minh định lượng lý do loại bỏ index này (tránh write penalty KB3.1/KB3.2).
   ============================================================================ */
SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
DECLARE @KB8_MaGoi CHAR(10) = (SELECT TOP (1) MaGoiDaMua FROM dbo.LICH_HEN_PT ORDER BY MaLichHen DESC);

PRINT N'=== [7] KB8 Probe — Kiểm tra lịch theo MaGoiDaMua (căn cứ bỏ index MaGoiDaMua) ===';
SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT COUNT(*) AS SoLichTheoGoi,
       SUM(CASE WHEN TrangThai = N'Đã hoàn thành' THEN 1 ELSE 0 END) AS SoBuoiHoanThanh,
       SUM(CASE WHEN TrangThai = N'Đã đặt' THEN 1 ELSE 0 END) AS SoBuoiDaDat
FROM dbo.LICH_HEN_PT
WHERE MaGoiDaMua = @KB8_MaGoi;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO
