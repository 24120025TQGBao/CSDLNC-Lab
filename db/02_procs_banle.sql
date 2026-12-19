:r db/constants.sql
-- =====================================================================
-- Phân hệ Bán lẻ, Tồn kho, Hóa đơn - Điểm thưởng (BL-TV) - Người phụ trách: Dung
-- FL-03 (KB7) usp_ThanhToanHoaDon
-- (FL-04 KB8 và FL-12 KB9 sẽ bổ sung vào file này.)
--
-- Chạy bằng sqlcmd từ thư mục gốc repo (cần :r db/constants.sql), ví dụ:
--   sqlcmd ... -d FitLifeHub -i db/02_procs_banle.sql
-- Sau khi nạp dữ liệu seed, chạy một lần: EXEC dbo.usp_DongBoMaBanLe;
--
-- Quy ước (đề xuất, chờ nhóm xác nhận):
--   * Tên proc: tiền tố usp_.
--   * Mã lỗi phân hệ bán lẻ: 51001-51099.
--   * Sinh mã mới bằng SEQUENCE: seq_MaGD (GDxxxxxxxx), seq_MaGoiDaMua (GMxxxxxxxx).
--   * MaYeuCau của bút toán điểm suy ra từ MaHD: 'TT-<MaHD>-DUNG', 'TT-<MaHD>-TICH'
--     (KB8 sẽ dùng 'HUY-<MaHD>-HOAN', 'HUY-<MaHD>-THUHOI'). UNIQUE(MaYeuCau) chặn ghi lặp.
--   * Applock 'FitLife_XetHangHangDem': KB7/KB8 giữ Shared, KB9 giữ    Exclusive
--     để tạm ngưng ghi bán lẻ khi xét hạng hàng loạt (demo-contract).
--
-- Mã lỗi:
--   51001 Hóa đơn không tồn tại
--   51002 Hóa đơn đã hủy, không thanh toán được
--   51003 Hóa đơn không có dòng
--   51004 Hình thức thanh toán không hợp lệ
--   51005 Khách vãng lai chỉ mua sản phẩm và không dùng điểm (BR16)
--   51006 Số điểm dùng âm hoặc vượt số dư
--   51007 Tiền giảm do điểm vượt 50% TongTien hoặc vượt số tiền sau ưu đãi hạng (BR26)
--   51008 Không đủ tồn kho (BR12)
--   51009 Chi nhánh bán không cung cấp dịch vụ PT/Spa của gói
--   51010 Thời điểm thanh toán trước NgayLap
--   51011 Đang chạy xét hạng hằng đêm, thử lại sau
-- =====================================================================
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

-- Đặt SEQUENCE lên trên mã lớn nhất đang có (chạy sau khi nạp seed). Không bao giờ lùi số.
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

