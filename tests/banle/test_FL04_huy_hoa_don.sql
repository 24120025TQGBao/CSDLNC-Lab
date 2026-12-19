:r db/constants.sql
-- =====================================================================
-- Test FL-04 (KB8) usp_HuyHoaDonDaThanhToan trên bộ dữ liệu smoke.
-- CHẠY TRÊN BẢN SAO MỚI KHÔI PHỤC (FitLifeHub_Test), vì test hủy thật các hóa đơn.
--   sqlcmd ... -d FitLifeHub_Test -i tests/banle/test_FL04_huy_hoa_don.sql
-- Trong SSMS: bật Query > SQLCMD Mode, mở file từ thư mục gốc repo.
-- Dữ liệu dùng: nhóm D6 của bộ sinh dữ liệu (hóa đơn đã thanh toán 09/12/2026 09:05,
--   còn trong hạn 7 ngày), cộng vài hóa đơn chờ thanh toán được trả bằng KB7 rồi hủy ngay.
-- Kết quả: bảng cuối cùng liệt kê từng ca ĐẠT / LỖI / BỎ QUA.
-- Thủ tục kiểm tra là thủ tục THẬT dbo.tst_ChayHuyHoaDon (không dùng #temp proc để tránh lệch
-- collation giữa tempdb và DB), tạo đầu file và xóa cuối file.
-- =====================================================================
SET NOCOUNT ON;
SET XACT_ABORT OFF;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF OBJECT_ID('tempdb..#KQ') IS NOT NULL DROP TABLE #KQ;
CREATE TABLE #KQ (STT INT IDENTITY PRIMARY KEY, Ca NVARCHAR(120), KetQua NVARCHAR(10), GhiChu NVARCHAR(1000));
GO

