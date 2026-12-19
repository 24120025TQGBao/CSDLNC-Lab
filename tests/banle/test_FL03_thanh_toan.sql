:r db/constants.sql
-- =====================================================================
-- Test FL-03 (KB7) usp_ThanhToanHoaDon trên bộ dữ liệu smoke.
-- CHẠY TRÊN BẢN SAO (FitLifeHub_Test), vì test thanh toán thật các hóa đơn.
--   sqlcmd ... -d FitLifeHub_Test -i tests/banle/test_FL03_thanh_toan.sql
-- Trong SSMS: bật Query > SQLCMD Mode, mở file từ thư mục gốc repo.
-- Kết quả: bảng cuối cùng liệt kê từng ca ĐẠT / LỖI / BỎ QUA.
-- =====================================================================
SET NOCOUNT ON;
SET XACT_ABORT OFF;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF OBJECT_ID('tempdb..#KQ') IS NOT NULL DROP TABLE #KQ;
CREATE TABLE #KQ (STT INT IDENTITY PRIMARY KEY, Ca NVARCHAR(120), KetQua NVARCHAR(10), GhiChu NVARCHAR(1000));
GO

-- Chạy 1 lần thanh toán, chụp trạng thái trước/sau và kiểm tra.
--   @LoiMongDoi = 0  : mong thanh toán thành công
--   @LoiMongDoi = -1 : mong là lần gọi lặp (RETURN 1, không ghi gì thêm)
--   @LoiMongDoi > 0  : mong báo đúng mã lỗi đó và không có thay đổi nào
CREATE PROCEDURE #ChayThanhToan
    @Ca NVARCHAR(120), @MaHD CHAR(10), @DiemDung INT = 0, @LoiMongDoi INT = 0,
    @HinhThuc NVARCHAR(20) = N'Tiền mặt'
