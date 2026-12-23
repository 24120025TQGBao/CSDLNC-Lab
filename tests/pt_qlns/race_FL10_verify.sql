:r db/constants.sql
-- ============================================================================
-- FL-10 Verify & Reconciliation: Kiểm tra trạng thái cuối, số buổi còn lại và
-- chạy đối soát toàn bộ điểm thưởng, chi tiêu ngày, doanh thu ngày cho fixture.
-- ============================================================================
SET NOCOUNT ON;
SET XACT_ABORT OFF;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;
GO

IF OBJECT_ID('tempdb..#FL10_KQ') IS NOT NULL DROP TABLE #FL10_KQ;
CREATE TABLE #FL10_KQ (
    STT     INT IDENTITY(1, 1) PRIMARY KEY,
    KiemTra NVARCHAR(180) NOT NULL,
    KetQua  NVARCHAR(10)  NOT NULL,
    ChiTiet NVARCHAR(500) NOT NULL
);

DECLARE @HD4 NVARCHAR(20), @GM4 NVARCHAR(20), @Buoi4 SMALLINT, @LH4 NVARCHAR(20);
DECLARE @HD5 NVARCHAR(20), @GM5 NVARCHAR(20), @Buoi5 SMALLINT, @LH5 NVARCHAR(20), @Huy5 DATETIME2(0);

SELECT @HD4 = TrangThai FROM dbo.HOA_DON WHERE MaHD = 'HD89000004';
SELECT @GM4 = TrangThai, @Buoi4 = SoBuoiConLai FROM dbo.GOI_DA_MUA WHERE MaGoiDaMua = 'GM89000004';
SELECT @LH4 = TrangThai FROM dbo.LICH_HEN_PT WHERE MaLichHen = 'LH89000004';

SELECT @HD5 = TrangThai FROM dbo.HOA_DON WHERE MaHD = 'HD89000005';
SELECT @GM5 = TrangThai, @Buoi5 = SoBuoiConLai FROM dbo.GOI_DA_MUA WHERE MaGoiDaMua = 'GM89000005';
SELECT @LH5 = TrangThai, @Huy5 = ThoiDiemHuy FROM dbo.LICH_HEN_PT WHERE MaLichHen = 'LH89000005';

-- 1. Order 1: Lịch hoàn thành chặn hủy hóa đơn HD89000004
INSERT INTO #FL10_KQ (KiemTra, KetQua, ChiTiet)
VALUES (
    N'Order 1 (KB3.2 trước): LH89000004=Đã hoàn thành chặn KB8; HD4=Đã thanh toán, GM4=Đang hiệu lực (9 buổi)',
    CASE WHEN @LH4 = N'$(PtCompleted)' AND @HD4 = N'$(InvoicePaid)' AND @GM4 = N'$(PackageActive)' AND @Buoi4 = 9
         THEN N'PASS' ELSE N'FAIL' END,
    CONCAT(N'HD4=', @HD4, N', GM4=', @GM4, N' (SoBuoi=', @Buoi4, N'), LH4=', @LH4)
);

-- 2. Order 2: Hóa đơn đã hủy chặn hoàn buổi lần 2 lên GM89000005
INSERT INTO #FL10_KQ (KiemTra, KetQua, ChiTiet)
VALUES (
    N'Order 2 (KB8 trước): HD5=Đã hủy, GM5=Đã hủy (SoBuoi=10 không hoàn đúp), LH5=Hủy',
    CASE WHEN @HD5 = N'$(Canceled)' AND @GM5 = N'$(Canceled)' AND @Buoi5 = 10 AND @LH5 = N'$(PtCanceled)' AND @Huy5 IS NOT NULL
         THEN N'PASS' ELSE N'FAIL' END,
    CONCAT(N'HD5=', @HD5, N', GM5=', @GM5, N' (SoBuoi=', @Buoi5, N'), LH5=', @LH5, N', ThoiDiemHuy=', CONVERT(VARCHAR(19), @Huy5, 120))
);

-- 3. Đối soát điểm thưởng (HOI_VIEN.DiemHienCo == SUM(LICH_SU_DIEM.SoDiem))
DECLARE @LechDiem INT;
SELECT @LechDiem = COUNT(*)
FROM dbo.HOI_VIEN AS hv
LEFT JOIN (
    SELECT MaHV, SUM(SoDiem) AS TongDiem
    FROM dbo.LICH_SU_DIEM
    WHERE MaHV IN ('HV89000001', 'HV89000002')
    GROUP BY MaHV
) AS d ON d.MaHV = hv.MaHV
WHERE hv.MaHV IN ('HV89000001', 'HV89000002')
  AND hv.DiemHienCo <> COALESCE(d.TongDiem, 0);