-- Chạy 1 lần hủy, chụp trạng thái trước/sau và kiểm tra.
--   @LoiMongDoi = 0 : mong hủy thành công
--   @LoiMongDoi > 0 : mong báo đúng mã lỗi đó và không có thay đổi nào
--   @MaNV NULL      : dùng Quản lý đang làm tại chi nhánh của hóa đơn
CREATE OR ALTER PROCEDURE dbo.tst_ChayHuyHoaDon
    @Ca NVARCHAR(120), @MaHD CHAR(10), @t DATETIME2(0), @LoiMongDoi INT = 0, @MaNV CHAR(7) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @MaHD IS NULL
    BEGIN
        INSERT #KQ (Ca, KetQua, GhiChu) VALUES (@Ca, N'BỎ QUA', N'Không tìm thấy hóa đơn phù hợp trong dữ liệu.');
        RETURN;
    END;

    DECLARE @MaCN CHAR(4), @MaHV CHAR(10), @TT0 NVARCHAR(20), @NgayTTGoc DATETIME2(0), @NgayTT DATE,
            @NgayHuy DATE = CONVERT(date, @t);
    SELECT @MaCN = MaCN, @MaHV = MaHV, @TT0 = TrangThai, @NgayTTGoc = NgayThanhToan
    FROM dbo.HOA_DON WHERE MaHD = @MaHD;
    SET @NgayTT = CONVERT(date, @NgayTTGoc);

    IF @MaNV IS NULL
        SELECT TOP (1) @MaNV = MaNV FROM dbo.NHAN_VIEN
        WHERE ChucVu = N'$(RoleManager)' AND TrangThaiLamViec = N'$(EmployeeWorking)' AND ChiNhanhHienTai = @MaCN
        ORDER BY MaNV;

    -- Trạng thái trước
    SELECT MaCN, MaSP, SoLuongTon INTO #Ton0 FROM dbo.TON_KHO;
    SELECT p.MaGoiDaMua, p.TrangThai, p.SoBuoiConLai,
           (SELECT COUNT(*) FROM dbo.LICH_HEN_PT AS l WHERE l.MaGoiDaMua = p.MaGoiDaMua AND l.TrangThai = N'$(PtBooked)') AS SoLichDat
    INTO #Goi0 FROM dbo.GOI_DA_MUA AS p WHERE p.MaHD = @MaHD;

    DECLARE @Diem0 INT, @CT0 DECIMAL(12,2), @Hang0 VARCHAR(8), @CTN0 DECIMAL(12,2) = 0,
            @DTSP0 DECIMAL(12,2) = 0, @DTG0 DECIMAL(12,2) = 0, @SoHD0 INT = 0, @LSD0 INT,
            @Dung INT, @Tich INT;
    SELECT @Diem0 = DiemHienCo, @CT0 = ChiTieu12Thang, @Hang0 = HangHoiVien FROM dbo.HOI_VIEN WHERE MaHV = @MaHV;
    SELECT @CTN0 = TongChiTieuHopLe FROM dbo.TH_CHI_TIEU_NGAY WHERE MaHV = @MaHV AND Ngay = @NgayTT;
    SELECT @DTSP0 = DoanhThuSP, @DTG0 = DoanhThuGoi, @SoHD0 = SoHoaDon FROM dbo.TH_DOANH_THU_NGAY WHERE Ngay = @NgayHuy AND MaCN = @MaCN;
    SELECT @LSD0 = COUNT(*),
           @Dung = COALESCE(-SUM(CASE WHEN Loai = N'$(PointUse)' THEN SoDiem END), 0),
           @Tich = COALESCE(SUM(CASE WHEN Loai = N'$(PointEarn)' THEN SoDiem END), 0)
    FROM dbo.LICH_SU_DIEM WHERE MaHD = @MaHD;

    DECLARE @err INT = 0, @errmsg NVARCHAR(4000) = N'';
    BEGIN TRY
        EXEC dbo.usp_HuyHoaDonDaThanhToan @MaHD = @MaHD, @MaNVQuanLy = @MaNV, @ThoiDiem = @t, @TraKetQua = 0;
    END TRY
    BEGIN CATCH
        SELECT @err = ERROR_NUMBER(), @errmsg = ERROR_MESSAGE();
        IF XACT_STATE() <> 0 ROLLBACK;
    END CATCH;

    -- Trạng thái sau
    DECLARE @TT1 NVARCHAR(20), @NgayHuy1 DATETIME2(0), @NgayTT1 DATETIME2(0), @Diem1 INT, @CT1 DECIMAL(12,2),
            @Hang1 VARCHAR(8), @CTN1 DECIMAL(12,2) = 0, @DTSP1 DECIMAL(12,2) = 0, @DTG1 DECIMAL(12,2) = 0,
            @SoHD1 INT = 0, @LSD1 INT, @TonDoi INT, @GoiDoi INT;
    SELECT @TT1 = TrangThai, @NgayHuy1 = NgayHuy, @NgayTT1 = NgayThanhToan FROM dbo.HOA_DON WHERE MaHD = @MaHD;
    SELECT @Diem1 = DiemHienCo, @CT1 = ChiTieu12Thang, @Hang1 = HangHoiVien FROM dbo.HOI_VIEN WHERE MaHV = @MaHV;
    SELECT @CTN1 = TongChiTieuHopLe FROM dbo.TH_CHI_TIEU_NGAY WHERE MaHV = @MaHV AND Ngay = @NgayTT;
    SELECT @DTSP1 = DoanhThuSP, @DTG1 = DoanhThuGoi, @SoHD1 = SoHoaDon FROM dbo.TH_DOANH_THU_NGAY WHERE Ngay = @NgayHuy AND MaCN = @MaCN;
    SELECT @LSD1 = COUNT(*) FROM dbo.LICH_SU_DIEM WHERE MaHD = @MaHD;

    DECLARE @loi NVARCHAR(1000) = N'';

    IF @LoiMongDoi <> 0
    BEGIN
        SELECT @TonDoi = COUNT(*) FROM #Ton0 AS a JOIN dbo.TON_KHO AS b ON b.MaCN = a.MaCN AND b.MaSP = a.MaSP
        WHERE a.SoLuongTon <> b.SoLuongTon;
        SELECT @GoiDoi = COUNT(*) FROM #Goi0 AS a JOIN dbo.GOI_DA_MUA AS b ON b.MaGoiDaMua = a.MaGoiDaMua
        WHERE a.TrangThai <> b.TrangThai OR ISNULL(a.SoBuoiConLai, -1) <> ISNULL(b.SoBuoiConLai, -1)
           OR a.SoLichDat <> (SELECT COUNT(*) FROM dbo.LICH_HEN_PT AS l WHERE l.MaGoiDaMua = a.MaGoiDaMua AND l.TrangThai = N'$(PtBooked)');
        IF @err <> @LoiMongDoi
            SET @loi += CONCAT(N'Mong lỗi ', @LoiMongDoi, N' nhưng nhận ', @err, N' ', @errmsg, N'. ');
        IF ISNULL(@TT0, N'') <> ISNULL(@TT1, N'') SET @loi += N'Trạng thái hóa đơn bị đổi. ';
        IF @TonDoi > 0 SET @loi += N'Tồn kho bị đổi. ';
        IF @GoiDoi > 0 SET @loi += N'Gói/lịch PT bị đổi. ';
        IF ISNULL(@Diem0, -1) <> ISNULL(@Diem1, -1) OR ISNULL(@CT0, -1) <> ISNULL(@CT1, -1) SET @loi += N'Điểm/chi tiêu hội viên bị đổi. ';
        IF @CTN0 <> @CTN1 SET @loi += N'TH_CHI_TIEU_NGAY bị đổi. ';
        IF @DTSP0 <> @DTSP1 OR @DTG0 <> @DTG1 OR @SoHD0 <> @SoHD1 SET @loi += N'TH_DOANH_THU_NGAY bị đổi. ';
        IF @LSD0 <> @LSD1 SET @loi += N'Có thêm bút toán điểm. ';
    END
    ELSE IF @err <> 0
        SET @loi = CONCAT(N'Lỗi bất ngờ ', @err, N': ', @errmsg);
    ELSE
    BEGIN
        DECLARE @Net BIGINT, @NetSP BIGINT, @NetGoi BIGINT, @ThuHoi INT;
        SELECT @Net = SUM(CAST(SoLuong AS BIGINT) * DonGiaChot - GiamGiaDong),
               @NetSP = SUM(CASE WHEN LoaiDong = '$(LineProduct)' THEN CAST(SoLuong AS BIGINT) * DonGiaChot - GiamGiaDong ELSE 0 END),
               @NetGoi = SUM(CASE WHEN LoaiDong = '$(LinePackage)' THEN CAST(SoLuong AS BIGINT) * DonGiaChot - GiamGiaDong ELSE 0 END)
        FROM dbo.CHI_TIET_HOA_DON WHERE MaHD = @MaHD;

        IF @TT1 <> N'$(Canceled)' SET @loi += N'Hóa đơn chưa chuyển Đã hủy. ';
        IF @NgayHuy1 <> @t SET @loi += N'NgayHuy sai. ';
        IF @NgayTT1 <> @NgayTTGoc SET @loi += N'NgayThanhToan gốc bị đổi. ';

        -- Tồn kho: mỗi MaSP của hóa đơn tăng lại đúng tổng số lượng tại chi nhánh hóa đơn, còn lại không đổi.
        SELECT @TonDoi = COUNT(*)
        FROM #Ton0 AS a
        JOIN dbo.TON_KHO AS b ON b.MaCN = a.MaCN AND b.MaSP = a.MaSP
        LEFT JOIN (SELECT MaSP, SUM(SoLuong) AS SL FROM dbo.CHI_TIET_HOA_DON
                   WHERE MaHD = @MaHD AND LoaiDong = '$(LineProduct)' GROUP BY MaSP) AS c
               ON c.MaSP = a.MaSP AND a.MaCN = @MaCN
        WHERE b.SoLuongTon <> a.SoLuongTon + ISNULL(c.SL, 0);
        IF @TonDoi > 0 SET @loi += N'Tồn kho không hoàn đúng. ';

        -- Gói: tất cả Đã hủy, mỗi lịch đang đặt bị hủy tại @t và hoàn đúng 1 buổi.
        SELECT @GoiDoi = COUNT(*) FROM #Goi0 AS a JOIN dbo.GOI_DA_MUA AS b ON b.MaGoiDaMua = a.MaGoiDaMua
        WHERE b.TrangThai <> N'$(Canceled)'
           OR ISNULL(b.SoBuoiConLai, -1) <> CASE WHEN a.SoBuoiConLai IS NULL THEN -1 ELSE a.SoBuoiConLai + a.SoLichDat END
           OR EXISTS (SELECT 1 FROM dbo.LICH_HEN_PT AS l WHERE l.MaGoiDaMua = a.MaGoiDaMua AND l.TrangThai = N'$(PtBooked)')
           OR a.SoLichDat <> (SELECT COUNT(*) FROM dbo.LICH_HEN_PT AS l WHERE l.MaGoiDaMua = a.MaGoiDaMua
                              AND l.TrangThai = N'$(PtCanceled)' AND l.ThoiDiemHuy = @t);
        IF @GoiDoi > 0 SET @loi += N'Gói/lịch PT không hủy hoặc hoàn buổi đúng. ';

        -- Doanh thu: bút toán âm vào ngày hủy, chi nhánh hóa đơn.
        IF @DTSP0 - @DTSP1 <> @NetSP OR @DTG0 - @DTG1 <> @NetGoi OR @SoHD0 - @SoHD1 <> 1
            SET @loi += N'TH_DOANH_THU_NGAY ngày hủy không trừ đúng. ';

        IF @MaHV IS NULL
        BEGIN
            IF @LSD1 <> @LSD0 SET @loi += N'Khách vãng lai mà có bút toán điểm. ';
        END
        ELSE
        BEGIN
            SET @ThuHoi = CASE WHEN @Tich < @Diem0 + @Dung THEN @Tich ELSE @Diem0 + @Dung END;
            IF @Diem1 <> @Diem0 + @Dung - @ThuHoi
                SET @loi += CONCAT(N'Điểm ', @Diem0, N' -> ', @Diem1, N', mong ', @Diem0 + @Dung - @ThuHoi,
                                   N' (hoàn ', @Dung, N', thu hồi ', @ThuHoi, N'). ');
            IF @Diem1 < 0 SET @loi += N'Điểm âm. ';
            IF @Diem1 <> (SELECT SUM(SoDiem) FROM dbo.LICH_SU_DIEM WHERE MaHV = @MaHV)
                SET @loi += N'DiemHienCo không khớp tổng LICH_SU_DIEM. ';
            IF @LSD1 - @LSD0 <> CASE WHEN @Dung > 0 THEN 1 ELSE 0 END + CASE WHEN @ThuHoi > 0 THEN 1 ELSE 0 END
                SET @loi += N'Số bút toán hoàn/thu hồi sai. ';
            IF EXISTS (SELECT 1 FROM dbo.LICH_SU_DIEM WHERE MaHD = @MaHD AND MaYeuCau LIKE 'HUY-%' AND ThoiDiem <> @t)
                SET @loi += N'Thời điểm bút toán hủy sai. ';
            IF @CT0 - @CT1 <> @Net SET @loi += N'ChiTieu12Thang không trừ đúng. ';
            IF @CTN0 - @CTN1 <> @Net SET @loi += N'TH_CHI_TIEU_NGAY ngày thanh toán gốc không trừ đúng. ';
            IF @Hang1 <> @Hang0 SET @loi += N'Hạng bị đổi ngay khi hủy (BR32: chỉ hạ hạng ở job đêm). ';
        END;
    END;

    INSERT #KQ (Ca, KetQua, GhiChu)
    VALUES (CONCAT(@Ca, N' [', @MaHD, N']'), CASE WHEN @loi = N'' THEN N'ĐẠT' ELSE N'LỖI' END,
            CASE WHEN @loi = N'' THEN NULLIF(@errmsg, N'') ELSE @loi END);
