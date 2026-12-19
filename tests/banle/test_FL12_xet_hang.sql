:r db/constants.sql
-- =====================================================================
-- Test FL-12 (KB9) usp_XetHangHangDem trên bộ dữ liệu smoke.
-- CHẠY TRÊN BẢN SAO MỚI KHÔI PHỤC (FitLifeHub_Test).
--   sqlcmd ... -d FitLifeHub_Test -i tests/banle/test_FL12_xet_hang.sql
-- Kiểm tra theo BR30 (cửa sổ (D-12 tháng, D]), BR31 (ngưỡng 20tr/50tr), BR32 (hạ hạng ở job đêm).
-- =====================================================================
SET NOCOUNT ON;
SET XACT_ABORT OFF;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF OBJECT_ID('tempdb..#KQ') IS NOT NULL DROP TABLE #KQ;
CREATE TABLE #KQ (STT INT IDENTITY PRIMARY KEY, Ca NVARCHAR(120), KetQua NVARCHAR(10), GhiChu NVARCHAR(1000));
GO

-- Thủ tục kiểm tra: mọi hội viên phải có cache và hạng đúng công thức tại ngày @D.
CREATE OR ALTER PROCEDURE dbo.tst_KiemHang @Ca NVARCHAR(120), @D DATE, @GhiChu NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @sai INT;
    SELECT @sai = COUNT(*)
    FROM dbo.HOI_VIEN AS h
    LEFT JOIN (SELECT MaHV, SUM(TongChiTieuHopLe) AS ChiTieu FROM dbo.TH_CHI_TIEU_NGAY
               WHERE Ngay > DATEADD(month, -12, @D) AND Ngay <= @D GROUP BY MaHV) AS s ON s.MaHV = h.MaHV
    WHERE h.ChiTieu12Thang <> COALESCE(s.ChiTieu, 0)
       OR h.HangHoiVien <> CASE WHEN COALESCE(s.ChiTieu, 0) >= 50000000 THEN '$(TierPlatinum)'
                                WHEN COALESCE(s.ChiTieu, 0) >= 20000000 THEN '$(TierGold)' ELSE '$(TierSilver)' END;
    INSERT #KQ (Ca, KetQua, GhiChu)
    VALUES (@Ca, CASE WHEN @sai = 0 THEN N'ĐẠT' ELSE N'LỖI' END,
            CASE WHEN @sai = 0 THEN @GhiChu ELSE CONCAT(@sai, N' hội viên sai cache/hạng. ', @GhiChu) END);
END;
GO

-- Bảo đảm SEQUENCE đã ở trên mã lớn nhất của dữ liệu seed (X04 gọi KB8 ghi LICH_SU_DIEM).
EXEC dbo.usp_DongBoMaBanLe;
GO

IF OBJECT_ID('tempdb..#R') IS NOT NULL DROP TABLE #R;
CREATE TABLE #R (NgayXet DATE, CuaSoTu DATE, CuaSoDen DATE, SoHoiVien INT, SoLo INT, SoHoiVienDoi INT,
                 SoDoiChiTieu INT, SoHaHang INT, SoNangHang INT, ThoiGianMs INT);
GO