INSERT INTO #FL10_KQ (KiemTra, KetQua, ChiTiet)
VALUES (
    N'Đối soát điểm: HOI_VIEN.DiemHienCo khớp SUM(LICH_SU_DIEM.SoDiem) cho cả 2 hội viên fixture',
    CASE WHEN @LechDiem = 0 THEN N'PASS' ELSE N'FAIL' END,
    CONCAT(
        N'SoHoiVienLech=', @LechDiem,
        N' | HV1=', (SELECT DiemHienCo FROM dbo.HOI_VIEN WHERE MaHV = 'HV89000001'),
        N', HV2=', (SELECT DiemHienCo FROM dbo.HOI_VIEN WHERE MaHV = 'HV89000002')
    )
);

-- 4. Đối soát chi tiêu ngày (TH_CHI_TIEU_NGAY khớp hóa đơn Đã thanh toán chưa hủy)
DECLARE @LechChiTieu INT;
WITH ActualSpend AS (
    SELECT MaHV, CONVERT(DATE, NgayThanhToan) AS Ngay, SUM(TongTien - GiamGia) AS ChiTieu
    FROM dbo.HOA_DON
    WHERE MaHV IN ('HV89000001', 'HV89000002')
      AND TrangThai = N'$(InvoicePaid)'
    GROUP BY MaHV, CONVERT(DATE, NgayThanhToan)
),
TableSpend AS (
    SELECT MaHV, Ngay, TongChiTieuHopLe
    FROM dbo.TH_CHI_TIEU_NGAY
    WHERE MaHV IN ('HV89000001', 'HV89000002')
)
SELECT @LechChiTieu = COUNT(*)
FROM TableSpend AS t
FULL JOIN ActualSpend AS a ON a.MaHV = t.MaHV AND a.Ngay = t.Ngay
WHERE COALESCE(t.TongChiTieuHopLe, 0) <> COALESCE(a.ChiTieu, 0);

INSERT INTO #FL10_KQ (KiemTra, KetQua, ChiTiet)
VALUES (
    N'Đối soát chi tiêu: TH_CHI_TIEU_NGAY khớp hóa đơn Đã thanh toán gốc (HV2 ngày 2026-12-10 về 0)',
    CASE WHEN @LechChiTieu = 0 THEN N'PASS' ELSE N'FAIL' END,
    CONCAT(
        N'SoDongLech=', @LechChiTieu,
        N' | HV1.ChiTieu12T=', (SELECT ChiTieu12Thang FROM dbo.HOI_VIEN WHERE MaHV = 'HV89000001'),
        N', HV2.ChiTieu12T=', (SELECT ChiTieu12Thang FROM dbo.HOI_VIEN WHERE MaHV = 'HV89000002')
    )
);