END;
GO

EXEC dbo.usp_DongBoMaBanLe;
GO

-- Phân loại hóa đơn D6: đã thanh toán, 1 dòng, của hội viên, thanh toán ngày 09/12/2026.
IF OBJECT_ID('tempdb..#D6') IS NOT NULL DROP TABLE #D6;
SELECT h.MaHD,
       CASE
         WHEN d.MaGoi = 'GYM12' AND NOT EXISTS (SELECT 1 FROM dbo.CHECK_IN c JOIN dbo.GOI_DA_MUA p ON p.MaGoiDaMua = c.MaGoiDaMua WHERE p.MaHD = h.MaHD) THEN 'GYM_TRONG'
         WHEN d.MaGoi = 'GYM12' THEN 'GYM_CHECKIN'
         WHEN d.MaGoi = 'PT6' AND EXISTS (SELECT 1 FROM dbo.LICH_HEN_PT l JOIN dbo.GOI_DA_MUA p ON p.MaGoiDaMua = l.MaGoiDaMua WHERE p.MaHD = h.MaHD AND l.TrangThai = N'$(PtCompleted)') THEN 'PT_DA_TAP'
         WHEN d.MaGoi = 'PT6' THEN 'PT_DANG_DAT'
         WHEN d.MaGoi = 'SPA1' THEN 'SPA'
         WHEN d.LoaiDong = '$(LineProduct)' THEN 'SP'
       END AS Loai,
       ROW_NUMBER() OVER (PARTITION BY
         CASE
           WHEN d.MaGoi = 'GYM12' AND NOT EXISTS (SELECT 1 FROM dbo.CHECK_IN c JOIN dbo.GOI_DA_MUA p ON p.MaGoiDaMua = c.MaGoiDaMua WHERE p.MaHD = h.MaHD) THEN 'GYM_TRONG'
           WHEN d.MaGoi = 'GYM12' THEN 'GYM_CHECKIN'
           WHEN d.MaGoi = 'PT6' AND EXISTS (SELECT 1 FROM dbo.LICH_HEN_PT l JOIN dbo.GOI_DA_MUA p ON p.MaGoiDaMua = l.MaGoiDaMua WHERE p.MaHD = h.MaHD AND l.TrangThai = N'$(PtCompleted)') THEN 'PT_DA_TAP'
           WHEN d.MaGoi = 'PT6' THEN 'PT_DANG_DAT'
           WHEN d.MaGoi = 'SPA1' THEN 'SPA'
           WHEN d.LoaiDong = '$(LineProduct)' THEN 'SP'
         END ORDER BY h.MaHD) AS Thu