AS
BEGIN
    SET NOCOUNT ON;
    IF @MaHD IS NULL
    BEGIN
        INSERT #KQ (Ca, KetQua, GhiChu) VALUES (@Ca, N'BỎ QUA', N'Không tìm thấy hóa đơn phù hợp trong dữ liệu.');
        RETURN;
    END;

    DECLARE @t DATETIME2(0) = '2026-12-12T10:00:00', @Ngay DATE = '2026-12-12';
    DECLARE @MaCN CHAR(4), @MaHV CHAR(10), @TT0 NVARCHAR(20), @GiamDong0 BIGINT;
    SELECT @MaCN = MaCN, @MaHV = MaHV, @TT0 = TrangThai FROM dbo.HOA_DON WHERE MaHD = @MaHD;
    SELECT @GiamDong0 = SUM(CAST(GiamGiaDong AS BIGINT)) FROM dbo.CHI_TIET_HOA_DON WHERE MaHD = @MaHD;

    SELECT MaCN, MaSP, SoLuongTon INTO #Ton0 FROM dbo.TON_KHO;
    DECLARE @Diem0 INT, @CT0 DECIMAL(12,2), @Hang0 VARCHAR(8), @CTN0 DECIMAL(12,2) = 0,
            @DTSP0 DECIMAL(12,2) = 0, @DTG0 DECIMAL(12,2) = 0, @SoHD0 INT = 0, @LSD0 INT, @GDM0 INT;
    SELECT @Diem0 = DiemHienCo, @CT0 = ChiTieu12Thang, @Hang0 = HangHoiVien FROM dbo.HOI_VIEN WHERE MaHV = @MaHV;
    SELECT @CTN0 = TongChiTieuHopLe FROM dbo.TH_CHI_TIEU_NGAY WHERE MaHV = @MaHV AND Ngay = @Ngay;
    SELECT @DTSP0 = DoanhThuSP, @DTG0 = DoanhThuGoi, @SoHD0 = SoHoaDon FROM dbo.TH_DOANH_THU_NGAY WHERE Ngay = @Ngay AND MaCN = @MaCN;
    SELECT @LSD0 = COUNT(*) FROM dbo.LICH_SU_DIEM WHERE MaHD = @MaHD;
    SELECT @GDM0 = COUNT(*) FROM dbo.GOI_DA_MUA WHERE MaHD = @MaHD;

    DECLARE @rc INT = NULL, @err INT = 0, @errmsg NVARCHAR(4000) = N'';
    BEGIN TRY
        EXEC @rc = dbo.usp_ThanhToanHoaDon @MaHD = @MaHD, @HinhThucThanhToan = @HinhThuc,
                                           @DiemDung = @DiemDung, @ThoiDiem = @t, @TraKetQua = 0;
    END TRY
    BEGIN CATCH
        SELECT @err = ERROR_NUMBER(), @errmsg = ERROR_MESSAGE();
        IF XACT_STATE() <> 0 ROLLBACK;
    END CATCH;

    -- Trạng thái sau
    DECLARE @TT1 NVARCHAR(20), @Diem1 INT, @CT1 DECIMAL(12,2), @Hang1 VARCHAR(8), @CTN1 DECIMAL(12,2) = 0,
            @DTSP1 DECIMAL(12,2) = 0, @DTG1 DECIMAL(12,2) = 0, @SoHD1 INT = 0, @LSD1 INT, @GDM1 INT,
            @GiamDong1 BIGINT, @TonDoi INT;
    SELECT @TT1 = TrangThai FROM dbo.HOA_DON WHERE MaHD = @MaHD;
    SELECT @GiamDong1 = SUM(CAST(GiamGiaDong AS BIGINT)) FROM dbo.CHI_TIET_HOA_DON WHERE MaHD = @MaHD;
    SELECT @Diem1 = DiemHienCo, @CT1 = ChiTieu12Thang, @Hang1 = HangHoiVien FROM dbo.HOI_VIEN WHERE MaHV = @MaHV;
    SELECT @CTN1 = TongChiTieuHopLe FROM dbo.TH_CHI_TIEU_NGAY WHERE MaHV = @MaHV AND Ngay = @Ngay;
    SELECT @DTSP1 = DoanhThuSP, @DTG1 = DoanhThuGoi, @SoHD1 = SoHoaDon FROM dbo.TH_DOANH_THU_NGAY WHERE Ngay = @Ngay AND MaCN = @MaCN;
    SELECT @LSD1 = COUNT(*) FROM dbo.LICH_SU_DIEM WHERE MaHD = @MaHD;
    SELECT @GDM1 = COUNT(*) FROM dbo.GOI_DA_MUA WHERE MaHD = @MaHD;

    DECLARE @loi NVARCHAR(1000) = N'';

    IF @LoiMongDoi <> 0
    BEGIN
        -- Lỗi mong đợi hoặc gọi lặp: không được thay đổi gì.
        SELECT @TonDoi = COUNT(*) FROM #Ton0 AS a JOIN dbo.TON_KHO AS b ON b.MaCN = a.MaCN AND b.MaSP = a.MaSP
        WHERE a.SoLuongTon <> b.SoLuongTon;
        IF @LoiMongDoi > 0 AND @err <> @LoiMongDoi
            SET @loi += CONCAT(N'Mong lỗi ', @LoiMongDoi, N' nhưng nhận ', @err, N' ', @errmsg, N'. ');
        IF @LoiMongDoi = -1 AND (@err <> 0 OR ISNULL(@rc, -99) <> 1)
            SET @loi += CONCAT(N'Mong RETURN 1 (gọi lặp) nhưng rc=', @rc, N', lỗi ', @err, N' ', @errmsg, N'. ');
        IF ISNULL(@TT0, N'') <> ISNULL(@TT1, N'') SET @loi += N'Trạng thái hóa đơn bị đổi. ';
        IF ISNULL(@GiamDong0, -1) <> ISNULL(@GiamDong1, -1) SET @loi += N'GiamGiaDong bị đổi. ';
        IF @TonDoi > 0 SET @loi += N'Tồn kho bị đổi. ';
        IF ISNULL(@Diem0, -1) <> ISNULL(@Diem1, -1) OR ISNULL(@CT0, -1) <> ISNULL(@CT1, -1) SET @loi += N'Điểm/chi tiêu hội viên bị đổi. ';
        IF @CTN0 <> @CTN1 SET @loi += N'TH_CHI_TIEU_NGAY bị đổi. ';
        IF @DTSP0 <> @DTSP1 OR @DTG0 <> @DTG1 OR @SoHD0 <> @SoHD1 SET @loi += N'TH_DOANH_THU_NGAY bị đổi. ';
        IF @LSD0 <> @LSD1 SET @loi += N'Có thêm bút toán điểm. ';
        IF @GDM0 <> @GDM1 SET @loi += N'Có thêm gói đã mua. ';
    END
    ELSE IF @err <> 0
        SET @loi = CONCAT(N'Lỗi bất ngờ ', @err, N': ', @errmsg);
    ELSE
    BEGIN
        DECLARE @TongTien BIGINT, @GiamGia BIGINT, @Net BIGINT, @TongDong BIGINT, @GiamDongTong BIGINT,
                @NetSP BIGINT, @NetGoi BIGINT, @SoGoi INT, @TyLe INT, @GiamHangMin BIGINT, @DongVuot INT,
                @DiemTich INT, @HangMongDoi VARCHAR(8);
        SELECT @TongTien = CAST(TongTien AS BIGINT), @GiamGia = CAST(GiamGia AS BIGINT) FROM dbo.HOA_DON WHERE MaHD = @MaHD;
        SET @Net = @TongTien - @GiamGia;
        SET @TyLe = CASE @Hang0 COLLATE DATABASE_DEFAULT WHEN '$(TierPlatinum)' THEN 10 WHEN '$(TierGold)' THEN 5 ELSE 0 END;
        SELECT @TongDong = SUM(CAST(SoLuong AS BIGINT) * DonGiaChot),
               @GiamDongTong = SUM(CAST(GiamGiaDong AS BIGINT)),
               @NetSP = SUM(CASE WHEN LoaiDong = '$(LineProduct)' THEN CAST(SoLuong AS BIGINT) * DonGiaChot - GiamGiaDong ELSE 0 END),
               @NetGoi = SUM(CASE WHEN LoaiDong = '$(LinePackage)' THEN CAST(SoLuong AS BIGINT) * DonGiaChot - GiamGiaDong ELSE 0 END),
               @SoGoi = SUM(CASE WHEN LoaiDong = '$(LinePackage)' THEN 1 ELSE 0 END),
               @GiamHangMin = SUM(CASE WHEN LoaiDong = '$(LineProduct)' THEN CAST(SoLuong AS BIGINT) * DonGiaChot * @TyLe / 100 ELSE 0 END),
               @DongVuot = SUM(CASE WHEN GiamGiaDong > CAST(SoLuong AS BIGINT) * DonGiaChot THEN 1 ELSE 0 END)
        FROM dbo.CHI_TIET_HOA_DON WHERE MaHD = @MaHD;

        IF @TT1 COLLATE DATABASE_DEFAULT <> N'$(InvoicePaid)' SET @loi += N'Hóa đơn chưa chuyển Đã thanh toán. ';
        IF @rc <> 0 SET @loi += CONCAT(N'RETURN ', @rc, N' (mong 0). ');
        IF @TongTien <> @TongDong OR @GiamGia <> @GiamDongTong SET @loi += N'TongTien/GiamGia không khớp dòng. ';
        IF @DongVuot > 0 SET @loi += N'Có dòng giảm quá thành tiền. ';
        IF @GiamDongTong <> @GiamHangMin + CAST(@DiemDung AS BIGINT) * 1000
            SET @loi += CONCAT(N'Tổng giảm ', @GiamDongTong, N' <> ưu đãi hạng ', @GiamHangMin, N' + điểm ', @DiemDung * 1000, N'. ');

        -- Tồn kho: mỗi MaSP của hóa đơn giảm đúng tổng số lượng, các dòng khác không đổi.
        SELECT @TonDoi = COUNT(*)
        FROM #Ton0 AS a
        JOIN dbo.TON_KHO AS b ON b.MaCN = a.MaCN AND b.MaSP = a.MaSP
        LEFT JOIN (SELECT MaSP, SUM(SoLuong) AS SL FROM dbo.CHI_TIET_HOA_DON
                   WHERE MaHD = @MaHD AND LoaiDong = '$(LineProduct)' GROUP BY MaSP) AS c
               ON c.MaSP = a.MaSP AND a.MaCN = @MaCN
        WHERE b.SoLuongTon <> a.SoLuongTon - ISNULL(c.SL, 0);
        IF @TonDoi > 0 SET @loi += N'Tồn kho không giảm đúng. ';

        -- Gói đã mua
        IF @GDM1 - @GDM0 <> @SoGoi SET @loi += CONCAT(N'Số gói tạo ', @GDM1 - @GDM0, N' <> số dòng gói ', @SoGoi, N'. ');
        IF EXISTS (SELECT 1 FROM dbo.GOI_DA_MUA AS p JOIN dbo.GOI_DICH_VU AS g ON g.MaGoi = p.MaGoi
                   WHERE p.MaHD = @MaHD AND (
                         p.TrangThai <> N'$(PackageInactive)' OR p.NgayKichHoat IS NOT NULL
                      OR ISNULL(p.SoBuoiConLai, -1) <> ISNULL(g.SoBuoi, -1)
                      OR (g.MaDV IN ('$(ServicePt)', '$(ServiceSpa)') AND ISNULL(p.MaCNApDung, '') <> @MaCN)
                      OR (g.MaDV NOT IN ('$(ServicePt)', '$(ServiceSpa)') AND p.MaCNApDung IS NOT NULL)
                      OR (g.MaDV = '$(ServiceSpa)' AND g.SoBuoi IS NOT NULL AND ISNULL(p.NgayHetHan, '19000101') <> DATEADD(month, g.ThoiHanThang, @t))
                      OR (NOT (g.MaDV = '$(ServiceSpa)' AND g.SoBuoi IS NOT NULL) AND p.NgayHetHan IS NOT NULL)))
            SET @loi += N'Gói đã mua sai trạng thái/MaCNApDung/hạn/số buổi. ';

        -- Doanh thu ngày
        IF @DTSP1 - @DTSP0 <> @NetSP OR @DTG1 - @DTG0 <> @NetGoi OR @SoHD1 - @SoHD0 <> 1
            SET @loi += N'TH_DOANH_THU_NGAY không cộng đúng. ';

        -- Hội viên
        IF @MaHV IS NULL
        BEGIN
            IF @LSD1 <> @LSD0 SET @loi += N'Khách vãng lai mà có bút toán điểm. ';
        END
        ELSE
        BEGIN
            SET @DiemTich = CAST(@Net / 100000 AS INT);
            SET @HangMongDoi = CASE WHEN @CT0 + @Net >= 50000000 THEN '$(TierPlatinum)'
                                    WHEN @CT0 + @Net >= 20000000 AND @Hang0 COLLATE DATABASE_DEFAULT = '$(TierSilver)' THEN '$(TierGold)'
                                    ELSE @Hang0 COLLATE DATABASE_DEFAULT END;
            IF @Diem1 - @Diem0 <> @DiemTich - @DiemDung
                SET @loi += CONCAT(N'Điểm đổi ', @Diem1 - @Diem0, N', mong ', @DiemTich - @DiemDung, N'. ');
            IF @Diem1 <> (SELECT SUM(SoDiem) FROM dbo.LICH_SU_DIEM WHERE MaHV = @MaHV)
                SET @loi += N'DiemHienCo không khớp tổng LICH_SU_DIEM. ';
            IF @CT1 - @CT0 <> @Net SET @loi += N'ChiTieu12Thang không cộng đúng. ';
            IF @CTN1 - @CTN0 <> @Net SET @loi += N'TH_CHI_TIEU_NGAY không cộng đúng. ';
            IF @Hang1 <> @HangMongDoi SET @loi += CONCAT(N'Hạng ', @Hang1, N', mong ', @HangMongDoi, N'. ');
        END;
    END;

    INSERT #KQ (Ca, KetQua, GhiChu)
    VALUES (CONCAT(@Ca, N' [', @MaHD, N']'), CASE WHEN @loi COLLATE DATABASE_DEFAULT = N'' THEN N'ĐẠT' ELSE N'LỖI' END,
            CASE WHEN @loi COLLATE DATABASE_DEFAULT = N'' THEN NULLIF(@errmsg COLLATE DATABASE_DEFAULT, N'') ELSE @loi COLLATE DATABASE_DEFAULT END);
