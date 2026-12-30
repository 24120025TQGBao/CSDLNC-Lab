:r db/constants.sql
-- Run with sqlcmd -b -v AsOf="2026-12-12" after importing the generated snapshot.
SET NOCOUNT ON;

DECLARE @asOf date = CONVERT(date, '$(AsOf)', 23);
DECLARE @snapshot datetime2(0) = CONVERT(datetime2(0), @asOf);
DECLARE @start datetime2(0) = DATEADD(month, -12, @snapshot);

IF EXISTS (SELECT 1 FROM dbo.HOI_VIEN WHERE NgayDangKy < @start OR NgayDangKy >= @snapshot)
OR EXISTS (SELECT 1 FROM dbo.HOA_DON
           WHERE NgayLap < @start OR NgayLap >= @snapshot
              OR NgayThanhToan >= @snapshot OR NgayHuy >= @snapshot)
OR EXISTS (SELECT 1 FROM dbo.LICH_SU_DIEM WHERE ThoiDiem < @start OR ThoiDiem >= @snapshot)
OR EXISTS (SELECT 1 FROM dbo.LICH_SU_CONG_TAC
           WHERE TuLuc < @start OR TuLuc >= @snapshot OR DenLuc >= @snapshot)
    THROW 50111, 'An event is outside the shared historical window.', 1;

IF EXISTS (
    SELECT 1 FROM (VALUES
        ((SELECT COUNT_BIG(*) FROM dbo.HOI_VIEN)), ((SELECT COUNT_BIG(*) FROM dbo.HOA_DON)),
        ((SELECT COUNT_BIG(*) FROM dbo.CHECK_IN)), ((SELECT COUNT_BIG(*) FROM dbo.LICH_HEN_PT))
    ) AS required_tables(TotalRows)
    WHERE TotalRows = 0
)
    THROW 50100, 'Expected members, invoices, visits and appointments in the seed snapshot.', 1;

IF EXISTS (
    SELECT 1
    FROM dbo.HOA_DON AS h
    OUTER APPLY (
        SELECT COUNT(*) AS SoDong, SUM(CAST(d.SoLuong AS bigint) * d.DonGiaChot) AS TongTien,
               SUM(CAST(d.GiamGiaDong AS bigint)) AS GiamGia
        FROM dbo.CHI_TIET_HOA_DON AS d WHERE d.MaHD = h.MaHD
    ) AS totals
    WHERE totals.SoDong = 0 OR h.TongTien <> totals.TongTien OR h.GiamGia <> totals.GiamGia
)
    THROW 50101, 'Invoice totals do not reconcile with invoice lines.', 1;

SELECT MaHV, SUM(SoDiem) AS Diem INTO #MemberPoints
FROM dbo.LICH_SU_DIEM GROUP BY MaHV;
CREATE UNIQUE CLUSTERED INDEX IX_MemberPoints ON #MemberPoints (MaHV);

-- @asOf (e.g. 2026-12-12) is the exclusive 00:00:00 snapshot boundary, so the last
-- completed business day in the snapshot is @lastDay = DATEADD(day, -1, @asOf) (2026-12-11).
-- Using (DATEADD(month, -12, @lastDay), @lastDay] matches usp_XetHangHangDem @Ngay = @lastDay.
DECLARE @lastDay date = DATEADD(day, -1, @asOf);
SELECT MaHV, SUM(TongChiTieuHopLe) AS ChiTieu INTO #MemberSpend
FROM dbo.TH_CHI_TIEU_NGAY
WHERE Ngay > DATEADD(month, -12, @lastDay) AND Ngay <= @lastDay
GROUP BY MaHV;
CREATE UNIQUE CLUSTERED INDEX IX_MemberSpend ON #MemberSpend (MaHV);