-- 5. Đối soát doanh thu ngày có dấu (TH_DOANH_THU_NGAY cho CN91/CN92 khớp bút toán + ngày TT / - ngày hủy)
DECLARE @LechDoanhThu INT;
WITH InvoiceRev AS (
    SELECT MaHD,
           SUM(CASE WHEN LoaiDong = '$(LineProduct)' THEN CAST(SoLuong AS BIGINT) * DonGiaChot - GiamGiaDong ELSE 0 END) AS DoanhThuSP,
           SUM(CASE WHEN LoaiDong = '$(LinePackage)' THEN CAST(SoLuong AS BIGINT) * DonGiaChot - GiamGiaDong ELSE 0 END) AS DoanhThuGoi
    FROM dbo.CHI_TIET_HOA_DON
    WHERE MaHD LIKE 'HD89%'
    GROUP BY MaHD
),
Postings AS (
    SELECT CONVERT(DATE, h.NgayThanhToan) AS Ngay, h.MaCN, r.DoanhThuSP, r.DoanhThuGoi, 1 AS SoHoaDon
    FROM dbo.HOA_DON AS h JOIN InvoiceRev AS r ON r.MaHD = h.MaHD
    WHERE h.MaCN IN ('CN91', 'CN92') AND h.NgayThanhToan IS NOT NULL
    UNION ALL
    SELECT CONVERT(DATE, h.NgayHuy), h.MaCN, -r.DoanhThuSP, -r.DoanhThuGoi, -1
    FROM dbo.HOA_DON AS h JOIN InvoiceRev AS r ON r.MaHD = h.MaHD
    WHERE h.MaCN IN ('CN91', 'CN92') AND h.NgayThanhToan IS NOT NULL AND h.NgayHuy IS NOT NULL
),
ActualRev AS (
    SELECT Ngay, MaCN, SUM(DoanhThuSP) AS DoanhThuSP, SUM(DoanhThuGoi) AS DoanhThuGoi, SUM(SoHoaDon) AS SoHoaDon
    FROM Postings GROUP BY Ngay, MaCN
),
TableRev AS (
    SELECT Ngay, MaCN, DoanhThuSP, DoanhThuGoi, SoHoaDon
    FROM dbo.TH_DOANH_THU_NGAY
    WHERE MaCN IN ('CN91', 'CN92')
)
SELECT @LechDoanhThu = COUNT(*)
FROM TableRev AS t
FULL JOIN ActualRev AS a ON a.Ngay = t.Ngay AND a.MaCN = t.MaCN
WHERE COALESCE(t.DoanhThuSP, 0) <> COALESCE(a.DoanhThuSP, 0)
   OR COALESCE(t.DoanhThuGoi, 0) <> COALESCE(a.DoanhThuGoi, 0)
   OR COALESCE(t.SoHoaDon, 0) <> COALESCE(a.SoHoaDon, 0);

INSERT INTO #FL10_KQ (KiemTra, KetQua, ChiTiet)
VALUES (
    N'Đối soát doanh thu ngày: TH_DOANH_THU_NGAY (CN91/CN92) khớp bút toán có dấu (+ngày TT / -ngày hủy)',
    CASE WHEN @LechDoanhThu = 0 THEN N'PASS' ELSE N'FAIL' END,
    CONCAT(
        N'SoDongLech=', @LechDoanhThu,
        N' | 2026-12-10(CN91)=', (SELECT CONCAT(DoanhThuGoi, N' / ', SoHoaDon, N' HD') FROM dbo.TH_DOANH_THU_NGAY WHERE Ngay = '2026-12-10' AND MaCN = 'CN91'),
        N' | 2026-12-12(CN91)=', (SELECT CONCAT(DoanhThuGoi, N' / ', SoHoaDon, N' HD') FROM dbo.TH_DOANH_THU_NGAY WHERE Ngay = '2026-12-12' AND MaCN = 'CN91')
    )
);

-- 6. Đối soát số buổi còn lại của các gói PT fixture (GM89000004, GM89000005)
DECLARE @LechBuoi INT;
SELECT @LechBuoi = COUNT(*)
FROM dbo.GOI_DA_MUA AS p
JOIN dbo.GOI_DICH_VU AS d ON d.MaGoi = p.MaGoi
LEFT JOIN (
    SELECT MaGoiDaMua, COUNT(*) AS SoBuoiDaTru
    FROM dbo.LICH_HEN_PT
    WHERE MaGoiDaMua IN ('GM89000004', 'GM89000005')
      AND TrangThai <> N'$(PtCanceled)'
    GROUP BY MaGoiDaMua
) AS u ON u.MaGoiDaMua = p.MaGoiDaMua
WHERE p.MaGoiDaMua IN ('GM89000004', 'GM89000005')
  AND p.SoBuoiConLai <> d.SoBuoi - COALESCE(u.SoBuoiDaTru, 0);

INSERT INTO #FL10_KQ (KiemTra, KetQua, ChiTiet)
VALUES (
    N'Đối soát số buổi gói PT: GM89000004 và GM89000005 khớp chính xác với LICH_HEN_PT',
    CASE WHEN @LechBuoi = 0 THEN N'PASS' ELSE N'FAIL' END,
    CONCAT(N'SoGoiLech=', @LechBuoi, N' | GM4=', @Buoi4, N', GM5=', @Buoi5)
);

SELECT STT, KiemTra, KetQua, ChiTiet FROM #FL10_KQ ORDER BY STT;

IF EXISTS (SELECT 1 FROM #FL10_KQ WHERE KetQua <> N'PASS')
    THROW 52910, N'FL-10 có ít nhất 1 bước kiểm tra hoặc đối soát FAIL.', 1;
GO
