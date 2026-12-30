const express = require('express');
const { execQuery, resolveDbName } = require('../db');

const router = express.Router();

// GET /api/health — check both Baseline & Tuned DB connectivity and active performance indexes
router.get('/health', async (_req, res) => {
  const modes = ['baseline', 'tuned'];
  const status = {};

  for (const mode of modes) {
    const dbName = resolveDbName(mode);
    try {
      const r = await execQuery(mode, `
        SELECT i.name AS IndexName, OBJECT_NAME(i.object_id) AS TableName, ds.name AS DataSpace
        FROM sys.indexes AS i
        JOIN sys.data_spaces AS ds ON ds.data_space_id = i.data_space_id
        WHERE i.name LIKE 'IX_%'
          AND OBJECTPROPERTY(i.object_id, 'IsUserTable') = 1
        ORDER BY TableName, IndexName;
      `);
      const partCheck = await execQuery(mode, `
        SELECT CASE WHEN EXISTS (SELECT 1 FROM sys.partition_schemes WHERE name = N'ps_CheckIn_Thang') THEN 1 ELSE 0 END AS IsPartitioned;
      `);
      status[mode] = {
        connected: true,
        database: dbName,
        isPartitioned: partCheck.rows[0]?.IsPartitioned === 1,
        activePerfIndexes: r.rows,
      };
    } catch (err) {
      status[mode] = {
        connected: false,
        database: dbName,
        error: err.message,
      };
    }
  }

  res.json({ ok: true, status });
});

