:r db/constants.sql
-- Race FL-03, phiên B: gọi thanh toán cùng hóa đơn trong lúc phiên A còn giữ khóa.
-- Mong đợi: chờ đến khi A commit, rồi trả DaThanhToanTruocDo = 1 (RETURN 1), không ghi thêm.
-- Truyền MaHD bằng: -v MaHD=HD00002190
SET NOCOUNT ON;
DECLARE @bd DATETIME2(3) = SYSDATETIME(), @rc INT;
EXEC @rc = dbo.usp_ThanhToanHoaDon @MaHD = '$(MaHD)', @HinhThucThanhToan = N'Tiền mặt';
PRINT CONCAT(N'Phiên B RETURN ', @rc, N' sau ', DATEDIFF(millisecond, @bd, SYSDATETIME()), N' ms (mong RETURN 1 và chờ vài giây).');

-- Kiểm tra chỉ có một bộ bút toán cho hóa đơn.
SELECT h.MaHD, h.TrangThai, h.HinhThucThanhToan,
       (SELECT COUNT(*) FROM dbo.LICH_SU_DIEM AS d WHERE d.MaHD = h.MaHD AND d.Loai = N'$(PointEarn)') AS SoButToanTich,
       (SELECT COUNT(*) FROM dbo.GOI_DA_MUA AS g WHERE g.MaHD = h.MaHD) AS SoGoiDaMua,
       (SELECT COUNT(*) FROM dbo.CHI_TIET_HOA_DON AS c WHERE c.MaHD = h.MaHD AND c.LoaiDong = '$(LinePackage)') AS SoDongGoi
FROM dbo.HOA_DON AS h WHERE h.MaHD = '$(MaHD)';