END;
GO

-- Bảo đảm SEQUENCE đã ở trên mã lớn nhất của dữ liệu seed.
EXEC dbo.usp_DongBoMaBanLe;
GO

DECLARE @hd CHAR(10), @diem INT, @MaCN CHAR(4), @tonCu INT;

-- C01: Hội viên, 2 dòng trùng SP00001 (gộp số lượng khi trừ tồn).
SELECT TOP (1) @hd = h.MaHD FROM dbo.HOA_DON AS h
WHERE h.TrangThai = N'$(InvoicePending)' AND h.MaHV IS NOT NULL
  AND (SELECT COUNT(*) FROM dbo.CHI_TIET_HOA_DON d WHERE d.MaHD = h.MaHD) = 2
  AND NOT EXISTS (SELECT 1 FROM dbo.CHI_TIET_HOA_DON d WHERE d.MaHD = h.MaHD AND ISNULL(d.MaSP, '') <> 'SP00001')
ORDER BY h.MaHD;
EXEC #ChayThanhToan N'C01 Hội viên, 2 dòng trùng SP00001', @hd;

-- C02: Gọi lại đúng hóa đơn C01 (bấm lại / callback lặp) -> trả kết quả cũ, không ghi thêm.
EXEC #ChayThanhToan N'C02 Gọi thanh toán lặp', @hd, 0, -1;