IF EXISTS (
    SELECT 1 FROM dbo.HOI_VIEN AS h
    LEFT JOIN #MemberPoints AS points ON points.MaHV = h.MaHV
    LEFT JOIN #MemberSpend AS spend ON spend.MaHV = h.MaHV
    WHERE h.DiemHienCo <> COALESCE(points.Diem, 0)
       OR h.ChiTieu12Thang <> COALESCE(spend.ChiTieu, 0)
       OR h.HangHoiVien <> CASE WHEN spend.ChiTieu >= 50000000 THEN '$(TierPlatinum)'
                               WHEN spend.ChiTieu >= 20000000 THEN '$(TierGold)' ELSE '$(TierSilver)' END
)
    THROW 50102, 'Member points, rolling spend or tier do not reconcile.', 1;

IF EXISTS (
    SELECT 1
    FROM dbo.LICH_SU_DIEM AS l JOIN dbo.HOA_DON AS h ON h.MaHD = l.MaHD
    WHERE h.MaHV IS NULL OR h.MaHV <> l.MaHV OR h.NgayThanhToan IS NULL
)
    THROW 50103, 'Invoice points do not belong to the invoice member.', 1;

IF EXISTS (
    SELECT 1
    FROM dbo.TH_CHI_TIEU_NGAY AS t
    FULL JOIN (
        SELECT MaHV, CONVERT(date, NgayThanhToan) AS Ngay, SUM(TongTien - GiamGia) AS ChiTieu
        FROM dbo.HOA_DON WHERE TrangThai = N'$(InvoicePaid)' AND MaHV IS NOT NULL
        GROUP BY MaHV, CONVERT(date, NgayThanhToan)
    ) AS actual ON actual.MaHV = t.MaHV AND actual.Ngay = t.Ngay
    WHERE COALESCE(t.TongChiTieuHopLe, 0) <> COALESCE(actual.ChiTieu, 0)
)
    THROW 50104, 'Daily eligible spending differs from paid, uncanceled invoices.', 1;

SELECT MaHD,
       SUM(CASE WHEN LoaiDong = '$(LineProduct)' THEN CAST(SoLuong AS bigint) * DonGiaChot - GiamGiaDong ELSE 0 END) AS DoanhThuSP,
       SUM(CASE WHEN LoaiDong = '$(LinePackage)' THEN CAST(SoLuong AS bigint) * DonGiaChot - GiamGiaDong ELSE 0 END) AS DoanhThuGoi
INTO #InvoiceRevenue
FROM dbo.CHI_TIET_HOA_DON GROUP BY MaHD;
WITH postings AS (
    SELECT CONVERT(date, h.NgayThanhToan) AS Ngay, h.MaCN, r.DoanhThuSP, r.DoanhThuGoi, 1 AS SoHoaDon
    FROM dbo.HOA_DON AS h JOIN #InvoiceRevenue AS r ON r.MaHD = h.MaHD
    WHERE h.NgayThanhToan IS NOT NULL
    UNION ALL
    SELECT CONVERT(date, h.NgayHuy), h.MaCN, -r.DoanhThuSP, -r.DoanhThuGoi, -1
    FROM dbo.HOA_DON AS h JOIN #InvoiceRevenue AS r ON r.MaHD = h.MaHD
    WHERE h.NgayThanhToan IS NOT NULL AND h.NgayHuy IS NOT NULL
)
SELECT Ngay, MaCN, SUM(DoanhThuSP) AS DoanhThuSP, SUM(DoanhThuGoi) AS DoanhThuGoi, SUM(SoHoaDon) AS SoHoaDon
INTO #DailyRevenue FROM postings GROUP BY Ngay, MaCN;

IF EXISTS (
    SELECT 1 FROM dbo.TH_DOANH_THU_NGAY AS t
    FULL JOIN #DailyRevenue AS actual ON actual.Ngay = t.Ngay AND actual.MaCN = t.MaCN
    WHERE COALESCE(t.DoanhThuSP, 0) <> COALESCE(actual.DoanhThuSP, 0)
       OR COALESCE(t.DoanhThuGoi, 0) <> COALESCE(actual.DoanhThuGoi, 0)
       OR COALESCE(t.SoHoaDon, 0) <> COALESCE(actual.SoHoaDon, 0)
)
    THROW 50105, 'Branch revenue or invoice counts do not reconcile.', 1;