-- =====================================================================
-- KB7 / FL-03. Thanh toán hóa đơn trong MỘT giao dịch.
-- Thứ tự khóa (docs/demo-contract.md): applock(S) -> HOA_DON -> HOI_VIEN -> TON_KHO (MaSP tăng dần)
--   -> GOI_DA_MUA -> LICH_SU_DIEM -> TH_CHI_TIEU_NGAY -> TH_DOANH_THU_NGAY.
-- CHI_TIET_HOA_DON được bảo vệ bởi khóa HOA_DON (mọi đường sửa dòng đều khóa hóa đơn trước).
-- Gọi lại với hóa đơn đã thanh toán: trả kết quả đã lưu, không ghi thêm (RETURN 1).
-- @ThoiDiem chỉ dùng khi test; để NULL thì lấy SYSDATETIME(). @TraKetQua = 0 để không trả result set (chạy hàng loạt).
-- =====================================================================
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

    -- (0) Không chạy song song với đợt xét hạng hằng đêm (KB9 giữ Exclusive).
    EXEC @lock = sys.sp_getapplock @Resource = N'FitLife_XetHangHangDem', @LockMode = N'Shared',
                                   @LockOwner = N'Transaction', @LockTimeout = 5000;
    IF @lock < 0
        THROW 51011, N'Đang chạy xét hạng hằng đêm, vui lòng thử lại sau.', 1;

    -- (1) Khóa hóa đơn theo PK rồi kiểm tra trạng thái.
    SELECT @MaCN = MaCN, @MaHV = MaHV, @TrangThai = TrangThai, @NgayLap = NgayLap
    FROM dbo.HOA_DON WITH (UPDLOCK, HOLDLOCK)
    WHERE MaHD = @MaHD;

    IF @TrangThai IS NULL
        THROW 51001, N'Hóa đơn không tồn tại.', 1;
    IF @TrangThai = N'$(Canceled)'
        THROW 51002, N'Hóa đơn đã hủy, không thể thanh toán.', 1;

    IF @TrangThai = N'$(InvoicePaid)'
    BEGIN
        -- Yêu cầu lặp (bấm lại, callback cổng thanh toán): không ghi gì thêm.
        SET @DaXuLyTruocDo = 1;
        COMMIT TRANSACTION;
    END
    ELSE
    BEGIN
        IF @Now < @NgayLap
            THROW 51010, N'Thời điểm thanh toán trước thời điểm lập hóa đơn.', 1;

        -- (2) Đọc dòng hóa đơn (đã được bảo vệ bởi khóa hóa đơn).
        INSERT @Lines (MaDong, LoaiDong, MaSP, MaGoi, SoLuong, ThanhTien)
        SELECT MaDong, LoaiDong, MaSP, MaGoi, SoLuong, CAST(SoLuong AS BIGINT) * DonGiaChot
        FROM dbo.CHI_TIET_HOA_DON
        WHERE MaHD = @MaHD;

        IF @@ROWCOUNT = 0
            THROW 51003, N'Hóa đơn không có dòng nào.', 1;
        IF @MaHV IS NULL AND (@DiemDung > 0 OR EXISTS (SELECT 1 FROM @Lines WHERE LoaiDong = '$(LinePackage)'))
            THROW 51005, N'Khách vãng lai chỉ được mua sản phẩm và không được dùng điểm.', 1;

        -- (3) Khóa hội viên trước tồn kho và gói.
        IF @MaHV IS NOT NULL
        BEGIN
            SELECT @DiemHienCo = DiemHienCo, @Hang = HangHoiVien
            FROM dbo.HOI_VIEN WITH (UPDLOCK, HOLDLOCK)
            WHERE MaHV = @MaHV;

            SET @TyLeHang = CASE @Hang WHEN '$(TierPlatinum)' THEN 10 WHEN '$(TierGold)' THEN 5 ELSE 0 END;
            IF @DiemDung > @DiemHienCo
                THROW 51006, N'Số điểm dùng vượt số dư điểm hiện có.', 1;
        END;

        -- (4) Chốt giảm giá dòng: ưu đãi hạng chỉ cho dòng SP (BR5), rồi phân bổ tiền giảm do điểm (BR26).
        UPDATE @Lines
        SET GiamHang = CASE WHEN LoaiDong = '$(LineProduct)' THEN ThanhTien * @TyLeHang / 100 ELSE 0 END;

        SELECT @TongTien = SUM(ThanhTien), @SauHang = SUM(ThanhTien - GiamHang) FROM @Lines;
        SET @TienDiem = CAST(@DiemDung AS BIGINT) * 1000;

        IF @TienDiem * 2 > @TongTien OR @TienDiem > @SauHang
            THROW 51007, N'Tiền giảm do điểm vượt một nửa tổng tiền hoặc vượt số tiền sau ưu đãi hạng.', 1;

        IF @TienDiem > 0
        BEGIN
            -- Theo tỷ lệ thành tiền sau ưu đãi hạng, làm tròn xuống đến đồng.
            UPDATE @Lines SET GiamDiem = (ThanhTien - GiamHang) * @TienDiem / @SauHang;
            SET @Du = @TienDiem - (SELECT SUM(GiamDiem) FROM @Lines);

            IF @Du > 0
            BEGIN
                -- Phần dư cộng vào dòng cuối còn đủ giá trị giảm.
                SELECT @DongCuoi = MAX(MaDong) FROM @Lines WHERE ThanhTien - GiamHang - GiamDiem >= @Du;
                IF @DongCuoi IS NOT NULL
                    UPDATE @Lines SET GiamDiem += @Du WHERE MaDong = @DongCuoi;
                ELSE
                BEGIN
                    -- Không dòng nào đủ: rải từ dòng cuối lên trong giới hạn còn lại của từng dòng.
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

        -- (5) Trừ tồn theo MaSP tăng dần, gộp số lượng của các dòng trùng mã (BR12).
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

        -- (6) Cấp gói Chưa kích hoạt cho từng dòng gói. PT/Spa áp dụng tại chi nhánh bán; Gym/Yoga/GroupX toàn chuỗi.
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
               -- Vé Spa lẻ có hạn ngay khi thanh toán (BR21/BR77); gói khác tính hạn lúc kích hoạt.
               CASE WHEN g.MaDV = '$(ServiceSpa)' AND g.SoBuoi IS NOT NULL THEN DATEADD(month, g.ThoiHanThang, @Now) END,
               g.SoBuoi,
               N'$(PackageInactive)'
        FROM @Lines AS l
        JOIN dbo.GOI_DICH_VU AS g ON g.MaGoi = l.MaGoi
        WHERE l.LoaiDong = '$(LinePackage)';

        -- (7) Điểm, chi tiêu, hạng (chỉ hóa đơn hội viên).
        IF @MaHV IS NOT NULL
        BEGIN
            SET @DiemTich = CAST(@ThucThu / 100000 AS INT);  -- BR27: FLOOR((TongTien - GiamGia) / 100000)

            IF @DiemDung > 0
                INSERT dbo.LICH_SU_DIEM (MaGD, MaHV, MaHD, Loai, SoDiem, ThoiDiem, MaYeuCau)
                VALUES ('GD' + RIGHT('00000000' + CAST(NEXT VALUE FOR dbo.seq_MaGD AS VARCHAR(10)), 8),
                        @MaHV, @MaHD, N'$(PointUse)', -@DiemDung, @Now, 'TT-' + @MaHD + '-DUNG');
            IF @DiemTich > 0
                INSERT dbo.LICH_SU_DIEM (MaGD, MaHV, MaHD, Loai, SoDiem, ThoiDiem, MaYeuCau)
                VALUES ('GD' + RIGHT('00000000' + CAST(NEXT VALUE FOR dbo.seq_MaGD AS VARCHAR(10)), 8),
                        @MaHV, @MaHD, N'$(PointEarn)', @DiemTich, @Now, 'TT-' + @MaHD + '-TICH');

            -- Nâng hạng ngay khi đủ (BR32); hạ hạng để KB9 xử lý.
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

        -- (8) Doanh thu ngày theo chi nhánh: bút toán dương ở ngày thanh toán.
        UPDATE dbo.TH_DOANH_THU_NGAY WITH (UPDLOCK, HOLDLOCK)
        SET DoanhThuSP = DoanhThuSP + @DTSP, DoanhThuGoi = DoanhThuGoi + @DTGoi, SoHoaDon = SoHoaDon + 1
        WHERE Ngay = @Ngay AND MaCN = @MaCN;
        IF @@ROWCOUNT = 0
            INSERT dbo.TH_DOANH_THU_NGAY (Ngay, MaCN, DoanhThuSP, DoanhThuGoi, SoHoaDon)
            VALUES (@Ngay, @MaCN, @DTSP, @DTGoi, 1);

        -- (9) Chốt hóa đơn.
        UPDATE dbo.HOA_DON
        SET TrangThai = N'$(InvoicePaid)', HinhThucThanhToan = @HinhThucThanhToan, NgayThanhToan = @Now,
            TongTien = @TongTien, GiamGia = @GiamGia
        WHERE MaHD = @MaHD;

        COMMIT TRANSACTION;
    END;

    -- Kết quả (đọc lại dữ liệu đã lưu, giống nhau cho lần đầu và lần gọi lặp).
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