-- C03: SP + gói GYM12 (gói toàn chuỗi: MaCNApDung NULL).
SET @hd = NULL;
SELECT TOP (1) @hd = h.MaHD FROM dbo.HOA_DON AS h
WHERE h.TrangThai = N'$(InvoicePending)' AND h.MaHV IS NOT NULL
  AND EXISTS (SELECT 1 FROM dbo.CHI_TIET_HOA_DON d WHERE d.MaHD = h.MaHD AND d.MaGoi = 'GYM12')
  AND EXISTS (SELECT 1 FROM dbo.CHI_TIET_HOA_DON d WHERE d.MaHD = h.MaHD AND d.LoaiDong = '$(LineProduct)')
ORDER BY h.MaHD;
EXEC #ChayThanhToan N'C03 SP + gói GYM12', @hd;

-- C04: SP + vé Spa lẻ SPA1 (MaCNApDung = chi nhánh bán, hạn tính ngay).
SET @hd = NULL;
SELECT TOP (1) @hd = h.MaHD FROM dbo.HOA_DON AS h
WHERE h.TrangThai = N'$(InvoicePending)' AND h.MaHV IS NOT NULL
  AND EXISTS (SELECT 1 FROM dbo.CHI_TIET_HOA_DON d WHERE d.MaHD = h.MaHD AND d.MaGoi = 'SPA1')
