SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_LICH_SU_DIEM_MaHV_ThoiDiem')
BEGIN
    RAISERROR(N'Chưa cài index bán lẻ: chạy db/04_indexes_banle.sql trước, và chọn đúng database.', 16, 1);
    SET NOEXEC ON;
END;
GO

DECLARE @SDT VARCHAR(12) = (SELECT SDT FROM dbo.HOI_VIEN WHERE MaHV = 'HV00040007');
SET STATISTICS IO, TIME ON;

PRINT N'=== 1A. BL-TV1 tìm hội viên theo SĐT: TRƯỚC (quét clustered index) ===';
SELECT MaHV, HoTen, HangHoiVien, DiemHienCo FROM dbo.HOI_VIEN WITH (INDEX(PK_HOI_VIEN)) WHERE SDT = @SDT;

PRINT N'=== 1B. BL-TV1 tìm hội viên theo SĐT: SAU (IX_HOI_VIEN_SDT) ===';
SELECT MaHV, HoTen, HangHoiVien, DiemHienCo FROM dbo.HOI_VIEN WHERE SDT = @SDT;

SET STATISTICS IO, TIME OFF;
GO

DECLARE @MaHV CHAR(10) = (SELECT TOP (1) MaHV FROM dbo.LICH_SU_DIEM GROUP BY MaHV ORDER BY COUNT(*) DESC, MaHV);
SET STATISTICS IO, TIME ON;

PRINT N'=== 2A. BL-TV5 20 giao dịch điểm gần nhất: TRƯỚC (quét clustered index) ===';
SELECT TOP (20) ThoiDiem, Loai, SoDiem, MaHD FROM dbo.LICH_SU_DIEM WITH (INDEX(PK_LICH_SU_DIEM))
WHERE MaHV = @MaHV ORDER BY ThoiDiem DESC;

PRINT N'=== 2B. BL-TV5 20 giao dịch điểm gần nhất: SAU (IX_LICH_SU_DIEM_MaHV_ThoiDiem) ===';
SELECT TOP (20) ThoiDiem, Loai, SoDiem, MaHD FROM dbo.LICH_SU_DIEM
WHERE MaHV = @MaHV ORDER BY ThoiDiem DESC;

SET STATISTICS IO, TIME OFF;
GO

DECLARE @MaHD CHAR(10) = (SELECT TOP (1) MaHD FROM dbo.LICH_SU_DIEM WHERE Loai = N'Dùng điểm' ORDER BY MaGD DESC);
SET STATISTICS IO, TIME ON;

PRINT N'=== 3A. KB7/KB8 điểm của một hóa đơn: TRƯỚC (quét clustered index) ===';
SELECT MaHD, Loai, SoDiem FROM dbo.LICH_SU_DIEM WITH (INDEX(PK_LICH_SU_DIEM)) WHERE MaHD = @MaHD;

PRINT N'=== 3B. KB7/KB8 điểm của một hóa đơn: SAU (IX_LICH_SU_DIEM_MaHD) ===';
SELECT MaHD, Loai, SoDiem FROM dbo.LICH_SU_DIEM WHERE MaHD = @MaHD;

SET STATISTICS IO, TIME OFF;
GO

DECLARE @MaGoi CHAR(10), @KichHoat DATETIME2(0);
SELECT TOP (1) @MaGoi = g.MaGoiDaMua, @KichHoat = g.NgayKichHoat
FROM dbo.HOA_DON AS h JOIN dbo.GOI_DA_MUA AS g ON g.MaHD = h.MaHD JOIN dbo.GOI_DICH_VU AS d ON d.MaGoi = g.MaGoi
WHERE h.TrangThai = N'Đã thanh toán' AND h.NgayThanhToan >= '2026-12-05T12:00:00' AND g.TrangThai = N'Đang hiệu lực' AND d.MaDV = 'PT'
ORDER BY g.MaGoiDaMua;
SET STATISTICS IO, TIME ON;

PRINT N'=== 4A. KB8 gói đã check-in chưa: TRƯỚC (quét cả CHECK_IN) ===';
SELECT CASE WHEN EXISTS (SELECT 1 FROM dbo.CHECK_IN WHERE MaGoiDaMua = @MaGoi) THEN 1 ELSE 0 END AS DaCheckIn;

PRINT N'=== 4B. KB8 gói đã check-in chưa: SAU (chỉ đọc từ ngày kích hoạt gói) ===';
SELECT CASE WHEN EXISTS (SELECT 1 FROM dbo.CHECK_IN WHERE MaGoiDaMua = @MaGoi AND ThoiGianVao >= @KichHoat) THEN 1 ELSE 0 END AS DaCheckIn;

SET STATISTICS IO, TIME OFF;
GO
SET NOEXEC OFF;
GO