-- X01: Chạy KB9 tại 12/12/2026, lô nhỏ 37 dòng để đi qua nhiều lô (smoke có 120 hội viên).
DECLARE @g NVARCHAR(500);
BEGIN TRY
    INSERT #R EXEC dbo.usp_XetHangHangDem @Ngay = '2026-12-12', @KichThuocLo = 37;
    SELECT @g = CONCAT(N'lô=', SoLo, N', đổi=', SoHoiVienDoi, N', hạ=', SoHaHang, N', nâng=', SoNangHang, N', ', ThoiGianMs, N' ms')
    FROM #R;
    EXEC dbo.tst_KiemHang N'X01 KB9 tại 12/12/2026 (nhiều lô)', '2026-12-12', @g;
    IF (SELECT SoLo FROM #R) < 4
        INSERT #KQ VALUES (N'X01b Số lô', N'LỖI', N'Mong >= 4 lô với 120 hội viên và lô 37.');
END TRY
BEGIN CATCH
    INSERT #KQ VALUES (N'X01 KB9 tại 12/12/2026', N'LỖI', ERROR_MESSAGE());
END CATCH;
IF APPLOCK_MODE('public', N'FitLife_XetHangHangDem', 'Session') <> 'NoLock'
    INSERT #KQ VALUES (N'X01c Nhả applock', N'LỖI', N'Applock vẫn còn giữ sau khi KB9 xong.');
GO

-- X02: Chạy lại cùng ngày: không có thay đổi (idempotent).
DELETE #R;
INSERT #R EXEC dbo.usp_XetHangHangDem @Ngay = '2026-12-12';
INSERT #KQ (Ca, KetQua, GhiChu)
SELECT N'X02 Chạy lặp cùng ngày không đổi gì', CASE WHEN SoHoiVienDoi = 0 THEN N'ĐẠT' ELSE N'LỖI' END,
       CONCAT(N'đổi=', SoHoiVienDoi) FROM #R;
GO

-- X03: Đối chứng cách B (tính từ hóa đơn) khớp cách A.
DECLARE @t TABLE (NgayXet DATE, SoHoiVienLech INT);
INSERT @t EXEC dbo.usp_DoiSoatHangTuHoaDon @Ngay = '2026-12-12', @ChiDem = 1;
INSERT #KQ (Ca, KetQua, GhiChu)
SELECT N'X03 Đối chứng từ HOA_DON', CASE WHEN SoHoiVienLech = 0 THEN N'ĐẠT' ELSE N'LỖI' END,
       CONCAT(N'lệch=', SoHoiVienLech) FROM @t;
GO

-- X04: Hủy hóa đơn (KB8) làm tụt dưới ngưỡng: KB8 giữ hạng, KB9 đêm sau mới hạ (BR32).
--   Chọn hội viên Gold/Platinum có hóa đơn còn trong hạn 7 ngày, hủy được mà hủy xong thì xuống dưới ngưỡng hạng hiện tại.
DECLARE @hd CHAR(10), @hv CHAR(10), @hang0 VARCHAR(8), @nv CHAR(7);
SELECT TOP (1) @hd = h.MaHD, @hv = h.MaHV, @hang0 = hv.HangHoiVien
FROM dbo.HOA_DON AS h
JOIN dbo.HOI_VIEN AS hv ON hv.MaHV = h.MaHV
WHERE h.TrangThai = N'$(InvoicePaid)' AND h.MaHV IS NOT NULL AND h.NgayThanhToan >= '2026-12-05T15:00:00'
  AND NOT EXISTS (SELECT 1 FROM dbo.GOI_DA_MUA p JOIN dbo.CHECK_IN c ON c.MaGoiDaMua = p.MaGoiDaMua WHERE p.MaHD = h.MaHD)
  AND NOT EXISTS (SELECT 1 FROM dbo.GOI_DA_MUA p JOIN dbo.LICH_HEN_PT l ON l.MaGoiDaMua = p.MaGoiDaMua
                  WHERE p.MaHD = h.MaHD AND l.TrangThai = N'$(PtCompleted)')
  AND hv.HangHoiVien <> '$(TierSilver)'
  AND hv.ChiTieu12Thang - (h.TongTien - h.GiamGia)
      < CASE hv.HangHoiVien WHEN '$(TierPlatinum)' THEN 50000000 ELSE 20000000 END
ORDER BY h.MaHD;

IF @hd IS NULL
    INSERT #KQ VALUES (N'X04 Hủy làm tụt hạng', N'BỎ QUA', N'Không có hóa đơn nào trong hạn mà hủy xong thì tụt hạng.');
ELSE
BEGIN
    SELECT TOP (1) @nv = n.MaNV FROM dbo.NHAN_VIEN AS n JOIN dbo.HOA_DON AS h ON h.MaCN = n.ChiNhanhHienTai
    WHERE h.MaHD = @hd AND n.ChucVu = N'$(RoleManager)' AND n.TrangThaiLamViec = N'$(EmployeeWorking)' ORDER BY n.MaNV;
    BEGIN TRY
        EXEC dbo.usp_HuyHoaDonDaThanhToan @MaHD = @hd, @MaNVQuanLy = @nv, @ThoiDiem = '2026-12-12T15:00:00', @TraKetQua = 0;
        IF (SELECT HangHoiVien FROM dbo.HOI_VIEN WHERE MaHV = @hv) <> @hang0
            INSERT #KQ VALUES (CONCAT(N'X04a KB8 giữ hạng [', @hd, N']'), N'LỖI', N'KB8 đã đổi hạng ngay.');
        ELSE
            INSERT #KQ VALUES (CONCAT(N'X04a KB8 giữ hạng [', @hd, N']'), N'ĐẠT', CONCAT(@hv, N' vẫn ', @hang0));
        DELETE #R;
        INSERT #R EXEC dbo.usp_XetHangHangDem @Ngay = '2026-12-13';
        INSERT #KQ (Ca, KetQua, GhiChu)
        SELECT CONCAT(N'X04b KB9 đêm sau hạ hạng [', @hv, N']'),
               CASE WHEN hv.HangHoiVien <> @hang0 AND r.SoHaHang >= 1 THEN N'ĐẠT' ELSE N'LỖI' END,
               CONCAT(@hang0, N' -> ', hv.HangHoiVien, N', chi tiêu ', hv.ChiTieu12Thang, N', số hạ hạng ', r.SoHaHang)
        FROM dbo.HOI_VIEN AS hv CROSS JOIN #R AS r WHERE hv.MaHV = @hv;
        EXEC dbo.tst_KiemHang N'X04c Toàn bộ cache/hạng tại 13/12', '2026-12-13';
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK;
        INSERT #KQ VALUES (N'X04 Hủy làm tụt hạng', N'LỖI', ERROR_MESSAGE());
    END CATCH;
END;
GO

-- X05: Dời mốc 6 tháng: chi tiêu cũ rơi khỏi cửa sổ, KB9 hạ hạng hàng loạt và vẫn đúng công thức.
DELETE #R;
INSERT #R EXEC dbo.usp_XetHangHangDem @Ngay = '2027-06-12', @KichThuocLo = 50;
DECLARE @g NVARCHAR(500);
SELECT @g = CONCAT(N'hạ=', SoHaHang, N', đổi chi tiêu=', SoDoiChiTieu) FROM #R;
EXEC dbo.tst_KiemHang N'X05 Dời mốc 12/06/2027', '2027-06-12', @g;
IF (SELECT SoHaHang FROM #R) = 0
    INSERT #KQ VALUES (N'X05b Có hạ hạng khi dời mốc', N'LỖI', N'Mong có ít nhất 1 hội viên bị hạ.');
GO

-- X06: Tham số sai -> 51032.
BEGIN TRY
    EXEC dbo.usp_XetHangHangDem @Ngay = '2026-12-12', @KichThuocLo = 0;
    INSERT #KQ VALUES (N'X06 Tham số sai', N'LỖI', N'Không báo lỗi.');
END TRY
BEGIN CATCH
    INSERT #KQ VALUES (N'X06 Tham số sai', CASE WHEN ERROR_NUMBER() = 51032 THEN N'ĐẠT' ELSE N'LỖI' END, ERROR_MESSAGE());
END CATCH;
GO

-- Đưa cache về đúng ngày 12/12 để DB test dùng tiếp được.
EXEC dbo.usp_XetHangHangDem @Ngay = '2026-12-12', @TraKetQua = 0;
DROP PROCEDURE dbo.tst_KiemHang;
SELECT STT, Ca, KetQua, GhiChu FROM #KQ ORDER BY STT;
SELECT KetQua, COUNT(*) AS SoCa FROM #KQ GROUP BY KetQua;
GO