ORDER BY h.MaHD;
EXEC #ChayThanhToan N'C04 SP + vé Spa lẻ', @hd;

-- C05: Khách vãng lai mua SP (không điểm, không chi tiêu).
SET @hd = NULL;
SELECT TOP (1) @hd = h.MaHD FROM dbo.HOA_DON AS h
WHERE h.TrangThai = N'$(InvoicePending)' AND h.MaHV IS NULL
  AND NOT EXISTS (SELECT 1 FROM dbo.CHI_TIET_HOA_DON d WHERE d.MaHD = h.MaHD AND d.LoaiDong = '$(LinePackage)')
ORDER BY h.MaHD;
EXEC #ChayThanhToan N'C05 Khách vãng lai mua SP', @hd;

-- C06: Khách vãng lai dùng điểm -> 51005.
SET @hd = NULL;
SELECT TOP (1) @hd = h.MaHD FROM dbo.HOA_DON AS h
WHERE h.TrangThai = N'$(InvoicePending)' AND h.MaHV IS NULL ORDER BY h.MaHD;
EXEC #ChayThanhToan N'C06 Vãng lai dùng điểm bị chặn', @hd, 1, 51005;

-- C07: Hội viên Gold/Platinum mua SP -> giảm 5%/10% trên dòng SP.
SET @hd = NULL;
SELECT TOP (1) @hd = h.MaHD FROM dbo.HOA_DON AS h JOIN dbo.HOI_VIEN AS v ON v.MaHV = h.MaHV
WHERE h.TrangThai = N'$(InvoicePending)' AND v.HangHoiVien IN ('$(TierGold)', '$(TierPlatinum)')
  AND EXISTS (SELECT 1 FROM dbo.CHI_TIET_HOA_DON d WHERE d.MaHD = h.MaHD AND d.LoaiDong = '$(LineProduct)')
  AND NOT EXISTS (SELECT 1 FROM dbo.CHI_TIET_HOA_DON d JOIN dbo.TON_KHO t ON t.MaSP = d.MaSP AND t.MaCN = h.MaCN
                  WHERE d.MaHD = h.MaHD AND t.SoLuongTon < d.SoLuong)
ORDER BY h.MaHD;
EXEC #ChayThanhToan N'C07 Ưu đãi hạng Gold/Platinum', @hd;