IF EXISTS (
    SELECT 1 FROM (
        SELECT TuLuc, DenLuc,
               LEAD(TuLuc) OVER (PARTITION BY MaNV ORDER BY TuLuc) AS NextStart
        FROM dbo.LICH_SU_CONG_TAC
    ) AS assignments
    WHERE NextStart IS NOT NULL AND (DenLuc IS NULL OR DenLuc > NextStart)
) OR EXISTS (
    SELECT 1 FROM dbo.NHAN_VIEN AS n
    LEFT JOIN dbo.LICH_SU_CONG_TAC AS s ON s.MaNV = n.MaNV AND s.DenLuc IS NULL
    WHERE (n.TrangThaiLamViec = N'$(EmployeeWorking)' AND (n.ChiNhanhHienTai IS NULL OR s.MaNV IS NULL OR s.MaCN <> n.ChiNhanhHienTai))
       OR (n.TrangThaiLamViec = N'$(EmployeeLeft)' AND (n.ChiNhanhHienTai IS NOT NULL OR s.MaNV IS NOT NULL))
) OR EXISTS (
    SELECT 1 FROM dbo.CHI_NHANH AS c JOIN dbo.NHAN_VIEN AS n ON n.MaNV = c.MaNVQuanLy
    WHERE n.ChucVu <> N'$(RoleManager)' OR n.ChiNhanhHienTai IS NULL OR n.ChiNhanhHienTai <> c.MaCN
) OR EXISTS (
    SELECT 1 FROM dbo.HOA_DON AS h
    WHERE NOT EXISTS (
        SELECT 1 FROM dbo.LICH_SU_CONG_TAC AS s WHERE s.MaNV = h.MaNVLap AND s.MaCN = h.MaCN
          AND s.TuLuc <= h.NgayLap AND (s.DenLuc IS NULL OR h.NgayLap < s.DenLuc)
    )
)
    THROW 50106, 'Branch work assignments overlap or do not match employees, managers or invoices.', 1;

IF EXISTS (
    SELECT 1 FROM dbo.CHI_TIET_HOA_DON AS d
    JOIN dbo.HOA_DON AS h ON h.MaHD = d.MaHD
    LEFT JOIN dbo.GOI_DA_MUA AS p ON p.MaHD = d.MaHD AND p.MaDong = d.MaDong
    WHERE d.LoaiDong = '$(LinePackage)' AND h.NgayThanhToan IS NOT NULL AND (p.MaGoiDaMua IS NULL OR h.MaHV IS NULL)
) OR EXISTS (
    SELECT 1 FROM dbo.GOI_DA_MUA AS p JOIN dbo.HOA_DON AS h ON h.MaHD = p.MaHD
    WHERE h.NgayThanhToan IS NULL OR h.MaHV IS NULL OR p.NgayKichHoat < h.NgayThanhToan
       OR (h.NgayHuy IS NOT NULL AND p.TrangThai <> N'$(Canceled)')
)
    THROW 50107, 'A purchased package is missing or has an invalid source invoice.', 1;

IF EXISTS (
    SELECT 1 FROM dbo.GOI_DA_MUA AS p
    JOIN dbo.HOA_DON AS h ON h.MaHD = p.MaHD
    JOIN dbo.GOI_DICH_VU AS g ON g.MaGoi = p.MaGoi
    WHERE (g.MaDV IN ('$(ServicePt)', '$(ServiceSpa)') AND (p.MaCNApDung IS NULL OR p.MaCNApDung <> h.MaCN))
       OR (g.MaDV NOT IN ('$(ServicePt)', '$(ServiceSpa)') AND p.MaCNApDung IS NOT NULL)
)
    THROW 50113, 'Purchased package branch scope differs from the payment rule.', 1;