// POST /api/system/reset-fl08 — reset isolated FL-08 check-in demo fixtures on BOTH Baseline & Tuned DBs
// Preserves full parity with TH_DOANH_THU_NGAY (KB6), TH_CHI_TIEU_NGAY & HOI_VIEN (KB9), and LICH_SU_DIEM.
router.post('/reset-fl08', async (req, res) => {
  const targetModes = req.body?.mode && req.body?.both === false ? [req.body.mode] : ['baseline', 'tuned'];
  const resetSql = `
      SET XACT_ABORT ON;
      BEGIN TRANSACTION;

      DECLARE @OldGoi DECIMAL(12, 2) = 0;
      DECLARE @OldCnt INT = 0;
      SELECT @OldGoi = COALESCE(SUM(TongTien - GiamGia), 0),
             @OldCnt = COUNT(*)
      FROM dbo.HOA_DON
      WHERE MaHD LIKE 'HD9999%'
        AND TrangThai = N'Đã thanh toán'
        AND MaCN = 'CN01'
        AND CONVERT(date, NgayThanhToan) = '2026-12-01';

      DELETE FROM dbo.CHECK_IN
      WHERE ThoiGianVao >= CAST('2026-12-01T00:00:00' AS DATETIME2(0))
        AND MaHV IN ('HV99990001','HV99990002','HV99990003','HV99990004');
      DELETE FROM dbo.LICH_SU_DIEM WHERE MaHD LIKE 'HD9999%' OR MaHV IN ('HV99990001','HV99990002','HV99990003','HV99990004');
      DELETE FROM dbo.TH_CHI_TIEU_NGAY WHERE MaHV IN ('HV99990001','HV99990002','HV99990003','HV99990004');
      DELETE FROM dbo.GOI_DA_MUA WHERE MaGoiDaMua LIKE 'GM9999%';
      DELETE FROM dbo.CHI_TIET_HOA_DON WHERE MaHD LIKE 'HD9999%';
      DELETE FROM dbo.HOA_DON WHERE MaHD LIKE 'HD9999%';
      DELETE FROM dbo.HOI_VIEN WHERE MaHV IN ('HV99990001','HV99990002','HV99990003','HV99990004');

      DECLARE @MaNV CHAR(7) = (SELECT TOP (1) MaNV FROM dbo.NHAN_VIEN ORDER BY MaNV);
      DECLARE @GateGymCN01 CHAR(6) = (SELECT TOP (1) MaThietBi FROM dbo.CONG_QUET WHERE MaCN = 'CN01' AND MaDV = 'GYM' ORDER BY MaThietBi);

      INSERT INTO dbo.HOI_VIEN (MaHV, HoTen, SDT, NgaySinh, TrangThai, DiemHienCo, HangHoiVien, ChiTieu12Thang) VALUES
        ('HV99990001', N'FL08 Test Member Active 1',  '0909990001', '1998-01-01', N'Đang hoạt động', 50, 'Silver', 5000000),
        ('HV99990002', N'FL08 Test Member Overnight', '0909990002', '1997-02-02', N'Đang hoạt động', 50, 'Silver', 5000000),
        ('HV99990003', N'FL08 Test Member Spa Scope', '0909990003', '1996-03-03', N'Đang hoạt động', 10, 'Silver', 1000000),
        ('HV99990004', N'FL08 Test Member Locked',    '0909990004', '1995-04-04', N'Bị khóa',        50, 'Silver', 5000000);

      INSERT INTO dbo.HOA_DON (MaHD, MaCN, MaNVLap, MaHV, NgayLap, TrangThai, HinhThucThanhToan, NgayThanhToan, TongTien, GiamGia) VALUES
        ('HD99990001', 'CN01', @MaNV, 'HV99990001', '2026-12-01T09:00:00', N'Đã thanh toán', N'Tiền mặt', '2026-12-01T09:00:00', 5000000, 0),
        ('HD99990002', 'CN01', @MaNV, 'HV99990002', '2026-12-01T09:00:00', N'Đã thanh toán', N'Tiền mặt', '2026-12-01T09:00:00', 5000000, 0),
        ('HD99990003', 'CN01', @MaNV, 'HV99990003', '2026-12-01T09:00:00', N'Đã thanh toán', N'Tiền mặt', '2026-12-01T09:00:00', 1000000, 0),
        ('HD99990004', 'CN01', @MaNV, 'HV99990004', '2026-12-01T09:00:00', N'Đã thanh toán', N'Tiền mặt', '2026-12-01T09:00:00', 5000000, 0);

      INSERT INTO dbo.CHI_TIET_HOA_DON (MaHD, MaDong, LoaiDong, MaSP, MaGoi, DonGiaChot, SoLuong, GiamGiaDong) VALUES
        ('HD99990001', 1, 'GOI', NULL, 'GYM12', 5000000, 1, 0),
        ('HD99990002', 1, 'GOI', NULL, 'GYM12', 5000000, 1, 0),
        ('HD99990003', 1, 'GOI', NULL, 'SPA1',  1000000, 1, 0),
        ('HD99990004', 1, 'GOI', NULL, 'GYM12', 5000000, 1, 0);

      INSERT INTO dbo.GOI_DA_MUA (MaGoiDaMua, MaGoi, MaHD, MaDong, MaCNApDung, NgayKichHoat, NgayHetHan, SoBuoiConLai, TrangThai) VALUES
        ('GM99990001', 'GYM12', 'HD99990001', 1, NULL,   NULL,                  NULL,                  NULL, N'Chưa kích hoạt'),
        ('GM99990002', 'GYM12', 'HD99990002', 1, NULL,   '2026-12-01T09:00:00', '2027-12-01T09:00:00', NULL, N'Đang hiệu lực'),
        ('GM99990003', 'SPA1',  'HD99990003', 1, 'CN01', NULL,                  '2027-03-01T09:00:00', 1,    N'Chưa kích hoạt'),
        ('GM99990004', 'GYM12', 'HD99990004', 1, NULL,   '2026-12-01T09:00:00', '2027-12-01T09:00:00', NULL, N'Đang hiệu lực');

      INSERT INTO dbo.LICH_SU_DIEM (MaGD, MaHV, MaHD, Loai, SoDiem, ThoiDiem, MaYeuCau) VALUES
        ('GD99990001', 'HV99990001', 'HD99990001', N'Tích điểm', 50, '2026-12-01T09:00:00', 'FL08-EARN-HD99990001'),
        ('GD99990002', 'HV99990002', 'HD99990002', N'Tích điểm', 50, '2026-12-01T09:00:00', 'FL08-EARN-HD99990002'),
        ('GD99990003', 'HV99990003', 'HD99990003', N'Tích điểm', 10, '2026-12-01T09:00:00', 'FL08-EARN-HD99990003'),
        ('GD99990004', 'HV99990004', 'HD99990004', N'Tích điểm', 50, '2026-12-01T09:00:00', 'FL08-EARN-HD99990004');

      INSERT INTO dbo.TH_CHI_TIEU_NGAY (MaHV, Ngay, TongChiTieuHopLe) VALUES
        ('HV99990001', '2026-12-01', 5000000),
        ('HV99990002', '2026-12-01', 5000000),
        ('HV99990003', '2026-12-01', 1000000),
        ('HV99990004', '2026-12-01', 5000000);

      DECLARE @DeltaGoi DECIMAL(12, 2) = 16000000 - @OldGoi;
      DECLARE @DeltaCnt INT = 4 - @OldCnt;
      IF @DeltaGoi <> 0 OR @DeltaCnt <> 0
      BEGIN
        UPDATE dbo.TH_DOANH_THU_NGAY WITH (UPDLOCK, HOLDLOCK)
        SET DoanhThuGoi = DoanhThuGoi + @DeltaGoi,
            SoHoaDon    = SoHoaDon + @DeltaCnt
        WHERE Ngay = '2026-12-01' AND MaCN = 'CN01';

        IF @@ROWCOUNT = 0
          INSERT INTO dbo.TH_DOANH_THU_NGAY (Ngay, MaCN, DoanhThuSP, DoanhThuGoi, SoHoaDon)
          VALUES ('2026-12-01', 'CN01', 0, @DeltaGoi, @DeltaCnt);
      END;

      INSERT INTO dbo.CHECK_IN (MaCheckIn, MaHV, MaCN, MaGoiDaMua, MaThietBi, ThoiGianVao, ThoiGianRa)
      VALUES ('CI99990002', 'HV99990002', 'CN01', 'GM99990002', @GateGymCN01, '2026-12-10T21:00:00', NULL);

      COMMIT TRANSACTION;
  `;
  try {
    const results = [];
    for (const m of targetModes) {
      const r = await execQuery(m, resetSql);
      results.push(`${r.database} (${r.elapsedMs} ms)`);
    }
    res.json({ ok: true, message: `Đã reset fixture FL-08 trên ${results.join(' & ')} (đồng bộ TH_DOANH_THU_NGAY & TH_CHI_TIEU_NGAY).` });
  } catch (err) {
    res.status(500).json({ ok: false, error: { message: err.message } });
  }
});

module.exports = router;