-- C08: Dùng điểm trên hóa đơn nhiều dòng -> phân bổ theo tỷ lệ, tổng khớp từng đồng.
SET @hd = NULL;
SELECT TOP (1) @hd = h.MaHD, @diem = CASE WHEN v.DiemHienCo < h.TongTien / 2000 THEN v.DiemHienCo ELSE CAST(h.TongTien / 2000 AS INT) END
FROM dbo.HOA_DON AS h JOIN dbo.HOI_VIEN AS v ON v.MaHV = h.MaHV
WHERE h.TrangThai = N'$(InvoicePending)' AND v.DiemHienCo >= 7
  AND (SELECT COUNT(*) FROM dbo.CHI_TIET_HOA_DON d WHERE d.MaHD = h.MaHD) >= 2
  AND NOT EXISTS (SELECT 1 FROM dbo.CHI_TIET_HOA_DON d JOIN dbo.TON_KHO t ON t.MaSP = d.MaSP AND t.MaCN = h.MaCN
                  WHERE d.MaHD = h.MaHD AND t.SoLuongTon < d.SoLuong)
ORDER BY h.MaHD;
-- Bớt 1 điểm để số tiền giảm lẻ, thường tạo phần dư khi phân bổ.
IF @diem >= 2 SET @diem = @diem - 1;
EXEC #ChayThanhToan N'C08 Dùng điểm, phân bổ nhiều dòng', @hd, @diem;

-- C09: Dùng điểm vượt số dư -> 51006.
SET @hd = NULL;
SELECT TOP (1) @hd = h.MaHD, @diem = v.DiemHienCo + 1 FROM dbo.HOA_DON AS h JOIN dbo.HOI_VIEN AS v ON v.MaHV = h.MaHV
WHERE h.TrangThai = N'$(InvoicePending)' ORDER BY h.MaHD;
EXEC #ChayThanhToan N'C09 Dùng điểm vượt số dư', @hd, @diem, 51006;

-- C10: Dùng điểm vượt 50% tổng tiền -> 51007.
SET @hd = NULL;
SELECT TOP (1) @hd = h.MaHD, @diem = CAST(h.TongTien / 2000 AS INT) + 1
FROM dbo.HOA_DON AS h JOIN dbo.HOI_VIEN AS v ON v.MaHV = h.MaHV
WHERE h.TrangThai = N'$(InvoicePending)' AND v.DiemHienCo > h.TongTien / 2000 + 1
ORDER BY h.MaHD;
EXEC #ChayThanhToan N'C10 Dùng điểm vượt 50% tổng tiền', @hd, @diem, 51007;

-- C11: Thiếu tồn -> 51008, mọi thay đổi bị hoàn lại (kể cả GiamGiaDong đã chốt).
SET @hd = NULL;
SELECT TOP (1) @hd = h.MaHD, @MaCN = h.MaCN FROM dbo.HOA_DON AS h
WHERE h.TrangThai = N'$(InvoicePending)' AND h.MaHV IS NOT NULL
  AND EXISTS (SELECT 1 FROM dbo.CHI_TIET_HOA_DON d WHERE d.MaHD = h.MaHD AND d.MaSP = 'SP00005')
ORDER BY h.MaHD;
IF @hd IS NOT NULL
BEGIN
    SELECT @tonCu = SoLuongTon FROM dbo.TON_KHO WHERE MaCN = @MaCN AND MaSP = 'SP00005';
    UPDATE dbo.TON_KHO SET SoLuongTon = 1 WHERE MaCN = @MaCN AND MaSP = 'SP00005';  -- hóa đơn cần 2
    EXEC #ChayThanhToan N'C11 Thiếu tồn SP00005 -> rollback', @hd, 0, 51008;
    UPDATE dbo.TON_KHO SET SoLuongTon = @tonCu WHERE MaCN = @MaCN AND MaSP = 'SP00005';
END
ELSE EXEC #ChayThanhToan N'C11 Thiếu tồn SP00005 -> rollback', NULL;

-- C12: Hóa đơn đã hủy -> 51002.
SET @hd = NULL;
SELECT TOP (1) @hd = MaHD FROM dbo.HOA_DON WHERE TrangThai = N'$(Canceled)' ORDER BY MaHD;
EXEC #ChayThanhToan N'C12 Hóa đơn đã hủy', @hd, 0, 51002;

-- C13: Hóa đơn không tồn tại -> 51001.
EXEC #ChayThanhToan N'C13 Hóa đơn không tồn tại', 'HD99999999', 0, 51001;