IF EXISTS (
    SELECT 1 FROM dbo.CHECK_IN AS i
    JOIN dbo.CHI_NHANH AS c ON c.MaCN = i.MaCN
    JOIN dbo.CONG_QUET AS gate ON gate.MaCN = i.MaCN AND gate.MaThietBi = i.MaThietBi
    JOIN dbo.GOI_DA_MUA AS p ON p.MaGoiDaMua = i.MaGoiDaMua
    JOIN dbo.GOI_DICH_VU AS catalog ON catalog.MaGoi = p.MaGoi
    JOIN dbo.HOA_DON AS h ON h.MaHD = p.MaHD
    WHERE h.MaHV IS NULL OR h.MaHV <> i.MaHV OR catalog.MaDV <> gate.MaDV OR catalog.MaDV = '$(ServicePt)'
       OR p.TrangThai = N'$(Canceled)'
       OR (p.MaCNApDung IS NOT NULL AND p.MaCNApDung <> i.MaCN)
       OR p.NgayKichHoat IS NULL OR p.NgayHetHan IS NULL
       OR i.ThoiGianVao < p.NgayKichHoat OR i.ThoiGianVao >= p.NgayHetHan
       OR CONVERT(time, i.ThoiGianVao) < c.GioMoCua OR CONVERT(time, i.ThoiGianVao) >= c.GioDongCua
       OR i.ThoiGianVao < @start OR i.ThoiGianVao >= @snapshot OR i.ThoiGianRa >= @snapshot
) OR EXISTS (
    SELECT 1 FROM (
        SELECT ThoiGianVao, ThoiGianRa,
               LEAD(ThoiGianVao) OVER (PARTITION BY MaHV ORDER BY ThoiGianVao, MaCheckIn) AS NextStart
        FROM dbo.CHECK_IN
    ) AS visits
    WHERE NextStart IS NOT NULL AND (ThoiGianRa IS NULL OR ThoiGianRa > NextStart)
)
    THROW 50108, 'A check-in overlaps another visit or violates member, gate, branch, or package rules.', 1;

WITH OccupancyEvents AS (
    SELECT MaCN, ThoiGianVao AS Moc, 1 AS Delta FROM dbo.CHECK_IN
    UNION ALL
    SELECT MaCN, ThoiGianRa, -1 FROM dbo.CHECK_IN WHERE ThoiGianRa IS NOT NULL
), AtInstant AS (
    SELECT MaCN, Moc, SUM(Delta) AS Delta FROM OccupancyEvents GROUP BY MaCN, Moc
)
SELECT MaCN, SUM(Delta) OVER (PARTITION BY MaCN ORDER BY Moc ROWS UNBOUNDED PRECEDING) AS Present
INTO #Occupancy
FROM AtInstant;

IF EXISTS (SELECT 1 FROM #Occupancy AS o JOIN dbo.CHI_NHANH AS c ON c.MaCN = o.MaCN
           WHERE o.Present > c.SucChua)
    THROW 50112, 'Observed simultaneous occupancy exceeds branch capacity.', 1;

