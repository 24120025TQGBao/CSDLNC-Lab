SET NOCOUNT ON;
SET XACT_ABORT ON;
SET STATISTICS IO ON;
GO

IF OBJECT_ID('tempdb..#P') IS NOT NULL DROP TABLE #P;
CREATE TABLE #P (
    HD_KB7_HoiVien CHAR(10) COLLATE DATABASE_DEFAULT, HD_KB7_DungDiem CHAR(10) COLLATE DATABASE_DEFAULT, HV_KB7_DungDiem CHAR(10) COLLATE DATABASE_DEFAULT, HD_KB7_VangLai CHAR(10) COLLATE DATABASE_DEFAULT,
    HD_KB7_DaTT CHAR(10) COLLATE DATABASE_DEFAULT,
    HD_KB8_Goi CHAR(10) COLLATE DATABASE_DEFAULT, QL_KB8_Goi CHAR(7) COLLATE DATABASE_DEFAULT, TD_KB8_Goi DATETIME2(0), TT_KB8_Goi DATETIME2(0),
    HD_KB8_SP CHAR(10) COLLATE DATABASE_DEFAULT, QL_KB8_SP CHAR(7) COLLATE DATABASE_DEFAULT, TD_KB8_SP DATETIME2(0),
    HV_TV5 CHAR(10) COLLATE DATABASE_DEFAULT, SDT_TV1 VARCHAR(12) COLLATE DATABASE_DEFAULT, CN_TV CHAR(4) COLLATE DATABASE_DEFAULT
);
INSERT #P DEFAULT VALUES;

UPDATE #P SET HD_KB7_HoiVien = (
    SELECT TOP (1) h.MaHD FROM dbo.HOA_DON AS h
    WHERE h.TrangThai = N'Chờ thanh toán' AND h.MaHV IS NOT NULL
      AND EXISTS (SELECT 1 FROM dbo.CHI_TIET_HOA_DON c WHERE c.MaHD = h.MaHD AND c.LoaiDong = 'SP')
      AND EXISTS (SELECT 1 FROM dbo.CHI_TIET_HOA_DON c WHERE c.MaHD = h.MaHD AND c.LoaiDong = 'GOI')
      AND NOT EXISTS (SELECT 1 FROM dbo.CHI_TIET_HOA_DON c JOIN dbo.TON_KHO t ON t.MaCN = h.MaCN AND t.MaSP = c.MaSP
                      WHERE c.MaHD = h.MaHD AND c.LoaiDong = 'SP' AND t.SoLuongTon < 10)
    ORDER BY h.MaHD);

UPDATE #P SET HD_KB7_DungDiem = x.MaHD, HV_KB7_DungDiem = x.MaHV
FROM (SELECT TOP (1) h.MaHD, h.MaHV FROM dbo.HOA_DON AS h JOIN dbo.HOI_VIEN AS v ON v.MaHV = h.MaHV
      WHERE h.TrangThai = N'Chờ thanh toán' AND v.DiemHienCo >= 10 AND h.TongTien - h.GiamGia >= 200000
        AND h.MaHD <> (SELECT HD_KB7_HoiVien FROM #P)
        AND NOT EXISTS (SELECT 1 FROM dbo.CHI_TIET_HOA_DON c JOIN dbo.TON_KHO t ON t.MaCN = h.MaCN AND t.MaSP = c.MaSP
                        WHERE c.MaHD = h.MaHD AND c.LoaiDong = 'SP' AND t.SoLuongTon < 10)
      ORDER BY h.MaHD) AS x;

UPDATE #P SET HD_KB7_VangLai = (
    SELECT TOP (1) h.MaHD FROM dbo.HOA_DON AS h
    WHERE h.TrangThai = N'Chờ thanh toán' AND h.MaHV IS NULL
      AND NOT EXISTS (SELECT 1 FROM dbo.CHI_TIET_HOA_DON c JOIN dbo.TON_KHO t ON t.MaCN = h.MaCN AND t.MaSP = c.MaSP
                      WHERE c.MaHD = h.MaHD AND c.LoaiDong = 'SP' AND t.SoLuongTon < 10)
    ORDER BY h.MaHD);