-- C14: Hình thức thanh toán sai -> 51004.
SET @hd = NULL;
SELECT TOP (1) @hd = MaHD FROM dbo.HOA_DON WHERE TrangThai = N'$(InvoicePending)' ORDER BY MaHD;
EXEC #ChayThanhToan N'C14 Hình thức thanh toán không hợp lệ', @hd, 0, 51004, N'Bitcoin';
GO

-- C15: Thanh toán hàng loạt mọi hóa đơn chờ còn lại (bỏ qua ca thiếu tồn), rồi đối soát toàn DB.
DECLARE @hd CHAR(10), @ok INT = 0, @thieuTon INT = 0, @khac INT = 0, @msg NVARCHAR(4000) = N'';
DECLARE c CURSOR LOCAL FAST_FORWARD FOR
    SELECT MaHD FROM dbo.HOA_DON WHERE TrangThai = N'$(InvoicePending)' ORDER BY MaHD;
OPEN c;
FETCH NEXT FROM c INTO @hd;
WHILE @@FETCH_STATUS = 0
BEGIN
    BEGIN TRY
        EXEC dbo.usp_ThanhToanHoaDon @MaHD = @hd, @HinhThucThanhToan = N'Thẻ', @ThoiDiem = '2026-12-12T11:00:00', @TraKetQua = 0;
        SET @ok += 1;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK;
        IF ERROR_NUMBER() = 51008 SET @thieuTon += 1;
        ELSE BEGIN SET @khac += 1; SET @msg += CONCAT(@hd, N': ', ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N'; '); END
    END CATCH;
    FETCH NEXT FROM c INTO @hd;
END;
CLOSE c; DEALLOCATE c;
INSERT #KQ (Ca, KetQua, GhiChu)
VALUES (N'C15a Thanh toán hàng loạt hóa đơn chờ', CASE WHEN @khac = 0 THEN N'ĐẠT' ELSE N'LỖI' END,
        CONCAT(N'Thành công ', @ok, N', thiếu tồn ', @thieuTon, N', lỗi khác ', @khac, N'. ', @msg));
GO

-- C15b: Đối soát toàn DB (cùng logic verify.sql 50101, 50102 (điểm), 50103, 50104, 50105, 50107/50113).
DECLARE @loi NVARCHAR(1000) = N'';
IF EXISTS (
    SELECT 1 FROM dbo.HOA_DON AS h
    OUTER APPLY (SELECT COUNT(*) AS SoDong, SUM(CAST(d.SoLuong AS bigint) * d.DonGiaChot) AS TongTien,
                        SUM(CAST(d.GiamGiaDong AS bigint)) AS GiamGia
                 FROM dbo.CHI_TIET_HOA_DON AS d WHERE d.MaHD = h.MaHD) AS t
    WHERE t.SoDong = 0 OR h.TongTien <> t.TongTien OR h.GiamGia <> t.GiamGia)
    SET @loi += N'50101 tổng hóa đơn; ';
IF EXISTS (
    SELECT 1 FROM dbo.HOI_VIEN AS h
    LEFT JOIN (SELECT MaHV, SUM(SoDiem) AS Diem FROM dbo.LICH_SU_DIEM GROUP BY MaHV) AS p ON p.MaHV = h.MaHV
    WHERE h.DiemHienCo <> COALESCE(p.Diem, 0))
    SET @loi += N'50102 số dư điểm; ';
IF EXISTS (
    SELECT 1 FROM dbo.LICH_SU_DIEM AS l JOIN dbo.HOA_DON AS h ON h.MaHD = l.MaHD
    WHERE h.MaHV IS NULL OR h.MaHV <> l.MaHV OR h.NgayThanhToan IS NULL)
    SET @loi += N'50103 điểm thuộc hóa đơn; ';
IF EXISTS (
    SELECT 1 FROM dbo.TH_CHI_TIEU_NGAY AS t
    FULL JOIN (SELECT MaHV, CONVERT(date, NgayThanhToan) AS Ngay, SUM(TongTien - GiamGia) AS ChiTieu
               FROM dbo.HOA_DON WHERE TrangThai = N'$(InvoicePaid)' AND MaHV IS NOT NULL
               GROUP BY MaHV, CONVERT(date, NgayThanhToan)) AS a ON a.MaHV = t.MaHV AND a.Ngay = t.Ngay
    WHERE COALESCE(t.TongChiTieuHopLe, 0) <> COALESCE(a.ChiTieu, 0))
    SET @loi += N'50104 chi tiêu ngày; ';