-- Count the invalid appointments so the optimizer plans for the full snapshot.
DECLARE @invalidAppointments int;
SELECT @invalidAppointments = COUNT(*)
FROM dbo.LICH_HEN_PT AS a
JOIN dbo.CHI_NHANH AS c ON c.MaCN = a.MaCN
JOIN dbo.NHAN_VIEN AS pt ON pt.MaNV = a.MaPT
JOIN dbo.GOI_DA_MUA AS p ON p.MaGoiDaMua = a.MaGoiDaMua
JOIN dbo.GOI_DICH_VU AS catalog ON catalog.MaGoi = p.MaGoi
JOIN dbo.HOA_DON AS h ON h.MaHD = p.MaHD
WHERE h.MaHV IS NULL OR h.MaHV <> a.MaHV OR catalog.MaDV <> '$(ServicePt)' OR pt.ChucVu <> N'$(RoleTrainer)'
   OR (p.TrangThai = N'$(Canceled)' AND a.TrangThai <> N'$(PtCanceled)')
   OR (p.MaCNApDung IS NOT NULL AND p.MaCNApDung <> a.MaCN)
   OR p.NgayKichHoat IS NULL OR p.NgayHetHan IS NULL
   OR a.NgayGioTap <= p.NgayKichHoat OR a.NgayGioTap >= p.NgayHetHan
   OR CONVERT(time, a.NgayGioTap) < c.GioMoCua
   OR CONVERT(time, DATEADD(hour, 1, a.NgayGioTap)) > c.GioDongCua
   OR a.NgayGioTap < DATEADD(month, -12, @snapshot)
   OR a.NgayGioTap >= DATEADD(day, 14, @snapshot)
   OR (a.TrangThai = N'$(PtBooked)' AND a.NgayGioTap < @snapshot)
   OR (a.TrangThai = N'$(PtCompleted)' AND DATEADD(hour, 1, a.NgayGioTap) > @snapshot)
   OR a.ThoiDiemHuy >= @snapshot
   OR NOT EXISTS (
       SELECT 1 FROM dbo.LICH_SU_CONG_TAC AS s
       WHERE s.MaNV = a.MaPT AND s.MaCN = a.MaCN AND s.TuLuc <= a.NgayGioTap
         AND (s.DenLuc IS NULL OR a.NgayGioTap < s.DenLuc)
   );
IF @invalidAppointments > 0
    THROW 50109, 'A PT appointment violates member, package, hour, or branch assignment rules.', 1;

-- The generator's PT cancellations are member-initiated, so the two-hour refund rule applies.
SELECT MaGoiDaMua, COUNT(*) AS SoBuoi INTO #PtSessions
FROM dbo.LICH_HEN_PT
WHERE TrangThai <> N'$(PtCanceled)' OR ThoiDiemHuy > DATEADD(hour, -2, NgayGioTap)
GROUP BY MaGoiDaMua;
CREATE UNIQUE CLUSTERED INDEX IX_PtSessions ON #PtSessions (MaGoiDaMua);

SELECT i.MaGoiDaMua, COUNT(*) AS SoBuoi INTO #SpaSessions
FROM dbo.CHECK_IN AS i
JOIN dbo.CONG_QUET AS g ON g.MaCN = i.MaCN AND g.MaThietBi = i.MaThietBi
WHERE g.MaDV = '$(ServiceSpa)' GROUP BY i.MaGoiDaMua;
CREATE UNIQUE CLUSTERED INDEX IX_SpaSessions ON #SpaSessions (MaGoiDaMua);

IF EXISTS (
    SELECT 1 FROM dbo.GOI_DA_MUA AS p
    JOIN dbo.GOI_DICH_VU AS catalog ON catalog.MaGoi = p.MaGoi
    LEFT JOIN #PtSessions AS pt ON pt.MaGoiDaMua = p.MaGoiDaMua
    LEFT JOIN #SpaSessions AS spa ON spa.MaGoiDaMua = p.MaGoiDaMua
    WHERE (catalog.SoBuoi IS NULL AND p.SoBuoiConLai IS NOT NULL)
       OR (catalog.SoBuoi IS NOT NULL AND (p.SoBuoiConLai IS NULL
           OR p.SoBuoiConLai <> catalog.SoBuoi - COALESCE(pt.SoBuoi, 0) - COALESCE(spa.SoBuoi, 0)))
)
    THROW 50110, 'Remaining PT or Spa sessions do not reconcile.', 1;

SELECT N'Seed verification passed' AS Result,
       (SELECT COUNT_BIG(*) FROM dbo.HOI_VIEN) AS Members,
       (SELECT COUNT_BIG(*) FROM dbo.HOA_DON) AS Invoices,
       (SELECT COUNT_BIG(*) FROM dbo.CHECK_IN) AS Visits,
       (SELECT COUNT_BIG(*) FROM dbo.LICH_HEN_PT) AS Appointments;