UPDATE #P SET HD_KB7_DaTT = (
    SELECT TOP (1) h.MaHD FROM dbo.HOA_DON AS h
    WHERE h.TrangThai = N'Đã thanh toán' AND h.MaHV IS NOT NULL
      AND EXISTS (SELECT 1 FROM dbo.LICH_SU_DIEM d WHERE d.MaHD = h.MaHD AND d.Loai = N'Tích điểm')
    ORDER BY h.NgayThanhToan DESC, h.MaHD);

UPDATE #P SET HD_KB8_Goi = x.MaHD, QL_KB8_Goi = x.MaNV, TT_KB8_Goi = x.NgayThanhToan,
              TD_KB8_Goi = DATEADD(day, 1, x.NgayThanhToan)
FROM (SELECT TOP (1) h.MaHD, h.NgayThanhToan, nv.MaNV
      FROM dbo.HOA_DON AS h
      JOIN dbo.NHAN_VIEN AS nv ON nv.ChiNhanhHienTai = h.MaCN AND nv.ChucVu = N'Quản lý chi nhánh'
                               AND nv.TrangThaiLamViec = N'Đang làm'
      WHERE h.TrangThai = N'Đã thanh toán' AND h.MaHV IS NOT NULL
        AND EXISTS (SELECT 1 FROM dbo.GOI_DA_MUA g WHERE g.MaHD = h.MaHD)
        AND NOT EXISTS (SELECT 1 FROM dbo.GOI_DA_MUA g JOIN dbo.CHECK_IN c ON c.MaGoiDaMua = g.MaGoiDaMua WHERE g.MaHD = h.MaHD)
        AND NOT EXISTS (SELECT 1 FROM dbo.GOI_DA_MUA g JOIN dbo.LICH_HEN_PT l ON l.MaGoiDaMua = g.MaGoiDaMua
                        WHERE g.MaHD = h.MaHD AND l.TrangThai = N'Đã hoàn thành')
        AND EXISTS (SELECT 1 FROM dbo.LICH_SU_DIEM d WHERE d.MaHD = h.MaHD)
        AND h.NgayThanhToan >= '2026-12-01'
      ORDER BY h.NgayThanhToan DESC, h.MaHD, nv.MaNV) AS x;

UPDATE #P SET HD_KB8_SP = x.MaHD, QL_KB8_SP = x.MaNV, TD_KB8_SP = DATEADD(day, 1, x.NgayThanhToan)
FROM (SELECT TOP (1) h.MaHD, h.NgayThanhToan, nv.MaNV
      FROM dbo.HOA_DON AS h
      JOIN dbo.NHAN_VIEN AS nv ON nv.ChiNhanhHienTai = h.MaCN AND nv.ChucVu = N'Quản lý chi nhánh'
                               AND nv.TrangThaiLamViec = N'Đang làm'
      WHERE h.TrangThai = N'Đã thanh toán' AND h.MaHV IS NOT NULL
        AND NOT EXISTS (SELECT 1 FROM dbo.GOI_DA_MUA g WHERE g.MaHD = h.MaHD)
        AND EXISTS (SELECT 1 FROM dbo.LICH_SU_DIEM d WHERE d.MaHD = h.MaHD)
        AND h.NgayThanhToan >= '2026-12-01'
      ORDER BY h.NgayThanhToan DESC, h.MaHD, nv.MaNV) AS x;

UPDATE #P SET HV_TV5 = (SELECT TOP (1) MaHV FROM dbo.LICH_SU_DIEM GROUP BY MaHV ORDER BY COUNT(*) DESC, MaHV);
UPDATE #P SET SDT_TV1 = (SELECT SDT FROM dbo.HOI_VIEN WHERE MaHV = (SELECT HV_TV5 FROM #P));
UPDATE #P SET CN_TV = (SELECT MaCN FROM dbo.HOA_DON WHERE MaHD = (SELECT HD_KB7_HoiVien FROM #P));