-- Cache 12 tháng: cửa sổ đến hết 12/12/2026 (AsOf = 13/12).
IF EXISTS (
    SELECT 1 FROM dbo.HOI_VIEN AS h
    LEFT JOIN (SELECT MaHV, SUM(TongChiTieuHopLe) AS ChiTieu FROM dbo.TH_CHI_TIEU_NGAY
               WHERE Ngay >= DATEADD(month, -12, CAST('2026-12-12' AS date)) AND Ngay < '2026-12-13' GROUP BY MaHV) AS s
           ON s.MaHV = h.MaHV
    WHERE h.ChiTieu12Thang <> COALESCE(s.ChiTieu, 0)
       OR h.HangHoiVien <> CASE WHEN s.ChiTieu >= 50000000 THEN '$(TierPlatinum)'
                                WHEN s.ChiTieu >= 20000000 THEN '$(TierGold)' ELSE '$(TierSilver)' END)
    SET @loi += N'Cache ChiTieu12Thang/hạng; ';

SELECT MaHD,
       SUM(CASE WHEN LoaiDong = '$(LineProduct)' THEN CAST(SoLuong AS bigint) * DonGiaChot - GiamGiaDong ELSE 0 END) AS DoanhThuSP,
       SUM(CASE WHEN LoaiDong = '$(LinePackage)' THEN CAST(SoLuong AS bigint) * DonGiaChot - GiamGiaDong ELSE 0 END) AS DoanhThuGoi
INTO #Rev FROM dbo.CHI_TIET_HOA_DON GROUP BY MaHD;
WITH postings AS (
    SELECT CONVERT(date, h.NgayThanhToan) AS Ngay, h.MaCN, r.DoanhThuSP, r.DoanhThuGoi, 1 AS SoHoaDon
    FROM dbo.HOA_DON AS h JOIN #Rev AS r ON r.MaHD = h.MaHD WHERE h.NgayThanhToan IS NOT NULL
    UNION ALL
    SELECT CONVERT(date, h.NgayHuy), h.MaCN, -r.DoanhThuSP, -r.DoanhThuGoi, -1
    FROM dbo.HOA_DON AS h JOIN #Rev AS r ON r.MaHD = h.MaHD WHERE h.NgayThanhToan IS NOT NULL AND h.NgayHuy IS NOT NULL
), daily AS (
    SELECT Ngay, MaCN, SUM(DoanhThuSP) AS DoanhThuSP, SUM(DoanhThuGoi) AS DoanhThuGoi, SUM(SoHoaDon) AS SoHoaDon
    FROM postings GROUP BY Ngay, MaCN
)
SELECT @loi += CASE WHEN COUNT(*) > 0 THEN N'50105 doanh thu ngày; ' ELSE N'' END
FROM dbo.TH_DOANH_THU_NGAY AS t FULL JOIN daily AS a ON a.Ngay = t.Ngay AND a.MaCN = t.MaCN
WHERE COALESCE(t.DoanhThuSP, 0) <> COALESCE(a.DoanhThuSP, 0)
   OR COALESCE(t.DoanhThuGoi, 0) <> COALESCE(a.DoanhThuGoi, 0)
   OR COALESCE(t.SoHoaDon, 0) <> COALESCE(a.SoHoaDon, 0);

IF EXISTS (
    SELECT 1 FROM dbo.HOA_DON AS h JOIN dbo.CHI_TIET_HOA_DON AS d ON d.MaHD = h.MaHD
    LEFT JOIN dbo.GOI_DA_MUA AS p ON p.MaHD = d.MaHD AND p.MaDong = d.MaDong
    WHERE h.TrangThai = N'$(InvoicePaid)' AND d.LoaiDong = '$(LinePackage)' AND p.MaGoiDaMua IS NULL)
    SET @loi += N'50107 thiếu gói đã mua; ';
IF EXISTS (SELECT 1 FROM dbo.TON_KHO WHERE SoLuongTon < 0)
    SET @loi += N'Tồn kho âm; ';

INSERT #KQ (Ca, KetQua, GhiChu)
VALUES (N'C15b Đối soát toàn DB sau thanh toán', CASE WHEN @loi = N'' THEN N'ĐẠT' ELSE N'LỖI' END, NULLIF(@loi, N''));
GO

SELECT STT, Ca, KetQua, GhiChu FROM #KQ ORDER BY STT;
SELECT KetQua, COUNT(*) AS SoCa FROM #KQ GROUP BY KetQua;
GO
