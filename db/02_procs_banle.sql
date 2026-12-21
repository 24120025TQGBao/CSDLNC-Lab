:r db/constants.sql
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;
GO

IF OBJECT_ID(N'dbo.seq_MaGD', N'SO') IS NULL
    CREATE SEQUENCE dbo.seq_MaGD AS INT START WITH 1 INCREMENT BY 1 MINVALUE 1 NO CYCLE CACHE 50;
IF OBJECT_ID(N'dbo.seq_MaGoiDaMua', N'SO') IS NULL
    CREATE SEQUENCE dbo.seq_MaGoiDaMua AS INT START WITH 1 INCREMENT BY 1 MINVALUE 1 NO CYCLE CACHE 50;
GO

CREATE OR ALTER PROCEDURE dbo.usp_DongBoMaBanLe
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @gd INT = COALESCE((SELECT MAX(TRY_CAST(SUBSTRING(MaGD, 3, 8) AS INT))
                               FROM dbo.LICH_SU_DIEM WHERE MaGD LIKE 'GD%'), 0) + 1;
    DECLARE @gm INT = COALESCE((SELECT MAX(TRY_CAST(SUBSTRING(MaGoiDaMua, 3, 8) AS INT))
                               FROM dbo.GOI_DA_MUA WHERE MaGoiDaMua LIKE 'GM%'), 0) + 1;
    DECLARE @curGd INT = (SELECT CAST(current_value AS INT) FROM sys.sequences WHERE object_id = OBJECT_ID(N'dbo.seq_MaGD'));
    DECLARE @curGm INT = (SELECT CAST(current_value AS INT) FROM sys.sequences WHERE object_id = OBJECT_ID(N'dbo.seq_MaGoiDaMua'));
    DECLARE @sql NVARCHAR(400) = N'';
    IF @curGd < @gd SET @sql += N'ALTER SEQUENCE dbo.seq_MaGD RESTART WITH ' + CAST(@gd AS NVARCHAR(12)) + N';';
    IF @curGm < @gm SET @sql += N'ALTER SEQUENCE dbo.seq_MaGoiDaMua RESTART WITH ' + CAST(@gm AS NVARCHAR(12)) + N';';
    IF @sql <> N'' EXEC sys.sp_executesql @sql;
    SELECT N'seq_MaGD' AS SequenceName, CAST(current_value AS INT) AS GiaTriHienTai FROM sys.sequences WHERE name = N'seq_MaGD'
    UNION ALL
    SELECT N'seq_MaGoiDaMua', CAST(current_value AS INT) FROM sys.sequences WHERE name = N'seq_MaGoiDaMua';
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_ThanhToanHoaDon
    @MaHD CHAR(10),
    @HinhThucThanhToan NVARCHAR(20),
    @DiemDung INT = 0,
    @ThoiDiem DATETIME2(0) = NULL,
    @TraKetQua BIT = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Now DATETIME2(0) = COALESCE(@ThoiDiem, SYSDATETIME());
    DECLARE @Ngay DATE = CONVERT(date, @Now);
    DECLARE @DaXuLyTruocDo BIT = 0;
    SET @DiemDung = COALESCE(@DiemDung, 0);

    IF @HinhThucThanhToan IS NULL OR @HinhThucThanhToan NOT IN (N'Tiền mặt', N'VNPay', N'Thẻ')
        THROW 51004, N'Hình thức thanh toán không hợp lệ.', 1;
    IF @DiemDung < 0
        THROW 51006, N'Số điểm dùng không được âm.', 1;

    DECLARE @MaCN CHAR(4), @MaHV CHAR(10), @TrangThai NVARCHAR(20), @NgayLap DATETIME2(0);
    DECLARE @DiemHienCo INT = 0, @Hang VARCHAR(8) = NULL, @TyLeHang INT = 0;
    DECLARE @TongTien BIGINT, @SauHang BIGINT, @TienDiem BIGINT, @Du BIGINT, @GiamGia BIGINT,
            @ThucThu BIGINT, @DTSP BIGINT, @DTGoi BIGINT, @DiemTich INT = 0;
    DECLARE @MaSP CHAR(7), @SL INT, @msg NVARCHAR(400), @lock INT, @DongCuoi SMALLINT;
    DECLARE @Lines TABLE (
        MaDong SMALLINT PRIMARY KEY,
        LoaiDong VARCHAR(3) NOT NULL,
        MaSP CHAR(7) NULL,
        MaGoi VARCHAR(10) NULL,
        SoLuong SMALLINT NOT NULL,
        ThanhTien BIGINT NOT NULL,
        GiamHang BIGINT NOT NULL DEFAULT 0,
        GiamDiem BIGINT NOT NULL DEFAULT 0
    );

    BEGIN TRANSACTION;

    EXEC @lock = sys.sp_getapplock @Resource = N'FitLife_XetHangHangDem', @LockMode = N'Shared',
                                   @LockOwner = N'Transaction', @LockTimeout = 5000;
    IF @lock < 0
        THROW 51011, N'Đang chạy xét hạng hằng đêm, vui lòng thử lại sau.', 1;

    SELECT @MaCN = MaCN, @MaHV = MaHV, @TrangThai = TrangThai, @NgayLap = NgayLap
    FROM dbo.HOA_DON WITH (UPDLOCK, HOLDLOCK)
    WHERE MaHD = @MaHD;

    IF @TrangThai IS NULL
        THROW 51001, N'Hóa đơn không tồn tại.', 1;
    IF @TrangThai = N'$(Canceled)'
        THROW 51002, N'Hóa đơn đã hủy, không thể thanh toán.', 1;

    IF @TrangThai = N'$(InvoicePaid)'
    BEGIN
        SET @DaXuLyTruocDo = 1;
        COMMIT TRANSACTION;
    END
    ELSE
    BEGIN
        IF @Now < @NgayLap
            THROW 51010, N'Thời điểm thanh toán trước thời điểm lập hóa đơn.', 1;

        INSERT @Lines (MaDong, LoaiDong, MaSP, MaGoi, SoLuong, ThanhTien)
        SELECT MaDong, LoaiDong, MaSP, MaGoi, SoLuong, CAST(SoLuong AS BIGINT) * DonGiaChot
        FROM dbo.CHI_TIET_HOA_DON
        WHERE MaHD = @MaHD;

        IF @@ROWCOUNT = 0
            THROW 51003, N'Hóa đơn không có dòng nào.', 1;
        IF @MaHV IS NULL AND (@DiemDung > 0 OR EXISTS (SELECT 1 FROM @Lines WHERE LoaiDong = '$(LinePackage)'))
            THROW 51005, N'Khách vãng lai chỉ được mua sản phẩm và không được dùng điểm.', 1;

        IF @MaHV IS NOT NULL
        BEGIN
            SELECT @DiemHienCo = DiemHienCo, @Hang = HangHoiVien
            FROM dbo.HOI_VIEN WITH (UPDLOCK, HOLDLOCK)
            WHERE MaHV = @MaHV;

            SET @TyLeHang = CASE @Hang WHEN '$(TierPlatinum)' THEN 10 WHEN '$(TierGold)' THEN 5 ELSE 0 END;
            IF @DiemDung > @DiemHienCo
                THROW 51006, N'Số điểm dùng vượt số dư điểm hiện có.', 1;
        END;

        UPDATE @Lines
        SET GiamHang = CASE WHEN LoaiDong = '$(LineProduct)' THEN ThanhTien * @TyLeHang / 100 ELSE 0 END;

        SELECT @TongTien = SUM(ThanhTien), @SauHang = SUM(ThanhTien - GiamHang) FROM @Lines;
        SET @TienDiem = CAST(@DiemDung AS BIGINT) * 1000;

        IF @TienDiem * 2 > @TongTien OR @TienDiem > @SauHang
            THROW 51007, N'Tiền giảm do điểm vượt một nửa tổng tiền hoặc vượt số tiền sau ưu đãi hạng.', 1;

        IF @TienDiem > 0
        BEGIN
            UPDATE @Lines SET GiamDiem = (ThanhTien - GiamHang) * @TienDiem / @SauHang;
            SET @Du = @TienDiem - (SELECT SUM(GiamDiem) FROM @Lines);

            IF @Du > 0
            BEGIN
                SELECT @DongCuoi = MAX(MaDong) FROM @Lines WHERE ThanhTien - GiamHang - GiamDiem >= @Du;
                IF @DongCuoi IS NOT NULL
                    UPDATE @Lines SET GiamDiem += @Du WHERE MaDong = @DongCuoi;
                ELSE
                BEGIN
                    ;WITH conlai AS (
                        SELECT MaDong, ThanhTien - GiamHang - GiamDiem AS Cho,
                               SUM(ThanhTien - GiamHang - GiamDiem) OVER (ORDER BY MaDong DESC ROWS UNBOUNDED PRECEDING)
                                   - (ThanhTien - GiamHang - GiamDiem) AS ChoPhiaSau
                        FROM @Lines
                    )
                    UPDATE l
                    SET GiamDiem += CASE WHEN @Du - c.ChoPhiaSau <= 0 THEN 0
                                         WHEN @Du - c.ChoPhiaSau >= c.Cho THEN c.Cho
                                         ELSE @Du - c.ChoPhiaSau END
                    FROM @Lines AS l JOIN conlai AS c ON c.MaDong = l.MaDong;
                END;
            END;
        END;

        UPDATE d
        SET GiamGiaDong = CAST(l.GiamHang + l.GiamDiem AS INT)
        FROM dbo.CHI_TIET_HOA_DON AS d
        JOIN @Lines AS l ON l.MaDong = d.MaDong
        WHERE d.MaHD = @MaHD;

        SELECT @GiamGia = SUM(GiamHang + GiamDiem),
               @DTSP = SUM(CASE WHEN LoaiDong = '$(LineProduct)' THEN ThanhTien - GiamHang - GiamDiem ELSE 0 END),
               @DTGoi = SUM(CASE WHEN LoaiDong = '$(LinePackage)' THEN ThanhTien - GiamHang - GiamDiem ELSE 0 END)
        FROM @Lines;
        SET @ThucThu = @TongTien - @GiamGia;

        SET @MaSP = '';
        WHILE 1 = 1
        BEGIN
            SELECT TOP (1) @MaSP = MaSP, @SL = SUM(SoLuong)
            FROM @Lines
            WHERE LoaiDong = '$(LineProduct)' AND MaSP > @MaSP
            GROUP BY MaSP
            ORDER BY MaSP;
            IF @@ROWCOUNT = 0 BREAK;

            UPDATE dbo.TON_KHO
            SET SoLuongTon = SoLuongTon - @SL
            WHERE MaCN = @MaCN AND MaSP = @MaSP AND SoLuongTon >= @SL;

            IF @@ROWCOUNT = 0
            BEGIN
                SET @msg = CONCAT(N'Không đủ tồn kho cho sản phẩm ', @MaSP, N' tại chi nhánh ', @MaCN, N' (cần ', @SL, N').');
                THROW 51008, @msg, 1;
            END;
        END;

        IF EXISTS (
            SELECT 1 FROM @Lines AS l JOIN dbo.GOI_DICH_VU AS g ON g.MaGoi = l.MaGoi
            WHERE l.LoaiDong = '$(LinePackage)' AND g.MaDV IN ('$(ServicePt)', '$(ServiceSpa)')
              AND NOT EXISTS (SELECT 1 FROM dbo.CHI_NHANH_DICH_VU AS cd WHERE cd.MaCN = @MaCN AND cd.MaDV = g.MaDV)
        )
            THROW 51009, N'Chi nhánh bán không cung cấp dịch vụ PT/Spa của gói.', 1;

        INSERT dbo.GOI_DA_MUA (MaGoiDaMua, MaGoi, MaHD, MaDong, MaCNApDung, NgayKichHoat, NgayHetHan, SoBuoiConLai, TrangThai)
        SELECT 'GM' + RIGHT('00000000' + CAST(NEXT VALUE FOR dbo.seq_MaGoiDaMua OVER (ORDER BY l.MaDong) AS VARCHAR(10)), 8),
               l.MaGoi, @MaHD, l.MaDong,
               CASE WHEN g.MaDV IN ('$(ServicePt)', '$(ServiceSpa)') THEN @MaCN END,
               NULL,
               CASE WHEN g.MaDV = '$(ServiceSpa)' AND g.SoBuoi IS NOT NULL THEN DATEADD(month, g.ThoiHanThang, @Now) END,
               g.SoBuoi,
               N'$(PackageInactive)'
        FROM @Lines AS l
        JOIN dbo.GOI_DICH_VU AS g ON g.MaGoi = l.MaGoi
        WHERE l.LoaiDong = '$(LinePackage)';

        IF @MaHV IS NOT NULL
        BEGIN
            SET @DiemTich = CAST(@ThucThu / 100000 AS INT);

            IF @DiemDung > 0
                INSERT dbo.LICH_SU_DIEM (MaGD, MaHV, MaHD, Loai, SoDiem, ThoiDiem, MaYeuCau)
                VALUES ('GD' + RIGHT('00000000' + CAST(NEXT VALUE FOR dbo.seq_MaGD AS VARCHAR(10)), 8),
                        @MaHV, @MaHD, N'$(PointUse)', -@DiemDung, @Now, 'TT-' + @MaHD + '-DUNG');
            IF @DiemTich > 0
                INSERT dbo.LICH_SU_DIEM (MaGD, MaHV, MaHD, Loai, SoDiem, ThoiDiem, MaYeuCau)
                VALUES ('GD' + RIGHT('00000000' + CAST(NEXT VALUE FOR dbo.seq_MaGD AS VARCHAR(10)), 8),
                        @MaHV, @MaHD, N'$(PointEarn)', @DiemTich, @Now, 'TT-' + @MaHD + '-TICH');

            UPDATE dbo.HOI_VIEN
            SET DiemHienCo = DiemHienCo - @DiemDung + @DiemTich,
                ChiTieu12Thang = ChiTieu12Thang + @ThucThu,
                HangHoiVien = CASE
                    WHEN ChiTieu12Thang + @ThucThu >= 50000000 THEN '$(TierPlatinum)'
                    WHEN ChiTieu12Thang + @ThucThu >= 20000000 AND HangHoiVien = '$(TierSilver)' THEN '$(TierGold)'
                    ELSE HangHoiVien END
            WHERE MaHV = @MaHV;

            UPDATE dbo.TH_CHI_TIEU_NGAY WITH (UPDLOCK, HOLDLOCK)
            SET TongChiTieuHopLe = TongChiTieuHopLe + @ThucThu
            WHERE MaHV = @MaHV AND Ngay = @Ngay;
            IF @@ROWCOUNT = 0
                INSERT dbo.TH_CHI_TIEU_NGAY (MaHV, Ngay, TongChiTieuHopLe) VALUES (@MaHV, @Ngay, @ThucThu);
        END;

        UPDATE dbo.TH_DOANH_THU_NGAY WITH (UPDLOCK, HOLDLOCK)
        SET DoanhThuSP = DoanhThuSP + @DTSP, DoanhThuGoi = DoanhThuGoi + @DTGoi, SoHoaDon = SoHoaDon + 1
        WHERE Ngay = @Ngay AND MaCN = @MaCN;
        IF @@ROWCOUNT = 0
            INSERT dbo.TH_DOANH_THU_NGAY (Ngay, MaCN, DoanhThuSP, DoanhThuGoi, SoHoaDon)
            VALUES (@Ngay, @MaCN, @DTSP, @DTGoi, 1);

        UPDATE dbo.HOA_DON
        SET TrangThai = N'$(InvoicePaid)', HinhThucThanhToan = @HinhThucThanhToan, NgayThanhToan = @Now,
            TongTien = @TongTien, GiamGia = @GiamGia
        WHERE MaHD = @MaHD;

        COMMIT TRANSACTION;
    END;

    IF @TraKetQua = 1
    SELECT h.MaHD, h.TrangThai, h.HinhThucThanhToan, h.NgayThanhToan, h.TongTien, h.GiamGia,
           h.TongTien - h.GiamGia AS ThanhToan,
           COALESCE(-SUM(CASE WHEN d.Loai = N'$(PointUse)' THEN d.SoDiem END), 0) AS DiemDung,
           COALESCE(SUM(CASE WHEN d.Loai = N'$(PointEarn)' THEN d.SoDiem END), 0) AS DiemTich,
           hv.DiemHienCo, hv.HangHoiVien, @DaXuLyTruocDo AS DaThanhToanTruocDo
    FROM dbo.HOA_DON AS h
    LEFT JOIN dbo.LICH_SU_DIEM AS d ON d.MaHD = h.MaHD
    LEFT JOIN dbo.HOI_VIEN AS hv ON hv.MaHV = h.MaHV
    WHERE h.MaHD = @MaHD
    GROUP BY h.MaHD, h.TrangThai, h.HinhThucThanhToan, h.NgayThanhToan, h.TongTien, h.GiamGia, hv.DiemHienCo, hv.HangHoiVien;

    RETURN CASE WHEN @DaXuLyTruocDo = 1 THEN 1 ELSE 0 END;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_HuyHoaDonDaThanhToan
    @MaHD CHAR(10),
    @MaNVQuanLy CHAR(7),
    @ThoiDiem DATETIME2(0) = NULL,
    @TraKetQua BIT = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Now DATETIME2(0) = COALESCE(@ThoiDiem, SYSDATETIME());
    DECLARE @NgayHuy DATE = CONVERT(date, @Now);
    DECLARE @MaCN CHAR(4), @MaHV CHAR(10), @TrangThai NVARCHAR(20), @NgayThanhToan DATETIME2(0), @NgayTT DATE;
    DECLARE @ThucThu BIGINT, @DTSP BIGINT, @DTGoi BIGINT;
    DECLARE @DiemHienCo INT = 0, @DiemDaDung INT = 0, @DiemDaTich INT = 0, @ThuHoi INT = 0;
    DECLARE @MaSP CHAR(7), @SL INT, @MaGDM CHAR(10), @lock INT, @msg NVARCHAR(400);
    DECLARE @Goi TABLE (MaGoiDaMua CHAR(10) PRIMARY KEY, SoBuoiHoan INT NOT NULL DEFAULT 0);

    BEGIN TRANSACTION;

    EXEC @lock = sys.sp_getapplock @Resource = N'FitLife_XetHangHangDem', @LockMode = N'Shared',
                                   @LockOwner = N'Transaction', @LockTimeout = 5000;
    IF @lock < 0
        THROW 51011, N'Đang chạy xét hạng hằng đêm, vui lòng thử lại sau.', 1;

    SELECT @MaCN = MaCN, @MaHV = MaHV, @TrangThai = TrangThai, @NgayThanhToan = NgayThanhToan
    FROM dbo.HOA_DON WITH (UPDLOCK, HOLDLOCK)
    WHERE MaHD = @MaHD;

    IF @TrangThai IS NULL
        THROW 51001, N'Hóa đơn không tồn tại.', 1;
    IF @TrangThai = N'$(Canceled)'
        THROW 51021, N'Hóa đơn đã được hủy trước đó.', 1;
    IF @TrangThai <> N'$(InvoicePaid)'
        THROW 51022, N'Hóa đơn chưa thanh toán, không dùng thủ tục hủy hóa đơn đã thanh toán.', 1;
    IF NOT EXISTS (
        SELECT 1 FROM dbo.NHAN_VIEN
        WHERE MaNV = @MaNVQuanLy AND ChucVu = N'$(RoleManager)'
          AND TrangThaiLamViec = N'$(EmployeeWorking)' AND ChiNhanhHienTai = @MaCN)
        THROW 51023, N'Chỉ Quản lý đang làm tại chi nhánh của hóa đơn mới được hủy.', 1;
    IF @Now < @NgayThanhToan
        THROW 51025, N'Thời điểm hủy trước thời điểm thanh toán.', 1;
    IF @Now > DATEADD(day, 7, @NgayThanhToan)
        THROW 51024, N'Đã quá 7 ngày kể từ lúc thanh toán, không được hủy.', 1;

    SET @NgayTT = CONVERT(date, @NgayThanhToan);

    SELECT @ThucThu = SUM(CAST(SoLuong AS BIGINT) * DonGiaChot - GiamGiaDong),
           @DTSP = SUM(CASE WHEN LoaiDong = '$(LineProduct)' THEN CAST(SoLuong AS BIGINT) * DonGiaChot - GiamGiaDong ELSE 0 END),
           @DTGoi = SUM(CASE WHEN LoaiDong = '$(LinePackage)' THEN CAST(SoLuong AS BIGINT) * DonGiaChot - GiamGiaDong ELSE 0 END)
    FROM dbo.CHI_TIET_HOA_DON
    WHERE MaHD = @MaHD;

    IF @MaHV IS NOT NULL
        SELECT @DiemHienCo = DiemHienCo FROM dbo.HOI_VIEN WITH (UPDLOCK, HOLDLOCK) WHERE MaHV = @MaHV;

    INSERT @Goi (MaGoiDaMua) SELECT MaGoiDaMua FROM dbo.GOI_DA_MUA WHERE MaHD = @MaHD;
    SET @MaGDM = '';
    WHILE 1 = 1
    BEGIN
        SELECT TOP (1) @MaGDM = MaGoiDaMua FROM @Goi WHERE MaGoiDaMua > @MaGDM ORDER BY MaGoiDaMua;
        IF @@ROWCOUNT = 0 BREAK;
        SELECT @msg = TrangThai FROM dbo.GOI_DA_MUA WITH (UPDLOCK, HOLDLOCK) WHERE MaGoiDaMua = @MaGDM;
    END;

    IF EXISTS (SELECT 1 FROM dbo.CHECK_IN AS c JOIN @Goi AS g ON g.MaGoiDaMua = c.MaGoiDaMua)
    OR EXISTS (SELECT 1 FROM dbo.LICH_HEN_PT AS l JOIN @Goi AS g ON g.MaGoiDaMua = l.MaGoiDaMua
               WHERE l.TrangThai = N'$(PtCompleted)')
        THROW 51026, N'Gói của hóa đơn đã được sử dụng (có check-in hoặc buổi PT đã hoàn thành), không được hủy.', 1;

    SET @MaSP = '';
    WHILE 1 = 1
    BEGIN
        SELECT TOP (1) @MaSP = MaSP, @SL = SUM(SoLuong)
        FROM dbo.CHI_TIET_HOA_DON
        WHERE MaHD = @MaHD AND LoaiDong = '$(LineProduct)' AND MaSP > @MaSP
        GROUP BY MaSP
        ORDER BY MaSP;
        IF @@ROWCOUNT = 0 BREAK;

        UPDATE dbo.TON_KHO SET SoLuongTon = SoLuongTon + @SL WHERE MaCN = @MaCN AND MaSP = @MaSP;
        IF @@ROWCOUNT = 0
        BEGIN
            SET @msg = CONCAT(N'Không tìm thấy dòng tồn kho ', @MaCN, N'/', @MaSP, N' để hoàn.');
            THROW 51027, @msg, 1;
        END;
    END;

    DECLARE @LichHuy TABLE (MaGoiDaMua CHAR(10) NOT NULL);
    UPDATE l
    SET TrangThai = N'$(PtCanceled)', ThoiDiemHuy = @Now
    OUTPUT inserted.MaGoiDaMua INTO @LichHuy (MaGoiDaMua)
    FROM dbo.LICH_HEN_PT AS l
    JOIN @Goi AS g ON g.MaGoiDaMua = l.MaGoiDaMua
    WHERE l.TrangThai = N'$(PtBooked)';

    UPDATE g
    SET SoBuoiHoan = x.SoLich
    FROM @Goi AS g
    JOIN (SELECT MaGoiDaMua, COUNT(*) AS SoLich FROM @LichHuy GROUP BY MaGoiDaMua) AS x
      ON x.MaGoiDaMua = g.MaGoiDaMua;

    UPDATE p
    SET TrangThai = N'$(Canceled)',
        SoBuoiConLai = CASE WHEN p.SoBuoiConLai IS NULL THEN NULL ELSE p.SoBuoiConLai + g.SoBuoiHoan END
    FROM dbo.GOI_DA_MUA AS p
    JOIN @Goi AS g ON g.MaGoiDaMua = p.MaGoiDaMua;

    IF @MaHV IS NOT NULL
    BEGIN
        SELECT @DiemDaDung = COALESCE(-SUM(CASE WHEN Loai = N'$(PointUse)' THEN SoDiem END), 0),
               @DiemDaTich = COALESCE(SUM(CASE WHEN Loai = N'$(PointEarn)' THEN SoDiem END), 0)
        FROM dbo.LICH_SU_DIEM
        WHERE MaHD = @MaHD;

        SET @ThuHoi = CASE WHEN @DiemDaTich < @DiemHienCo + @DiemDaDung THEN @DiemDaTich ELSE @DiemHienCo + @DiemDaDung END;

        IF @DiemDaDung > 0
            INSERT dbo.LICH_SU_DIEM (MaGD, MaHV, MaHD, Loai, SoDiem, ThoiDiem, MaYeuCau)
            VALUES ('GD' + RIGHT('00000000' + CAST(NEXT VALUE FOR dbo.seq_MaGD AS VARCHAR(10)), 8),
                    @MaHV, @MaHD, N'$(PointRefund)', @DiemDaDung, @Now, 'HUY-' + @MaHD + '-HOAN');
        IF @ThuHoi > 0
            INSERT dbo.LICH_SU_DIEM (MaGD, MaHV, MaHD, Loai, SoDiem, ThoiDiem, MaYeuCau)
            VALUES ('GD' + RIGHT('00000000' + CAST(NEXT VALUE FOR dbo.seq_MaGD AS VARCHAR(10)), 8),
                    @MaHV, @MaHD, N'$(PointRevoke)', -@ThuHoi, @Now, 'HUY-' + @MaHD + '-THUHOI');

        UPDATE dbo.HOI_VIEN
        SET DiemHienCo = DiemHienCo + @DiemDaDung - @ThuHoi,
            ChiTieu12Thang = ChiTieu12Thang
                - CASE WHEN @NgayTT > DATEADD(month, -12, @NgayHuy) THEN @ThucThu ELSE 0 END
        WHERE MaHV = @MaHV;

        UPDATE dbo.TH_CHI_TIEU_NGAY WITH (UPDLOCK, HOLDLOCK)
        SET TongChiTieuHopLe = TongChiTieuHopLe - @ThucThu
        WHERE MaHV = @MaHV AND Ngay = @NgayTT AND TongChiTieuHopLe >= @ThucThu;
        IF @@ROWCOUNT = 0 AND @ThucThu > 0
            THROW 51027, N'Không tìm thấy chi tiêu ngày thanh toán gốc đủ để trừ, cần đối soát.', 1;
    END;

    UPDATE dbo.TH_DOANH_THU_NGAY WITH (UPDLOCK, HOLDLOCK)
    SET DoanhThuSP = DoanhThuSP - @DTSP, DoanhThuGoi = DoanhThuGoi - @DTGoi, SoHoaDon = SoHoaDon - 1
    WHERE Ngay = @NgayHuy AND MaCN = @MaCN;
    IF @@ROWCOUNT = 0
        INSERT dbo.TH_DOANH_THU_NGAY (Ngay, MaCN, DoanhThuSP, DoanhThuGoi, SoHoaDon)
        VALUES (@NgayHuy, @MaCN, -@DTSP, -@DTGoi, -1);

    UPDATE dbo.HOA_DON SET TrangThai = N'$(Canceled)', NgayHuy = @Now WHERE MaHD = @MaHD;

    COMMIT TRANSACTION;

    IF @TraKetQua = 1
        SELECT h.MaHD, h.TrangThai, h.NgayThanhToan, h.NgayHuy, h.TongTien - h.GiamGia AS GiaTriHoan,
               @DiemDaDung AS DiemHoan, @ThuHoi AS DiemThuHoi, @DiemDaTich - @ThuHoi AS DiemKhongThuHoiDuoc,
               (SELECT COUNT(*) FROM @Goi) AS SoGoiHuy, (SELECT SUM(SoBuoiHoan) FROM @Goi) AS SoLichPTHuy,
               hv.DiemHienCo, hv.HangHoiVien, hv.ChiTieu12Thang
        FROM dbo.HOA_DON AS h LEFT JOIN dbo.HOI_VIEN AS hv ON hv.MaHV = h.MaHV
        WHERE h.MaHD = @MaHD;
END;
GO
