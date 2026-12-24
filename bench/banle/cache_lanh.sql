SET NOCOUNT ON;
SET STATISTICS IO ON;
GO

DECLARE @k INT = 1, @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT,
        @v1 CHAR(10), @v2 NVARCHAR(100), @v3 VARCHAR(8), @v4 INT,
        @sdt VARCHAR(12) = (SELECT SDT FROM dbo.HOI_VIEN WHERE MaHV = (SELECT TOP (1) MaHV FROM dbo.LICH_SU_DIEM GROUP BY MaHV ORDER BY COUNT(*) DESC, MaHV));
WHILE @k <= 3
BEGIN
    CHECKPOINT;
    DBCC DROPCLEANBUFFERS WITH NO_INFOMSGS;
    PRINT CONCAT('@@BEGIN LANH_TV1_SDT_', @k);
    SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SET @t = SYSDATETIME();
    SELECT @v1 = MaHV, @v2 = HoTen, @v3 = HangHoiVien, @v4 = DiemHienCo FROM dbo.HOI_VIEN WHERE SDT = @sdt;
    SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
    SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    PRINT CONCAT('@@END LANH_TV1_SDT_', @k, ' n=1 elapsed_us=', @e, ' cpu_ms=', @cpu, ' lr=', @lr);
    SET @k += 1;
END;
GO

DECLARE @k INT = 1, @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT,
        @k1 INT, @k2 INT, @v1 VARCHAR(8), @v2 NVARCHAR(20), @v3 CHAR(10), @m1 DECIMAL(12,2), @d1 DATETIME2(0),
        @hv CHAR(10) = (SELECT TOP (1) MaHV FROM dbo.LICH_SU_DIEM GROUP BY MaHV ORDER BY COUNT(*) DESC, MaHV);
WHILE @k <= 3
BEGIN
    CHECKPOINT;
    DBCC DROPCLEANBUFFERS WITH NO_INFOMSGS;
    PRINT CONCAT('@@BEGIN LANH_TV5_LichSuDiem_', @k);
    SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SET @t = SYSDATETIME();
    SELECT @k1 = DiemHienCo, @v1 = HangHoiVien, @m1 = ChiTieu12Thang FROM dbo.HOI_VIEN WHERE MaHV = @hv;
    SELECT TOP (20) @d1 = ThoiDiem, @v2 = Loai, @k2 = SoDiem, @v3 = MaHD FROM dbo.LICH_SU_DIEM WHERE MaHV = @hv ORDER BY ThoiDiem DESC;
    SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
    SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    PRINT CONCAT('@@END LANH_TV5_LichSuDiem_', @k, ' n=1 elapsed_us=', @e, ' cpu_ms=', @cpu, ' lr=', @lr);
    SET @k += 1;
END;
GO

DECLARE @k INT = 1, @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT,
        @dung INT, @tich INT,
        @hd CHAR(10) = (SELECT TOP (1) h.MaHD
            FROM dbo.HOA_DON AS h
            WHERE h.TrangThai = N'Đã thanh toán' AND h.MaHV IS NOT NULL AND h.NgayThanhToan >= '2026-12-01'
              AND EXISTS (SELECT 1 FROM dbo.GOI_DA_MUA g WHERE g.MaHD = h.MaHD)
              AND EXISTS (SELECT 1 FROM dbo.NHAN_VIEN nv WHERE nv.ChiNhanhHienTai = h.MaCN AND nv.ChucVu = N'Quản lý chi nhánh' AND nv.TrangThaiLamViec = N'Đang làm')
              AND NOT EXISTS (SELECT 1 FROM dbo.GOI_DA_MUA g JOIN dbo.CHECK_IN c ON c.MaGoiDaMua = g.MaGoiDaMua WHERE g.MaHD = h.MaHD)
              AND NOT EXISTS (SELECT 1 FROM dbo.GOI_DA_MUA g JOIN dbo.LICH_HEN_PT l ON l.MaGoiDaMua = g.MaGoiDaMua
                              WHERE g.MaHD = h.MaHD AND l.TrangThai = N'Đã hoàn thành')
              AND EXISTS (SELECT 1 FROM dbo.LICH_SU_DIEM d WHERE d.MaHD = h.MaHD)
            ORDER BY h.NgayThanhToan DESC, h.MaHD);
WHILE @k <= 3
BEGIN
    CHECKPOINT;
    DBCC DROPCLEANBUFFERS WITH NO_INFOMSGS;
    PRINT CONCAT('@@BEGIN LANH_KB8_DIEM_', @k);
    SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SET @t = SYSDATETIME();
    SELECT @dung = COALESCE(-SUM(CASE WHEN Loai = N'Dùng điểm' THEN SoDiem END), 0),
           @tich = COALESCE(SUM(CASE WHEN Loai = N'Tích điểm' THEN SoDiem END), 0)
    FROM dbo.LICH_SU_DIEM
    WHERE MaHD = @hd;
    SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
    SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    PRINT CONCAT('@@END LANH_KB8_DIEM_', @k, ' n=1 elapsed_us=', @e, ' cpu_ms=', @cpu, ' lr=', @lr);
    SET @k += 1;
END;
GO