INTO #D6
FROM dbo.HOA_DON AS h
JOIN dbo.CHI_TIET_HOA_DON AS d ON d.MaHD = h.MaHD
WHERE h.TrangThai = N'$(InvoicePaid)' AND h.MaHV IS NOT NULL
  AND h.NgayThanhToan >= '2026-12-09' AND h.NgayThanhToan < '2026-12-10'
  AND (SELECT COUNT(*) FROM dbo.CHI_TIET_HOA_DON x WHERE x.MaHD = h.MaHD) = 1;

SELECT Loai, COUNT(*) AS SoHoaDon FROM #D6 GROUP BY Loai ORDER BY Loai;
GO

DECLARE @hd CHAR(10), @t DATETIME2(0) = '2026-12-12T10:00:00', @tt DATETIME2(0), @nv CHAR(7), @cn CHAR(4);

-- K01: Gói GYM12 chưa dùng -> hủy được, hoàn điểm/chi tiêu/doanh thu.
SET @hd = (SELECT MaHD FROM #D6 WHERE Loai = 'GYM_TRONG' AND Thu = 1);
EXEC dbo.tst_ChayHuyHoaDon N'K01 GYM12 chưa dùng', @hd, @t;

-- K07: Hủy lại đúng hóa đơn K01 -> 51021.
EXEC dbo.tst_ChayHuyHoaDon N'K07 Hủy lần hai', @hd, @t, 51021;

-- K02: GYM12 đã check-in -> 51026.
SET @hd = (SELECT MaHD FROM #D6 WHERE Loai = 'GYM_CHECKIN' AND Thu = 1);
EXEC dbo.tst_ChayHuyHoaDon N'K02 GYM12 đã check-in', @hd, @t, 51026;

-- K03: PT6 có buổi đã hoàn thành -> 51026.
SET @hd = (SELECT MaHD FROM #D6 WHERE Loai = 'PT_DA_TAP' AND Thu = 1);
EXEC dbo.tst_ChayHuyHoaDon N'K03 PT6 có buổi đã tập', @hd, @t, 51026;

-- K04: PT6 chỉ có lịch đang đặt -> hủy được, lịch chuyển Hủy, hoàn buổi (BR56).
SET @hd = (SELECT MaHD FROM #D6 WHERE Loai = 'PT_DANG_DAT' AND Thu = 1);
EXEC dbo.tst_ChayHuyHoaDon N'K04 PT6 có lịch đang đặt', @hd, @t;

-- K05: Vé Spa lẻ chưa dùng -> hủy được.
SET @hd = (SELECT MaHD FROM #D6 WHERE Loai = 'SPA' AND Thu = 1);
EXEC dbo.tst_ChayHuyHoaDon N'K05 SPA1 chưa dùng', @hd, @t;

-- K06: Bán lẻ SP -> hoàn tồn kho, doanh thu âm ngày hủy.
SET @hd = (SELECT MaHD FROM #D6 WHERE Loai = 'SP' AND Thu = 1);
EXEC dbo.tst_ChayHuyHoaDon N'K06 Bán lẻ sản phẩm', @hd, @t;

-- K08: Biên 7 ngày trên cùng một hóa đơn: +7 ngày +1 giây -> 51024; đúng +7 ngày -> được (BR22 tính cả mốc).
SET @hd = (SELECT MaHD FROM #D6 WHERE Loai = 'GYM_TRONG' AND Thu = 2);
SELECT @tt = DATEADD(day, 7, NgayThanhToan) FROM dbo.HOA_DON WHERE MaHD = @hd;
SET @tt = DATEADD(second, 1, @tt);
EXEC dbo.tst_ChayHuyHoaDon N'K08a Quá 7 ngày 1 giây', @hd, @tt, 51024;
SET @tt = DATEADD(second, -1, @tt);
EXEC dbo.tst_ChayHuyHoaDon N'K08b Đúng mốc 7 ngày', @hd, @tt;

-- K09: Sai người hủy -> 51023. (a) nhân viên không phải Quản lý cùng chi nhánh; (b) Quản lý chi nhánh khác.
SET @hd = (SELECT MaHD FROM #D6 WHERE Loai = 'SP' AND Thu = 2);
SELECT @cn = MaCN FROM dbo.HOA_DON WHERE MaHD = @hd;
SET @nv = (SELECT TOP (1) MaNV FROM dbo.NHAN_VIEN WHERE ChiNhanhHienTai = @cn AND ChucVu <> N'$(RoleManager)'
           AND TrangThaiLamViec = N'$(EmployeeWorking)' ORDER BY MaNV);
IF @nv IS NULL SET @hd = NULL;
EXEC dbo.tst_ChayHuyHoaDon N'K09a Nhân viên không phải Quản lý', @hd, @t, 51023, @nv;
SET @hd = (SELECT MaHD FROM #D6 WHERE Loai = 'SP' AND Thu = 2);
SET @nv = (SELECT TOP (1) MaNV FROM dbo.NHAN_VIEN WHERE ChiNhanhHienTai <> @cn AND ChucVu = N'$(RoleManager)'
           AND TrangThaiLamViec = N'$(EmployeeWorking)' ORDER BY MaNV);
IF @nv IS NULL SET @hd = NULL;
EXEC dbo.tst_ChayHuyHoaDon N'K09b Quản lý chi nhánh khác', @hd, @t, 51023, @nv;

-- K10: Hóa đơn chờ thanh toán -> 51022; mã không tồn tại -> 51001; thời điểm trước lúc thanh toán -> 51025.
SET @hd = (SELECT TOP (1) MaHD FROM dbo.HOA_DON WHERE TrangThai = N'$(InvoicePending)' ORDER BY MaHD);
SELECT @nv = MaNV FROM dbo.NHAN_VIEN AS n JOIN dbo.HOA_DON AS h ON h.MaCN = n.ChiNhanhHienTai
WHERE h.MaHD = @hd AND n.ChucVu = N'$(RoleManager)' AND n.TrangThaiLamViec = N'$(EmployeeWorking)';
EXEC dbo.tst_ChayHuyHoaDon N'K10a Hóa đơn chờ thanh toán', @hd, @t, 51022;
EXEC dbo.tst_ChayHuyHoaDon N'K10b Mã hóa đơn không tồn tại', 'HD99999999', @t, 51001, @nv;
SET @hd = (SELECT MaHD FROM #D6 WHERE Loai = 'SP' AND Thu = 2);
SELECT @tt = DATEADD(second, -1, NgayThanhToan) FROM dbo.HOA_DON WHERE MaHD = @hd;
EXEC dbo.tst_ChayHuyHoaDon N'K10c Thời điểm hủy trước lúc thanh toán', @hd, @tt, 51025;
GO

-- K11..K14: trả bằng KB7 lúc 12/12 10:00 rồi hủy lúc 11:00 cùng ngày.
DECLARE @hd CHAR(10), @diem INT, @t DATETIME2(0) = '2026-12-12T11:00:00';

-- K11: Hội viên dùng điểm -> hủy phải hoàn điểm đã dùng trước, rồi thu hồi điểm đã tích.
SELECT TOP (1) @hd = h.MaHD,
       @diem = (SELECT MIN(v) FROM (VALUES (hv.DiemHienCo), (CAST(h.TongTien / 2000 AS INT)), (10)) AS x(v))
FROM dbo.HOA_DON AS h JOIN dbo.HOI_VIEN AS hv ON hv.MaHV = h.MaHV
WHERE h.TrangThai = N'$(InvoicePending)' AND hv.DiemHienCo > 0
  AND NOT EXISTS (SELECT 1 FROM dbo.CHI_TIET_HOA_DON d WHERE d.MaHD = h.MaHD AND d.LoaiDong <> '$(LineProduct)')
  AND NOT EXISTS (SELECT 1 FROM dbo.CHI_TIET_HOA_DON d WHERE d.MaHD = h.MaHD AND d.MaSP = 'SP00005')
ORDER BY h.MaHD;
IF @hd IS NOT NULL
BEGIN TRY
    EXEC dbo.usp_ThanhToanHoaDon @MaHD = @hd, @HinhThucThanhToan = N'Tiền mặt', @DiemDung = @diem,
                                 @ThoiDiem = '2026-12-12T10:00:00', @TraKetQua = 0;
END TRY
BEGIN CATCH
    INSERT #KQ (Ca, KetQua, GhiChu) VALUES (N'K11 chuẩn bị (KB7)', N'LỖI', ERROR_MESSAGE());
    SET @hd = NULL;
END CATCH;
EXEC dbo.tst_ChayHuyHoaDon N'K11 Dùng điểm rồi hủy cùng ngày', @hd, @t;

-- K12: Khách vãng lai -> không có bút toán điểm, chỉ hoàn tồn và doanh thu.
SET @hd = NULL;
SELECT TOP (1) @hd = h.MaHD FROM dbo.HOA_DON AS h
WHERE h.TrangThai = N'$(InvoicePending)' AND h.MaHV IS NULL
  AND NOT EXISTS (SELECT 1 FROM dbo.CHI_TIET_HOA_DON d WHERE d.MaHD = h.MaHD AND d.MaSP = 'SP00005')
ORDER BY h.MaHD;
IF @hd IS NOT NULL
BEGIN TRY
    EXEC dbo.usp_ThanhToanHoaDon @MaHD = @hd, @HinhThucThanhToan = N'Thẻ', @ThoiDiem = '2026-12-12T10:00:00', @TraKetQua = 0;
END TRY
BEGIN CATCH
    INSERT #KQ (Ca, KetQua, GhiChu) VALUES (N'K12 chuẩn bị (KB7)', N'LỖI', ERROR_MESSAGE());
    SET @hd = NULL;
END CATCH;
EXEC dbo.tst_ChayHuyHoaDon N'K12 Khách vãng lai', @hd, @t;

-- K13: Nhiều dòng (SP trùng mã + gói GYM12) -> hoàn tồn gộp theo MaSP, hủy gói, giữ hạng (BR32).
SET @hd = NULL;
SELECT TOP (1) @hd = h.MaHD FROM dbo.HOA_DON AS h
WHERE h.TrangThai = N'$(InvoicePending)' AND h.MaHV IS NOT NULL
  AND EXISTS (SELECT 1 FROM dbo.CHI_TIET_HOA_DON d WHERE d.MaHD = h.MaHD AND d.MaGoi = 'GYM12')
  AND (SELECT COUNT(*) FROM dbo.CHI_TIET_HOA_DON d WHERE d.MaHD = h.MaHD AND d.LoaiDong = '$(LineProduct)') >= 2
ORDER BY h.MaHD;
IF @hd IS NOT NULL
BEGIN TRY
    EXEC dbo.usp_ThanhToanHoaDon @MaHD = @hd, @HinhThucThanhToan = N'VNPay', @ThoiDiem = '2026-12-12T10:00:00', @TraKetQua = 0;
END TRY
BEGIN CATCH
    INSERT #KQ (Ca, KetQua, GhiChu) VALUES (N'K13 chuẩn bị (KB7)', N'LỖI', ERROR_MESSAGE());
    SET @hd = NULL;
END CATCH;
EXEC dbo.tst_ChayHuyHoaDon N'K13 Nhiều dòng SP trùng + GYM12', @hd, @t;

-- K14: Điểm đã tiêu sau khi tích -> chỉ thu hồi tối đa bằng số dư, không ghi nợ (BR23).
--   Chuẩn bị: một bút toán Điều chỉnh đưa số dư hội viên về 1 điểm trước khi hủy.
SET @hd = (SELECT MaHD FROM #D6 WHERE Loai = 'GYM_TRONG' AND Thu = 3);
IF @hd IS NULL
    SET @hd = (SELECT MaHD FROM #D6 WHERE Loai = 'SPA' AND Thu = 2);
DECLARE @hv CHAR(10), @du INT;
SELECT @hv = h.MaHV, @du = hv.DiemHienCo FROM dbo.HOA_DON AS h JOIN dbo.HOI_VIEN AS hv ON hv.MaHV = h.MaHV WHERE h.MaHD = @hd;
IF @hd IS NOT NULL AND @du > 1
   AND (SELECT SUM(SoDiem) FROM dbo.LICH_SU_DIEM WHERE MaHD = @hd AND Loai = N'$(PointEarn)') > 1
BEGIN
    BEGIN TRAN;
    INSERT dbo.LICH_SU_DIEM (MaGD, MaHV, MaHD, Loai, SoDiem, ThoiDiem, MaYeuCau)
    VALUES ('GD' + RIGHT('00000000' + CAST(NEXT VALUE FOR dbo.seq_MaGD AS VARCHAR(10)), 8),
            @hv, NULL, N'$(PointAdjust)', 1 - @du, '2026-12-12T09:30:00', 'TEST-FL04-K14-' + @hv);
    UPDATE dbo.HOI_VIEN SET DiemHienCo = 1 WHERE MaHV = @hv;
    COMMIT;
END
ELSE SET @hd = NULL;
EXEC dbo.tst_ChayHuyHoaDon N'K14 Số dư không đủ thu hồi (chặn không âm)', @hd, '2026-12-12T11:00:00';
GO

-- K15: Đối soát toàn DB sau các lần hủy (verify.sql 50101, 50102 điểm, 50103, 50104, 50105)
--      + gói của hóa đơn đã hủy không còn hiệu lực, không còn lịch PT đang đặt, số buổi khớp.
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
    WHERE h.DiemHienCo <> COALESCE(p.Diem, 0) OR h.DiemHienCo < 0)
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
-- Cache 12 tháng (cửa sổ đến hết 12/12/2026). Hạng KHÔNG kiểm ở đây vì hủy không hạ hạng ngay (BR32).
IF EXISTS (
    SELECT 1 FROM dbo.HOI_VIEN AS h
    LEFT JOIN (SELECT MaHV, SUM(TongChiTieuHopLe) AS ChiTieu FROM dbo.TH_CHI_TIEU_NGAY
               WHERE Ngay >= DATEADD(month, -12, CAST('2026-12-12' AS date)) AND Ngay < '2026-12-13' GROUP BY MaHV) AS s
           ON s.MaHV = h.MaHV
    WHERE h.ChiTieu12Thang <> COALESCE(s.ChiTieu, 0))
    SET @loi += N'Cache ChiTieu12Thang; ';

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

-- Hóa đơn bị hủy trong test (NgayHuy từ 12/12): gói phải Đã hủy, không còn lịch đang đặt,
-- số buổi còn lại = số buổi gói - buổi hủy muộn do hội viên (hủy do hủy hóa đơn được hoàn, BR56).
IF EXISTS (
    SELECT 1 FROM dbo.HOA_DON AS h
    JOIN dbo.GOI_DA_MUA AS p ON p.MaHD = h.MaHD
    JOIN dbo.GOI_DICH_VU AS g ON g.MaGoi = p.MaGoi
    WHERE h.TrangThai = N'$(Canceled)' AND h.NgayThanhToan IS NOT NULL AND h.NgayHuy >= '2026-12-12'
      AND (p.TrangThai <> N'$(Canceled)'
        OR EXISTS (SELECT 1 FROM dbo.LICH_HEN_PT AS l WHERE l.MaGoiDaMua = p.MaGoiDaMua AND l.TrangThai = N'$(PtBooked)')
        OR ISNULL(p.SoBuoiConLai, -1) <> ISNULL(g.SoBuoi - (
               SELECT COUNT(*) FROM dbo.LICH_HEN_PT AS l
               WHERE l.MaGoiDaMua = p.MaGoiDaMua
                 AND (l.TrangThai = N'$(PtCompleted)'
                      OR (l.TrangThai = N'$(PtCanceled)' AND l.ThoiDiemHuy <> h.NgayHuy
                          AND l.ThoiDiemHuy > DATEADD(hour, -2, l.NgayGioTap)))), -1)))
    SET @loi += N'Gói của hóa đơn đã hủy sai trạng thái/số buổi; ';
IF EXISTS (SELECT 1 FROM dbo.TON_KHO WHERE SoLuongTon < 0)
    SET @loi += N'Tồn kho âm; ';

INSERT #KQ (Ca, KetQua, GhiChu)
VALUES (N'K15 Đối soát toàn DB sau hủy', CASE WHEN @loi = N'' THEN N'ĐẠT' ELSE N'LỖI' END, NULLIF(@loi, N''));
GO

DROP PROCEDURE dbo.tst_ChayHuyHoaDon;
SELECT STT, Ca, KetQua, GhiChu FROM #KQ ORDER BY STT;
SELECT KetQua, COUNT(*) AS SoCa FROM #KQ GROUP BY KetQua;
GO