SELECT * FROM #P;
GO

DECLARE @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT, @hd CHAR(10) = (SELECT HD_KB7_HoiVien FROM #P);
SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT '@@BEGIN KB7a';
DECLARE @i INT = 0, @n INT = COALESCE(CAST(SESSION_CONTEXT(N'bench_lap') AS INT), 50);
SET @t = SYSDATETIME();
WHILE @i < @n AND (@i = 0 OR DATEDIFF(millisecond, @t, SYSDATETIME()) < 2000)
BEGIN
    BEGIN TRAN;
        EXEC dbo.usp_ThanhToanHoaDon @MaHD = @hd, @HinhThucThanhToan = N'Tiền mặt', @DiemDung = 0,
                                     @ThoiDiem = '2026-12-12T09:00:00', @TraKetQua = 1;
    ROLLBACK;
    SET @i += 1;
END;
SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT CONCAT('@@END KB7a n=', @i, ' elapsed_us=', @e / @i, ' cpu_ms=', CAST(@cpu AS DECIMAL(12,3)) / @i, ' lr=', @lr / @i);
GO

DECLARE @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT, @hd CHAR(10) = (SELECT HD_KB7_DungDiem FROM #P);
SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT '@@BEGIN KB7b';
DECLARE @i INT = 0, @n INT = COALESCE(CAST(SESSION_CONTEXT(N'bench_lap') AS INT), 50);
SET @t = SYSDATETIME();
WHILE @i < @n AND (@i = 0 OR DATEDIFF(millisecond, @t, SYSDATETIME()) < 2000)
BEGIN
    BEGIN TRAN;
        EXEC dbo.usp_ThanhToanHoaDon @MaHD = @hd, @HinhThucThanhToan = N'Thẻ', @DiemDung = 5,
                                     @ThoiDiem = '2026-12-12T09:00:00', @TraKetQua = 1;
    ROLLBACK;
    SET @i += 1;
END;
SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT CONCAT('@@END KB7b n=', @i, ' elapsed_us=', @e / @i, ' cpu_ms=', CAST(@cpu AS DECIMAL(12,3)) / @i, ' lr=', @lr / @i);
GO

DECLARE @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT, @hd CHAR(10) = (SELECT HD_KB7_VangLai FROM #P);
SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT '@@BEGIN KB7c';
DECLARE @i INT = 0, @n INT = COALESCE(CAST(SESSION_CONTEXT(N'bench_lap') AS INT), 50);
SET @t = SYSDATETIME();
WHILE @i < @n AND (@i = 0 OR DATEDIFF(millisecond, @t, SYSDATETIME()) < 2000)
BEGIN
    BEGIN TRAN;
        EXEC dbo.usp_ThanhToanHoaDon @MaHD = @hd, @HinhThucThanhToan = N'Tiền mặt', @DiemDung = 0,
                                     @ThoiDiem = '2026-12-12T09:00:00', @TraKetQua = 1;
    ROLLBACK;
    SET @i += 1;
END;
SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT CONCAT('@@END KB7c n=', @i, ' elapsed_us=', @e / @i, ' cpu_ms=', CAST(@cpu AS DECIMAL(12,3)) / @i, ' lr=', @lr / @i);
GO

DECLARE @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT, @hd CHAR(10) = (SELECT HD_KB7_DaTT FROM #P);
SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT '@@BEGIN KB7d';
DECLARE @i INT = 0, @n INT = COALESCE(CAST(SESSION_CONTEXT(N'bench_lap') AS INT), 50);
SET @t = SYSDATETIME();
WHILE @i < @n AND (@i = 0 OR DATEDIFF(millisecond, @t, SYSDATETIME()) < 2000)
BEGIN
    BEGIN TRAN;
        EXEC dbo.usp_ThanhToanHoaDon @MaHD = @hd, @HinhThucThanhToan = N'Tiền mặt', @DiemDung = 0, @TraKetQua = 1;
    ROLLBACK;
    SET @i += 1;
END;
SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT CONCAT('@@END KB7d n=', @i, ' elapsed_us=', @e / @i, ' cpu_ms=', CAST(@cpu AS DECIMAL(12,3)) / @i, ' lr=', @lr / @i);
GO

DECLARE @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT, @hd CHAR(10), @ql CHAR(7), @td DATETIME2(0);
SELECT @hd = HD_KB8_Goi, @ql = QL_KB8_Goi, @td = TD_KB8_Goi FROM #P;
SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT '@@BEGIN KB8a';
DECLARE @i INT = 0, @n INT = COALESCE(CAST(SESSION_CONTEXT(N'bench_lap') AS INT), 50);
SET @t = SYSDATETIME();
WHILE @i < @n AND (@i = 0 OR DATEDIFF(millisecond, @t, SYSDATETIME()) < 2000)
BEGIN
    BEGIN TRAN;
        EXEC dbo.usp_HuyHoaDonDaThanhToan @MaHD = @hd, @MaNVQuanLy = @ql, @ThoiDiem = @td, @TraKetQua = 0;
    ROLLBACK;
    SET @i += 1;
END;
SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT CONCAT('@@END KB8a n=', @i, ' elapsed_us=', @e / @i, ' cpu_ms=', CAST(@cpu AS DECIMAL(12,3)) / @i, ' lr=', @lr / @i);
GO

DECLARE @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT, @hd CHAR(10), @ql CHAR(7), @td DATETIME2(0);
SELECT @hd = HD_KB8_SP, @ql = QL_KB8_SP, @td = TD_KB8_SP FROM #P;
SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT '@@BEGIN KB8b';
DECLARE @i INT = 0, @n INT = COALESCE(CAST(SESSION_CONTEXT(N'bench_lap') AS INT), 50);
SET @t = SYSDATETIME();
WHILE @i < @n AND (@i = 0 OR DATEDIFF(millisecond, @t, SYSDATETIME()) < 2000)
BEGIN
    BEGIN TRAN;
        EXEC dbo.usp_HuyHoaDonDaThanhToan @MaHD = @hd, @MaNVQuanLy = @ql, @ThoiDiem = @td, @TraKetQua = 0;
    ROLLBACK;
    SET @i += 1;
END;
SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT CONCAT('@@END KB8b n=', @i, ' elapsed_us=', @e / @i, ' cpu_ms=', CAST(@cpu AS DECIMAL(12,3)) / @i, ' lr=', @lr / @i);
GO

DECLARE @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT, @hd CHAR(10) = (SELECT HD_KB8_Goi FROM #P), @kq BIT;
SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT '@@BEGIN KB8_CHECKIN';
DECLARE @i INT = 0, @n INT = COALESCE(CAST(SESSION_CONTEXT(N'bench_lap') AS INT), 200);
SET @t = SYSDATETIME();
WHILE @i < @n AND (@i = 0 OR DATEDIFF(millisecond, @t, SYSDATETIME()) < 2000)
BEGIN
    SET @kq = CASE WHEN EXISTS (SELECT 1 FROM dbo.CHECK_IN AS c JOIN dbo.GOI_DA_MUA AS g ON g.MaGoiDaMua = c.MaGoiDaMua
                                WHERE g.MaHD = @hd) THEN 1 ELSE 0 END;
    SET @i += 1;
END;
SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT CONCAT('@@END KB8_CHECKIN n=', @i, ' elapsed_us=', @e / @i, ' cpu_ms=', CAST(@cpu AS DECIMAL(12,3)) / @i, ' lr=', @lr / @i, ' kq=', @kq);
GO

DECLARE @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT, @hd CHAR(10), @tt DATETIME2(0), @kq BIT;
SELECT @hd = HD_KB8_Goi, @tt = TT_KB8_Goi FROM #P;
SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT '@@BEGIN KB8_CHECKIN_TuNgayTT';
DECLARE @i INT = 0, @n INT = COALESCE(CAST(SESSION_CONTEXT(N'bench_lap') AS INT), 200);
SET @t = SYSDATETIME();
WHILE @i < @n AND (@i = 0 OR DATEDIFF(millisecond, @t, SYSDATETIME()) < 2000)
BEGIN
    SET @kq = CASE WHEN EXISTS (SELECT 1 FROM dbo.CHECK_IN AS c JOIN dbo.GOI_DA_MUA AS g ON g.MaGoiDaMua = c.MaGoiDaMua
                                WHERE g.MaHD = @hd AND c.ThoiGianVao >= @tt) THEN 1 ELSE 0 END;
    SET @i += 1;
END;
SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT CONCAT('@@END KB8_CHECKIN_TuNgayTT n=', @i, ' elapsed_us=', @e / @i, ' cpu_ms=', CAST(@cpu AS DECIMAL(12,3)) / @i, ' lr=', @lr / @i, ' kq=', @kq);
GO

DECLARE @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT, @hd CHAR(10) = (SELECT HD_KB8_Goi FROM #P), @kq BIT;
SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT '@@BEGIN KB8_PT';
DECLARE @i INT = 0, @n INT = COALESCE(CAST(SESSION_CONTEXT(N'bench_lap') AS INT), 200);
SET @t = SYSDATETIME();
WHILE @i < @n AND (@i = 0 OR DATEDIFF(millisecond, @t, SYSDATETIME()) < 2000)
BEGIN
    SET @kq = CASE WHEN EXISTS (SELECT 1 FROM dbo.LICH_HEN_PT AS l JOIN dbo.GOI_DA_MUA AS g ON g.MaGoiDaMua = l.MaGoiDaMua
                                WHERE g.MaHD = @hd AND l.TrangThai = N'Đã hoàn thành') THEN 1 ELSE 0 END;
    SET @i += 1;
END;
SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT CONCAT('@@END KB8_PT n=', @i, ' elapsed_us=', @e / @i, ' cpu_ms=', CAST(@cpu AS DECIMAL(12,3)) / @i, ' lr=', @lr / @i, ' kq=', @kq);
GO

DECLARE @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT, @hd CHAR(10) = (SELECT HD_KB8_Goi FROM #P),
        @dung INT, @tich INT;
SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT '@@BEGIN KB8_DIEM';
DECLARE @i INT = 0, @n INT = COALESCE(CAST(SESSION_CONTEXT(N'bench_lap') AS INT), 200);
SET @t = SYSDATETIME();
WHILE @i < @n AND (@i = 0 OR DATEDIFF(millisecond, @t, SYSDATETIME()) < 2000)
BEGIN
    SELECT @dung = COALESCE(-SUM(CASE WHEN Loai = N'Dùng điểm' THEN SoDiem END), 0),
           @tich = COALESCE(SUM(CASE WHEN Loai = N'Tích điểm' THEN SoDiem END), 0)
    FROM dbo.LICH_SU_DIEM
    WHERE MaHD = @hd;
    SET @i += 1;
END;
SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT CONCAT('@@END KB8_DIEM n=', @i, ' elapsed_us=', @e / @i, ' cpu_ms=', CAST(@cpu AS DECIMAL(12,3)) / @i, ' lr=', @lr / @i, ' tich=', @tich);
GO

DECLARE @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT;
SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT '@@BEGIN KB9';
DECLARE @i INT = 0, @n INT = COALESCE(CAST(SESSION_CONTEXT(N'bench_lap') AS INT), 50);
SET @t = SYSDATETIME();
WHILE @i < @n AND (@i = 0 OR DATEDIFF(millisecond, @t, SYSDATETIME()) < 2000)
BEGIN
    BEGIN TRAN;
        EXEC dbo.usp_XetHangHangDem @Ngay = '2026-12-12', @TraKetQua = 1;
    ROLLBACK;
    SET @i += 1;
END;
SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT CONCAT('@@END KB9 n=', @i, ' elapsed_us=', @e / @i, ' cpu_ms=', CAST(@cpu AS DECIMAL(12,3)) / @i, ' lr=', @lr / @i);
GO

DECLARE @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT;
SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT '@@BEGIN KB9_DoiSoat';
DECLARE @i INT = 0, @n INT = COALESCE(CAST(SESSION_CONTEXT(N'bench_lap') AS INT), 50);
SET @t = SYSDATETIME();
WHILE @i < @n AND (@i = 0 OR DATEDIFF(millisecond, @t, SYSDATETIME()) < 2000)
BEGIN
    EXEC dbo.usp_DoiSoatHangTuHoaDon @Ngay = '2026-12-12', @ChiDem = 1;
    SET @i += 1;
END;
SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT CONCAT('@@END KB9_DoiSoat n=', @i, ' elapsed_us=', @e / @i, ' cpu_ms=', CAST(@cpu AS DECIMAL(12,3)) / @i, ' lr=', @lr / @i);
GO

DECLARE @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT, @sdt VARCHAR(12) = (SELECT SDT_TV1 FROM #P);
SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
DECLARE @v1 NVARCHAR(100), @v2 NVARCHAR(100), @v3 NVARCHAR(100), @v4 NVARCHAR(100), @v5 INT, @v6 CHAR(4), @v7 VARCHAR(3), @v8 NVARCHAR(100),
        @d1 DATETIME2(0), @d2 DATETIME2(0), @m1 DECIMAL(12,2), @m2 DECIMAL(12,2), @k1 INT, @k2 INT, @k3 INT, @k4 INT;
PRINT '@@BEGIN TV1_SDT';
DECLARE @i INT = 0, @n INT = COALESCE(CAST(SESSION_CONTEXT(N'bench_lap') AS INT), 200);
SET @t = SYSDATETIME();
WHILE @i < @n AND (@i = 0 OR DATEDIFF(millisecond, @t, SYSDATETIME()) < 2000)
BEGIN
    SELECT @v1 = MaHV, @v2 = HoTen, @v3 = HangHoiVien, @v4 = DiemHienCo FROM dbo.HOI_VIEN WHERE SDT = @sdt;
    SET @i += 1;
END;
SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT CONCAT('@@END TV1_SDT n=', @i, ' elapsed_us=', @e / @i, ' cpu_ms=', CAST(@cpu AS DECIMAL(12,3)) / @i, ' lr=', @lr / @i);
GO

DECLARE @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT, @cn CHAR(4) = (SELECT CN_TV FROM #P);
SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
DECLARE @v1 NVARCHAR(100), @v2 NVARCHAR(100), @v3 NVARCHAR(100), @v4 NVARCHAR(100), @v5 INT, @v6 CHAR(4), @v7 VARCHAR(3), @v8 NVARCHAR(100),
        @d1 DATETIME2(0), @d2 DATETIME2(0), @m1 DECIMAL(12,2), @m2 DECIMAL(12,2), @k1 INT, @k2 INT, @k3 INT, @k4 INT;
PRINT '@@BEGIN TV3_SanPham';
DECLARE @i INT = 0, @n INT = COALESCE(CAST(SESSION_CONTEXT(N'bench_lap') AS INT), 200);
SET @t = SYSDATETIME();
WHILE @i < @n AND (@i = 0 OR DATEDIFF(millisecond, @t, SYSDATETIME()) < 2000)
BEGIN
    SELECT @v1 = s.MaSP, @v2 = s.TenSP, @v3 = s.LoaiSP, @v4 = s.GiaBan, @v5 = t.SoLuongTon
    FROM dbo.SAN_PHAM AS s JOIN dbo.TON_KHO AS t ON t.MaSP = s.MaSP AND t.MaCN = @cn
    WHERE s.TrangThai = N'Đang bán' AND (s.TenSP LIKE N'B%' OR s.LoaiSP = N'Dinh dưỡng')
    ORDER BY s.TenSP;
    SET @i += 1;
END;
SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT CONCAT('@@END TV3_SanPham n=', @i, ' elapsed_us=', @e / @i, ' cpu_ms=', CAST(@cpu AS DECIMAL(12,3)) / @i, ' lr=', @lr / @i);
GO

DECLARE @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT, @hd CHAR(10) = (SELECT HD_KB7_DaTT FROM #P);
SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
DECLARE @v1 NVARCHAR(100), @v2 NVARCHAR(100), @v3 NVARCHAR(100), @v4 NVARCHAR(100), @v5 INT, @v6 CHAR(4), @v7 VARCHAR(3), @v8 NVARCHAR(100),
        @d1 DATETIME2(0), @d2 DATETIME2(0), @m1 DECIMAL(12,2), @m2 DECIMAL(12,2), @k1 INT, @k2 INT, @k3 INT, @k4 INT;
PRINT '@@BEGIN TV4_HoaDon';
DECLARE @i INT = 0, @n INT = COALESCE(CAST(SESSION_CONTEXT(N'bench_lap') AS INT), 200);
SET @t = SYSDATETIME();
WHILE @i < @n AND (@i = 0 OR DATEDIFF(millisecond, @t, SYSDATETIME()) < 2000)
BEGIN
    SELECT @v1 = h.MaHD, @v6 = h.MaCN, @d1 = h.NgayLap, @v2 = h.TrangThai, @d2 = h.NgayThanhToan, @m1 = h.TongTien, @m2 = h.GiamGia,
           @v3 = nv.HoTen, @v4 = hv.HoTen,
           @k1 = c.MaDong, @v7 = c.LoaiDong, @v8 = ISNULL(s.TenSP, g.TenGoi), @k2 = c.SoLuong, @k3 = c.DonGiaChot, @k4 = c.GiamGiaDong
    FROM dbo.HOA_DON AS h
    JOIN dbo.NHAN_VIEN AS nv ON nv.MaNV = h.MaNVLap
    LEFT JOIN dbo.HOI_VIEN AS hv ON hv.MaHV = h.MaHV
    JOIN dbo.CHI_TIET_HOA_DON AS c ON c.MaHD = h.MaHD
    LEFT JOIN dbo.SAN_PHAM AS s ON s.MaSP = c.MaSP
    LEFT JOIN dbo.GOI_DICH_VU AS g ON g.MaGoi = c.MaGoi
    WHERE h.MaHD = @hd
    ORDER BY c.MaDong;
    SET @i += 1;
END;
SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT CONCAT('@@END TV4_HoaDon n=', @i, ' elapsed_us=', @e / @i, ' cpu_ms=', CAST(@cpu AS DECIMAL(12,3)) / @i, ' lr=', @lr / @i);
GO

DECLARE @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT, @hv CHAR(10) = (SELECT HV_TV5 FROM #P);
SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
DECLARE @v1 NVARCHAR(100), @v2 NVARCHAR(100), @v3 NVARCHAR(100), @v4 NVARCHAR(100), @v5 INT, @v6 CHAR(4), @v7 VARCHAR(3), @v8 NVARCHAR(100),
        @d1 DATETIME2(0), @d2 DATETIME2(0), @m1 DECIMAL(12,2), @m2 DECIMAL(12,2), @k1 INT, @k2 INT, @k3 INT, @k4 INT;
PRINT '@@BEGIN TV5_LichSuDiem';
DECLARE @i INT = 0, @n INT = COALESCE(CAST(SESSION_CONTEXT(N'bench_lap') AS INT), 200);
SET @t = SYSDATETIME();
WHILE @i < @n AND (@i = 0 OR DATEDIFF(millisecond, @t, SYSDATETIME()) < 2000)
BEGIN
    SELECT @k1 = DiemHienCo, @v1 = HangHoiVien, @m1 = ChiTieu12Thang FROM dbo.HOI_VIEN WHERE MaHV = @hv;
    SELECT TOP (20) @d1 = ThoiDiem, @v2 = Loai, @k2 = SoDiem, @v3 = MaHD FROM dbo.LICH_SU_DIEM WHERE MaHV = @hv ORDER BY ThoiDiem DESC;
    SET @i += 1;
END;
SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT CONCAT('@@END TV5_LichSuDiem n=', @i, ' elapsed_us=', @e / @i, ' cpu_ms=', CAST(@cpu AS DECIMAL(12,3)) / @i, ' lr=', @lr / @i);
GO

DECLARE @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT, @cn CHAR(4) = (SELECT CN_TV FROM #P);
SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
DECLARE @v1 NVARCHAR(100), @v2 NVARCHAR(100), @v3 NVARCHAR(100), @v4 NVARCHAR(100), @v5 INT, @v6 CHAR(4), @v7 VARCHAR(3), @v8 NVARCHAR(100),
        @d1 DATETIME2(0), @d2 DATETIME2(0), @m1 DECIMAL(12,2), @m2 DECIMAL(12,2), @k1 INT, @k2 INT, @k3 INT, @k4 INT;
PRINT '@@BEGIN TV6_TonKho';
DECLARE @i INT = 0, @n INT = COALESCE(CAST(SESSION_CONTEXT(N'bench_lap') AS INT), 200);
SET @t = SYSDATETIME();
WHILE @i < @n AND (@i = 0 OR DATEDIFF(millisecond, @t, SYSDATETIME()) < 2000)
BEGIN
    SELECT @v1 = s.MaSP, @v2 = s.TenSP, @v3 = s.LoaiSP, @k1 = t.SoLuongTon
    FROM dbo.TON_KHO AS t JOIN dbo.SAN_PHAM AS s ON s.MaSP = t.MaSP
    WHERE t.MaCN = @cn AND s.TrangThai = N'Đang bán'
    ORDER BY t.SoLuongTon ASC, s.TenSP;
    SET @i += 1;
END;
SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT CONCAT('@@END TV6_TonKho n=', @i, ' elapsed_us=', @e / @i, ' cpu_ms=', CAST(@cpu AS DECIMAL(12,3)) / @i, ' lr=', @lr / @i);
GO

DECLARE @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT;
SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT '@@BEGIN GHI_LSD_2000';
DECLARE @i INT = 0, @n INT = COALESCE(CAST(SESSION_CONTEXT(N'bench_lap') AS INT), 50);
SET @t = SYSDATETIME();
WHILE @i < @n AND (@i = 0 OR DATEDIFF(millisecond, @t, SYSDATETIME()) < 2000)
BEGIN
    BEGIN TRAN;
        INSERT dbo.LICH_SU_DIEM (MaGD, MaHV, MaHD, Loai, SoDiem, ThoiDiem, MaYeuCau)
        SELECT TOP (2000)
               'BZ' + RIGHT('00000000' + CAST(ROW_NUMBER() OVER (ORDER BY h.MaHD) AS VARCHAR(8)), 8),
               h.MaHV, h.MaHD, N'Tích điểm', 1, '2026-12-12T10:00:00',
               'BENCH-' + h.MaHD
        FROM dbo.HOA_DON AS h
        WHERE h.TrangThai = N'Đã thanh toán' AND h.MaHV IS NOT NULL
        ORDER BY h.MaHD;
    ROLLBACK;
    SET @i += 1;
END;
SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT CONCAT('@@END GHI_LSD_2000 n=', @i, ' elapsed_us=', @e / @i, ' cpu_ms=', CAST(@cpu AS DECIMAL(12,3)) / @i, ' lr=', @lr / @i);
GO
