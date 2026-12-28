const express = require('express');
const { sql, getPool, execProc, execQuery, resolveDbName } = require('../db');

const router = express.Router();

/**
 * Parse a wall-clock datetime string (e.g. '2026-12-18T18:00:00' or '2026-12-18 18:00:00')
 * into a UTC Date with the exact same year/month/day/hour/minute/second digits so tedious
 * (default useUTC: true) sends the exact wall-clock DATETIME2(0) to SQL Server regardless of host timezone.
 */
function parseSqlDateTime(val) {
  if (val === null || val === undefined) return null;
  const s = String(val).trim();
  if (!s) return null;
  const m = s.match(/^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2})(?::(\d{2}))?(?:\.\d{1,3})?Z?$/);
  if (m) {
    const [, y, mo, d, h, mi, sec = '00'] = m;
    const dt = new Date(Date.UTC(+y, +mo - 1, +d, +h, +mi, +sec));
    if (dt.toISOString().slice(0, 19) === `${y}-${mo}-${d}T${h}:${mi}:${sec}`) return dt;
  }
  const err = new Error(`Ngày giờ không hợp lệ: "${s}" (định dạng YYYY-MM-DDTHH:mm:ss).`);
  err.status = 400;
  throw err;
}

function cleanStr(val) {
  if (val === null || val === undefined) return null;
  const s = String(val).trim();
  return s === '' ? null : s;
}

/**
 * Build isolated FL-09 / FL-10 / FL-14 fixture reset/cleanup SQL (exact mirror of tests/pt_qlns/fixture_pt_qlns_reset.sql).
 */
function buildPtFixtureSql(action = 'RESET') {
  const act = String(action).toUpperCase() === 'CLEANUP' ? 'CLEANUP' : 'RESET';
  const cleanupPart = `
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET ANSI_NULLS ON;
    SET ANSI_PADDING ON;
    SET ANSI_WARNINGS ON;
    SET ARITHABORT ON;
    SET CONCAT_NULL_YIELDS_NULL ON;
    SET QUOTED_IDENTIFIER ON;
    SET NUMERIC_ROUNDABORT OFF;

    BEGIN TRANSACTION;

    DELETE FROM dbo.LICH_HEN_PT
    WHERE MaLichHen LIKE 'LH89%'
       OR MaHV IN ('HV89000001', 'HV89000002')
       OR MaPT LIKE 'NV89%'
       OR MaCN IN ('CN91', 'CN92')
       OR MaGoiDaMua LIKE 'GM89%';

    IF EXISTS (SELECT 1 FROM dbo.HOI_VIEN WHERE MaHV IN ('HV89000001', 'HV89000002'))
       OR EXISTS (SELECT 1 FROM dbo.CHI_NHANH WHERE MaCN IN ('CN91', 'CN92'))
    BEGIN
        DELETE FROM dbo.CHECK_IN
        WHERE ThoiGianVao >= '2026-10-15T00:00:00'
          AND (
               MaHV IN ('HV89000001', 'HV89000002')
            OR MaCN IN ('CN91', 'CN92')
            OR MaGoiDaMua LIKE 'GM89%'
          );
    END;

    DELETE FROM dbo.GOI_DA_MUA
    WHERE MaGoiDaMua LIKE 'GM89%'
       OR MaHD LIKE 'HD89%';

    DELETE FROM dbo.LICH_SU_DIEM
    WHERE MaGD LIKE 'GD89%'
       OR MaHV IN ('HV89000001', 'HV89000002')
       OR MaHD LIKE 'HD89%';

    DELETE FROM dbo.CHI_TIET_HOA_DON
    WHERE MaHD LIKE 'HD89%';

    DELETE FROM dbo.HOA_DON
    WHERE MaHD LIKE 'HD89%';

    DELETE FROM dbo.TH_CHI_TIEU_NGAY
    WHERE MaHV IN ('HV89000001', 'HV89000002');

    DELETE FROM dbo.TH_DOANH_THU_NGAY
    WHERE MaCN IN ('CN91', 'CN92');

    DELETE FROM dbo.LICH_SU_CONG_TAC
    WHERE MaDot LIKE 'CT89%'
       OR MaNV LIKE 'NV89%'
       OR MaCN IN ('CN91', 'CN92');

    UPDATE dbo.CHI_NHANH
    SET MaNVQuanLy = NULL
    WHERE MaCN IN ('CN91', 'CN92')
       OR MaNVQuanLy LIKE 'NV89%';

    DELETE FROM dbo.NHAN_VIEN
    WHERE MaNV LIKE 'NV89%';

    DELETE FROM dbo.CONG_QUET
    WHERE MaCN IN ('CN91', 'CN92');

    DELETE FROM dbo.TON_KHO
    WHERE MaCN IN ('CN91', 'CN92');

    DELETE FROM dbo.CHI_NHANH_DICH_VU
    WHERE MaCN IN ('CN91', 'CN92');

    DELETE FROM dbo.CHI_NHANH
    WHERE MaCN IN ('CN91', 'CN92');

    DELETE FROM dbo.GOI_DICH_VU
    WHERE MaGoi = 'PT_FX';

    DELETE FROM dbo.HOI_VIEN
    WHERE MaHV IN ('HV89000001', 'HV89000002');
  `;

  if (act === 'CLEANUP') {
    return `${cleanupPart}\nCOMMIT TRANSACTION;`;
  }

  return `${cleanupPart}
    IF NOT EXISTS (SELECT 1 FROM dbo.DICH_VU WHERE MaDV = 'PT')
        INSERT INTO dbo.DICH_VU (MaDV, TenDV) VALUES ('PT', N'PT 1-1');

    INSERT INTO dbo.GOI_DICH_VU (MaGoi, MaDV, TenGoi, ThoiHanThang, SoBuoi, GiaTien, TrangThai)
    VALUES ('PT_FX', 'PT', N'Gói PT Fixture 10 buổi', 6, 10, 10000000, N'Đang bán');

    INSERT INTO dbo.CHI_NHANH (MaCN, TenCN, DiaChi, SDT, GioMoCua, GioDongCua, TrangThai, SucChua, MaNVQuanLy)
    VALUES
        ('CN91', N'FitLife Fixture Quận 1', N'91 Nguyễn Huệ, Q.1, TP.HCM', '02839000091', '06:00:00', '22:00:00', N'Đang hoạt động', 500, NULL),
        ('CN92', N'FitLife Fixture Quận 3', N'92 Võ Văn Tần, Q.3, TP.HCM', '02839000092', '06:00:00', '22:00:00', N'Đang hoạt động', 500, NULL);

    INSERT INTO dbo.CHI_NHANH_DICH_VU (MaCN, MaDV)
    VALUES
        ('CN91', 'PT'),
        ('CN92', 'PT');

    INSERT INTO dbo.NHAN_VIEN (MaNV, HoTen, SDT, ChucVu, LuongCoBan, ChiNhanhHienTai, TrangThaiLamViec)
    VALUES
        ('NV89001', N'HLV Fixture A (Điều chuyển)',  '0908900001', N'HLV',               10000000, 'CN91', N'Đang làm'),
        ('NV89002', N'HLV Fixture B (Nhận chuyển)',  '0908900002', N'HLV',               10000000, 'CN91', N'Đang làm'),
        ('NV89003', N'Quản lý Fixture CN91',         '0908900003', N'Quản lý chi nhánh', 15000000, 'CN91', N'Đang làm'),
        ('NV89004', N'HLV Fixture C (0 buổi dạy)',   '0908900004', N'HLV',                9000000, 'CN92', N'Đang làm'),
        ('NV89005', N'NV Fixture D (Đổi chức vụ)',   '0908900005', N'Lễ tân',             8000000, 'CN91', N'Đang làm');

    UPDATE dbo.CHI_NHANH
    SET MaNVQuanLy = 'NV89003'
    WHERE MaCN = 'CN91';

    INSERT INTO dbo.LICH_SU_CONG_TAC (MaDot, MaNV, MaCN, TuLuc, DenLuc)
    VALUES
        ('CT890001', 'NV89001', 'CN91', '2026-10-01T00:00:00', NULL),
        ('CT890002', 'NV89002', 'CN91', '2026-10-01T00:00:00', NULL),
        ('CT890003', 'NV89003', 'CN91', '2026-10-01T00:00:00', NULL),
        ('CT890004', 'NV89004', 'CN92', '2026-10-01T00:00:00', NULL),
        ('CT890005', 'NV89005', 'CN91', '2026-10-01T00:00:00', NULL);

    INSERT INTO dbo.HOI_VIEN (
        MaHV, HoTen, SDT, Email, CCCD, GioiTinh, NgaySinh, NgayDangKy,
        TrangThai, DiemHienCo, HangHoiVien, ChiTieu12Thang
    )
    VALUES
        ('HV89000001', N'Hội viên Fixture 01', '0918900001', 'hv89000001@fitlife.test', '079089000001', N'Nữ',  '1998-05-15', '2026-10-15', N'Đang hoạt động', 300, 'Gold', 30000000.00),
        ('HV89000002', N'Hội viên Fixture 02', '0918900002', 'hv89000002@fitlife.test', '079089000002', N'Nam', '1996-08-20', '2026-10-15', N'Đang hoạt động', 300, 'Gold', 30000000.00);

    INSERT INTO dbo.HOA_DON (
        MaHD, MaCN, MaNVLap, MaHV, NgayLap, NgayHuy, TrangThai,
        HinhThucThanhToan, NgayThanhToan, TongTien, GiamGia
    )
    VALUES
        ('HD89000001', 'CN91', 'NV89003', 'HV89000001', '2026-11-01T08:55:00', NULL, N'Đã thanh toán', N'VNPay', '2026-11-01T09:00:00', 10000000.00, 0.00),
        ('HD89000002', 'CN91', 'NV89003', 'HV89000001', '2026-12-09T08:55:00', NULL, N'Đã thanh toán', N'VNPay', '2026-12-09T09:00:00', 10000000.00, 0.00),
        ('HD89000003', 'CN91', 'NV89003', 'HV89000002', '2026-12-09T08:55:00', NULL, N'Đã thanh toán', N'VNPay', '2026-12-09T09:00:00', 10000000.00, 0.00),
        ('HD89000004', 'CN91', 'NV89003', 'HV89000001', '2026-12-10T08:55:00', NULL, N'Đã thanh toán', N'Thẻ',   '2026-12-10T09:00:00', 10000000.00, 0.00),
        ('HD89000005', 'CN91', 'NV89003', 'HV89000002', '2026-12-10T08:55:00', NULL, N'Đã thanh toán', N'Thẻ',   '2026-12-10T09:00:00', 10000000.00, 0.00),
        ('HD89000006', 'CN92', 'NV89004', 'HV89000002', '2026-11-10T08:55:00', NULL, N'Đã thanh toán', N'VNPay', '2026-11-10T09:00:00', 10000000.00, 0.00);

    INSERT INTO dbo.CHI_TIET_HOA_DON (MaHD, MaDong, LoaiDong, MaSP, MaGoi, DonGiaChot, SoLuong, GiamGiaDong)
    VALUES
        ('HD89000001', 1, 'GOI', NULL, 'PT_FX', 10000000, 1, 0),
        ('HD89000002', 1, 'GOI', NULL, 'PT_FX', 10000000, 1, 0),
        ('HD89000003', 1, 'GOI', NULL, 'PT_FX', 10000000, 1, 0),
        ('HD89000004', 1, 'GOI', NULL, 'PT_FX', 10000000, 1, 0),
        ('HD89000005', 1, 'GOI', NULL, 'PT_FX', 10000000, 1, 0),
        ('HD89000006', 1, 'GOI', NULL, 'PT_FX', 10000000, 1, 0);

    INSERT INTO dbo.GOI_DA_MUA (
        MaGoiDaMua, MaGoi, MaHD, MaDong, MaCNApDung,
        NgayKichHoat, NgayHetHan, SoBuoiConLai, TrangThai
    )
    VALUES
        ('GM89000001', 'PT_FX', 'HD89000001', 1, 'CN91', '2026-11-01T10:00:00', '2027-05-01T10:00:00',  7, N'Đang hiệu lực'),
        ('GM89000002', 'PT_FX', 'HD89000002', 1, 'CN91', NULL,                  NULL,                  10, N'Chưa kích hoạt'),
        ('GM89000003', 'PT_FX', 'HD89000003', 1, 'CN91', NULL,                  NULL,                  10, N'Chưa kích hoạt'),
        ('GM89000004', 'PT_FX', 'HD89000004', 1, 'CN91', '2026-12-10T10:00:00', '2027-06-10T10:00:00',  9, N'Đang hiệu lực'),
        ('GM89000005', 'PT_FX', 'HD89000005', 1, 'CN91', '2026-12-10T10:00:00', '2027-06-10T10:00:00',  9, N'Đang hiệu lực'),
        ('GM89000006', 'PT_FX', 'HD89000006', 1, 'CN92', NULL,                  NULL,                  10, N'Chưa kích hoạt');

    INSERT INTO dbo.LICH_SU_DIEM (MaGD, MaHV, MaHD, Loai, SoDiem, ThoiDiem, MaYeuCau)
    VALUES
        ('GD89000001', 'HV89000001', 'HD89000001', N'Tích điểm', 100, '2026-11-01T09:00:00', 'TT-HD89000001-TICH'),
        ('GD89000002', 'HV89000001', 'HD89000002', N'Tích điểm', 100, '2026-12-09T09:00:00', 'TT-HD89000002-TICH'),
        ('GD89000003', 'HV89000002', 'HD89000003', N'Tích điểm', 100, '2026-12-09T09:00:00', 'TT-HD89000003-TICH'),
        ('GD89000004', 'HV89000001', 'HD89000004', N'Tích điểm', 100, '2026-12-10T09:00:00', 'TT-HD89000004-TICH'),
        ('GD89000005', 'HV89000002', 'HD89000005', N'Tích điểm', 100, '2026-12-10T09:00:00', 'TT-HD89000005-TICH'),
        ('GD89000006', 'HV89000002', 'HD89000006', N'Tích điểm', 100, '2026-11-10T09:00:00', 'TT-HD89000006-TICH');

    INSERT INTO dbo.TH_CHI_TIEU_NGAY (MaHV, Ngay, TongChiTieuHopLe)
    VALUES
        ('HV89000001', '2026-11-01', 10000000.00),
        ('HV89000001', '2026-12-09', 10000000.00),
        ('HV89000001', '2026-12-10', 10000000.00),
        ('HV89000002', '2026-11-10', 10000000.00),
        ('HV89000002', '2026-12-09', 10000000.00),
        ('HV89000002', '2026-12-10', 10000000.00);

    INSERT INTO dbo.TH_DOANH_THU_NGAY (Ngay, MaCN, DoanhThuSP, DoanhThuGoi, SoHoaDon)
    VALUES
        ('2026-11-01', 'CN91', 0.00, 10000000.00, 1),
        ('2026-11-10', 'CN92', 0.00, 10000000.00, 1),
        ('2026-12-09', 'CN91', 0.00, 20000000.00, 2),
        ('2026-12-10', 'CN91', 0.00, 20000000.00, 2);

    INSERT INTO dbo.LICH_HEN_PT (
        MaLichHen, MaHV, MaPT, MaCN, MaGoiDaMua, NgayGioTap, TrangThai, DanhGia, ThoiDiemHuy
    )
    VALUES
        ('LH89000001', 'HV89000001', 'NV89001', 'CN91', 'GM89000001', '2026-11-10T09:00:00', N'Đã hoàn thành', 5,    NULL),
        ('LH89000002', 'HV89000001', 'NV89005', 'CN91', 'GM89000001', '2026-11-12T09:00:00', N'Đã hoàn thành', NULL, NULL),
        ('LH89000003', 'HV89000001', 'NV89001', 'CN91', 'GM89000001', '2026-11-16T10:00:00', N'Đã đặt',        NULL, NULL),
        ('LH89000004', 'HV89000001', 'NV89002', 'CN91', 'GM89000004', '2026-12-12T08:00:00', N'Đã đặt',        NULL, NULL),
        ('LH89000005', 'HV89000002', 'NV89002', 'CN91', 'GM89000005', '2026-12-15T10:00:00', N'Đã đặt',        NULL, NULL);

    COMMIT TRANSACTION;
  `;
}

/**
 * Helper: Execute a stored procedure with SET STATISTICS IO ON to capture live
 * SQL Server logical reads (specifically LICH_HEN_PT & total logical reads) alongside elapsedMs.
 */
async function execWithStatsIo(mode, sqlBatch, inputs = []) {
  const { pool, database } = await getPool(mode);
  const request = pool.request();
  for (const param of inputs) {
    request.input(param.name, param.type, param.value);
  }

  const ioLines = [];
  request.on('info', (info) => {
    if (info && info.message && info.message.includes('logical reads')) {
      ioLines.push(info.message);
    }
  });

  const wrappedSql = `
    SET NOCOUNT ON;
    SET STATISTICS IO ON;
    ${sqlBatch}
    SET STATISTICS IO OFF;
  `;

  const start = process.hrtime.bigint();
  try {
    const result = await request.query(wrappedSql);
    const elapsedMs = Number((Number(process.hrtime.bigint() - start) / 1e6).toFixed(2));

    const tableReads = {};
    let totalLogicalReads = 0;
    for (const line of ioLines) {
      const m = line.match(/Table '([^']+)'\. .*?logical reads (\d+)/i);
      if (m) {
        const tbl = m[1];
        const reads = Number(m[2]);
        tableReads[tbl] = (tableReads[tbl] || 0) + reads;
        totalLogicalReads += reads;
      }
    }

    return {
      ok: true,
      mode,
      database,
      elapsedMs,
      lichHenPtReads: tableReads.LICH_HEN_PT || 0,
      totalLogicalReads,
      tableReads,
      recordsets: result.recordsets || [],
      rows: result.recordset || [],
    };
  } catch (err) {
    const elapsedMs = Number((Number(process.hrtime.bigint() - start) / 1e6).toFixed(2));
    const sqlErr = err.originalError?.info || err;
    return {
      ok: false,
      mode,
      database,
      elapsedMs,
      error: {
        number: sqlErr.number || err.number || null,
        message: sqlErr.message || err.message || 'Unknown SQL error',
      },
    };
  }
}

// ============================================================================
// 1. OVERVIEW, LOOKUPS & FIXTURE MANAGEMENT
// ============================================================================

// GET /api/pt/overview?mode=baseline|tuned&maCN=...&trangThai=...&fixtureOnly=0|1
router.get('/overview', async (req, res) => {
  const mode = req.query.mode || 'tuned';
  const maCN = (req.query.maCN || '').trim();
  const trangThai = (req.query.trangThai || '').trim();
  const fixtureOnly = req.query.fixtureOnly === '1' || req.query.fixtureOnly === 'true';

  try {
    const [statsRes, branchesRes, staffRes, appointmentsRes, i3Res] = await Promise.all([
      execQuery(mode, `
        SELECT
          (SELECT COUNT(*) FROM dbo.LICH_HEN_PT) AS TotalAppointments,
          (SELECT COUNT(*) FROM dbo.LICH_HEN_PT WHERE TrangThai = N'Đã đặt') AS BookedCount,
          (SELECT COUNT(*) FROM dbo.LICH_HEN_PT WHERE TrangThai = N'Đã hoàn thành') AS CompletedCount,
          (SELECT COUNT(*) FROM dbo.LICH_HEN_PT WHERE TrangThai = N'Hủy') AS CanceledCount,
          (SELECT COUNT(*) FROM dbo.NHAN_VIEN WHERE ChucVu = N'HLV' AND TrangThaiLamViec = N'Đang làm') AS ActiveTrainers,
          (SELECT CASE WHEN EXISTS (SELECT 1 FROM dbo.CHI_NHANH WHERE MaCN = 'CN91') THEN 1 ELSE 0 END) AS HasFixture;
      `),
      execQuery(mode, `
        SELECT cn.MaCN, cn.TenCN, cn.GioMoCua, cn.GioDongCua, cn.TrangThai, cn.MaNVQuanLy,
               CASE WHEN EXISTS (SELECT 1 FROM dbo.CHI_NHANH_DICH_VU dv WHERE dv.MaCN = cn.MaCN AND dv.MaDV = 'PT') THEN 1 ELSE 0 END AS HasPtService
        FROM dbo.CHI_NHANH AS cn
        ORDER BY CASE WHEN cn.MaCN LIKE 'CN9%' THEN 0 ELSE 1 END, cn.MaCN;
      `),
      execQuery(mode, `
        SELECT nv.MaNV, nv.HoTen, nv.SDT, nv.ChucVu, nv.LuongCoBan, nv.ChiNhanhHienTai, nv.TrangThaiLamViec,
               cn.TenCN AS TenChiNhanhHienTai,
               (SELECT TOP (1) ls.TuLuc FROM dbo.LICH_SU_CONG_TAC ls WHERE ls.MaNV = nv.MaNV AND ls.DenLuc IS NULL) AS TuLucHienTai,
               (SELECT COUNT(*) FROM dbo.LICH_HEN_PT lh WHERE lh.MaPT = nv.MaNV AND lh.TrangThai = N'Đã đặt') AS SoLichDaDat,
               CASE WHEN EXISTS (SELECT 1 FROM dbo.CHI_NHANH c WHERE c.MaNVQuanLy = nv.MaNV) THEN 1 ELSE 0 END AS LaQuanLyCN
        FROM dbo.NHAN_VIEN AS nv
        LEFT JOIN dbo.CHI_NHANH AS cn ON cn.MaCN = nv.ChiNhanhHienTai
        ORDER BY CASE WHEN nv.MaNV LIKE 'NV89%' THEN 0 ELSE 1 END,
                 CASE WHEN nv.ChucVu = N'HLV' THEN 0 ELSE 1 END,
                 nv.MaNV;
      `),
      execQuery(
        mode,
        `
        SELECT TOP (40)
          lh.MaLichHen,
          lh.MaHV,
          hv.HoTen AS TenHV,
          lh.MaPT,
          nv.HoTen AS TenPT,
          lh.MaCN,
          cn.TenCN,
          lh.MaGoiDaMua,
          gdm.SoBuoiConLai,
          gdm.TrangThai AS TrangThaiGoi,
          lh.NgayGioTap,
          lh.TrangThai,
          lh.ThoiDiemHuy,
          lh.DanhGia
        FROM dbo.LICH_HEN_PT AS lh
        JOIN dbo.HOI_VIEN AS hv ON hv.MaHV = lh.MaHV
        JOIN dbo.NHAN_VIEN AS nv ON nv.MaNV = lh.MaPT
        JOIN dbo.CHI_NHANH AS cn ON cn.MaCN = lh.MaCN
        JOIN dbo.GOI_DA_MUA AS gdm ON gdm.MaGoiDaMua = lh.MaGoiDaMua
        WHERE (@MaCN = '' OR lh.MaCN = @MaCN)
          AND (@TrangThai = N'' OR lh.TrangThai = @TrangThai)
          AND (@FixtureOnly = 0 OR lh.MaLichHen LIKE 'LH89%' OR lh.MaCN IN ('CN91', 'CN92') OR lh.MaHV IN ('HV89000001', 'HV89000002'))
        ORDER BY
          CASE WHEN lh.MaLichHen LIKE 'LH89%' OR lh.MaCN IN ('CN91', 'CN92') THEN 0 ELSE 1 END,
          CASE lh.TrangThai WHEN N'Đã đặt' THEN 0 WHEN N'Đã hoàn thành' THEN 1 ELSE 2 END,
          lh.NgayGioTap DESC;
        `,
        [
          { name: 'MaCN', type: sql.VarChar(4), value: maCN },
          { name: 'TrangThai', type: sql.NVarChar(20), value: trangThai },
          { name: 'FixtureOnly', type: sql.Bit, value: fixtureOnly ? 1 : 0 },
        ]
      ),
      execQuery(mode, `
        SELECT CASE WHEN EXISTS (
          SELECT 1 FROM sys.indexes
          WHERE object_id = OBJECT_ID(N'dbo.LICH_HEN_PT')
            AND name = N'IX_LICH_HEN_PT_HoanThanh_NgayGioTap'
        ) THEN 1 ELSE 0 END AS HasI3;
      `),
    ]);

    res.json({
      ok: true,
      mode,
      database: statsRes.database,
      hasI3: i3Res.rows[0]?.HasI3 === 1,
      stats: statsRes.rows[0] || {},
      branches: branchesRes.rows,
      staff: staffRes.rows,
      appointments: appointmentsRes.rows,
    });
  } catch (err) {
    res.status(err.status || 500).json({ ok: false, error: { message: err.message } });
  }
});

// GET /api/pt/packages?mode=...&maHV=...&maCN=... — list PT packages for booking dropdown
router.get('/packages', async (req, res) => {
  const mode = req.query.mode || 'tuned';
  const maHV = (req.query.maHV || '').trim();
  const maCN = (req.query.maCN || '').trim();

  try {
    const r = await execQuery(
      mode,
      `
        SELECT TOP (30)
          gdm.MaGoiDaMua,
          hd.MaHV,
          hv.HoTen AS TenHV,
          gdm.MaGoi,
          gdv.TenGoi,
          gdv.SoBuoi AS SoBuoiGoc,
          gdm.SoBuoiConLai,
          gdm.MaCNApDung,
          gdm.NgayKichHoat,
          gdm.NgayHetHan,
          gdm.TrangThai,
          hd.MaHD,
          hd.NgayThanhToan
        FROM dbo.GOI_DA_MUA AS gdm
        JOIN dbo.GOI_DICH_VU AS gdv ON gdv.MaGoi = gdm.MaGoi
        JOIN dbo.HOA_DON AS hd ON hd.MaHD = gdm.MaHD
        JOIN dbo.HOI_VIEN AS hv ON hv.MaHV = hd.MaHV
        WHERE gdv.MaDV = 'PT'
          AND hd.TrangThai = N'Đã thanh toán'
          AND gdm.TrangThai IN (N'Chưa kích hoạt', N'Đang hiệu lực')
          AND gdm.SoBuoiConLai > 0
          AND (@MaHV = '' OR hd.MaHV LIKE @MaHV + '%' OR hv.HoTen LIKE N'%' + @MaHV + N'%')
          AND (@MaCN = '' OR gdm.MaCNApDung IS NULL OR gdm.MaCNApDung = @MaCN)
        ORDER BY
          CASE WHEN gdm.MaGoiDaMua LIKE 'GM89%' THEN 0 ELSE 1 END,
          gdm.MaGoiDaMua;
      `,
      [
        { name: 'MaHV', type: sql.NVarChar(50), value: maHV },
        { name: 'MaCN', type: sql.VarChar(4), value: maCN },
      ]
    );
    res.json({ ok: true, mode, database: r.database, elapsedMs: r.elapsedMs, rows: r.rows });
  } catch (err) {
    res.status(err.status || 500).json({ ok: false, error: { message: err.message } });
  }
});

// GET /api/pt/staff/:maNV/history?mode=... — LICH_SU_CONG_TAC timeline + pending PT appointments
router.get('/staff/:maNV/history', async (req, res) => {
  const mode = req.query.mode || 'tuned';
  const maNV = req.params.maNV.trim();

  try {
    const [empRes, histRes, pendingRes, mgrRes] = await Promise.all([
      execQuery(
        mode,
        `SELECT nv.MaNV, nv.HoTen, nv.SDT, nv.ChucVu, nv.LuongCoBan, nv.ChiNhanhHienTai, nv.TrangThaiLamViec, cn.TenCN
         FROM dbo.NHAN_VIEN AS nv
         LEFT JOIN dbo.CHI_NHANH AS cn ON cn.MaCN = nv.ChiNhanhHienTai
         WHERE nv.MaNV = @MaNV;`,
        [{ name: 'MaNV', type: sql.Char(7), value: maNV }]
      ),
      execQuery(
        mode,
        `SELECT ls.MaDot, ls.MaNV, ls.MaCN, cn.TenCN, ls.TuLuc, ls.DenLuc
         FROM dbo.LICH_SU_CONG_TAC AS ls
         JOIN dbo.CHI_NHANH AS cn ON cn.MaCN = ls.MaCN
         WHERE ls.MaNV = @MaNV
         ORDER BY ls.TuLuc DESC;`,
        [{ name: 'MaNV', type: sql.Char(7), value: maNV }]
      ),
      execQuery(
        mode,
        `SELECT lh.MaLichHen, lh.MaHV, hv.HoTen AS TenHV, lh.MaCN, lh.MaGoiDaMua, lh.NgayGioTap, lh.TrangThai
         FROM dbo.LICH_HEN_PT AS lh
         JOIN dbo.HOI_VIEN AS hv ON hv.MaHV = lh.MaHV
         WHERE lh.MaPT = @MaNV
           AND lh.TrangThai = N'Đã đặt'
         ORDER BY lh.NgayGioTap ASC;`,
        [{ name: 'MaNV', type: sql.Char(7), value: maNV }]
      ),
      execQuery(
        mode,
        `SELECT MaCN, TenCN FROM dbo.CHI_NHANH WHERE MaNVQuanLy = @MaNV;`,
        [{ name: 'MaNV', type: sql.Char(7), value: maNV }]
      ),
    ]);

    if (!empRes.rows.length) {
      return res.status(404).json({ ok: false, error: { message: 'Không tìm thấy nhân viên.' } });
    }

    res.json({
      ok: true,
      mode,
      database: empRes.database,
      employee: empRes.rows[0],
      history: histRes.rows,
      pendingAppointments: pendingRes.rows,
      managedBranches: mgrRes.rows,
    });
  } catch (err) {
    res.status(err.status || 500).json({ ok: false, error: { message: err.message } });
  }
});

// POST /api/pt/reset-fixture — Reset or cleanup isolated FL-09/FL-10/FL-14 fixtures on BOTH DBs
router.post('/reset-fixture', async (req, res) => {
  const { action = 'RESET', mode = 'tuned', both = true } = req.body || {};
  const targetModes = both ? ['baseline', 'tuned'] : [mode];
  const resetSql = buildPtFixtureSql(action);

  const succeeded = [];
  const failed = [];

  for (const m of targetModes) {
    try {
      const r = await execQuery(m, resetSql);
      succeeded.push(`${r.database} (${r.elapsedMs} ms)`);
    } catch (err) {
      failed.push(`${resolveDbName(m)}: ${err.message}`);
    }
  }

  if (succeeded.length === 0) {
    return res.status(500).json({
      ok: false,
      error: { message: `Không thể chạy ${action} fixture: ${failed.join(' | ')}` },
    });
  }

  const label = String(action).toUpperCase() === 'CLEANUP' ? 'dọn sạch' : 'reset';
  res.json({
    ok: true,
    action: String(action).toUpperCase(),
    message:
      `Đã ${label} fixture PT & QLNS (CN91/CN92, NV89001..05, HV89000001..02, GM89000001..06, LH89000001..05) trên ${succeeded.join(' & ')}.` +
      (failed.length ? ` (Bỏ qua DB chưa sẵn sàng: ${failed.join('; ')})` : ''),
  });
});

// ============================================================================
// 2. KB3.1 — ĐẶT LỊCH PT & CHỐNG DOUBLE-BOOKING (FL-02, FL-09)
// ============================================================================

// POST /api/pt/dat-lich -> dbo.usp_LichHenPT_DatLich
router.post('/dat-lich', async (req, res) => {
  try {
    const {
      mode = 'tuned',
      maHV,
      maPT,
      maCN,
      maGoiDaMua,
      ngayGioTap,
      thoiDiemDat = null,
      maLichHen = null,
    } = req.body || {};

    const result = await execProc(
      mode,
      'dbo.usp_LichHenPT_DatLich',
      [
        { name: 'MaHV', type: sql.Char(10), value: cleanStr(maHV) },
        { name: 'MaPT', type: sql.Char(7), value: cleanStr(maPT) },
        { name: 'MaCN', type: sql.Char(4), value: cleanStr(maCN) },
        { name: 'MaGoiDaMua', type: sql.Char(10), value: cleanStr(maGoiDaMua) },
        { name: 'NgayGioTap', type: sql.DateTime2(0), value: parseSqlDateTime(ngayGioTap) },
        { name: 'ThoiDiemDat', type: sql.DateTime2(0), value: parseSqlDateTime(thoiDiemDat) },
      ],
      [{ name: 'MaLichHen', type: sql.Char(10), value: cleanStr(maLichHen) }]
    );

    res.status(result.ok ? 200 : 400).json(result);
  } catch (err) {
    res.status(err.status || 500).json({ ok: false, error: { message: err.message } });
  }
});

// POST /api/pt/race-overbook — FL-09 concurrent double-booking demo (Case A / Case B / Case C)
//   caseType:
//     'A': 2 members (HV89000001/GM89000001 & HV89000002/GM89000003) race for SAME trainer (NV89001) -> 52023/2601
//     'B': 1 member (HV89000001) with 2 packages (GM89000001 & GM89000002) races for 2 trainers (NV89001 & NV89002) -> 52024/2601
//     'C': 2 concurrent direct INSERTs violating UX_LICH_HEN_PT_CaHLV -> SQL Server error #2601 (auto-cleans temp row)
router.post('/race-overbook', async (req, res) => {
  const {
    mode = 'tuned',
    caseType = 'A',
    ngayGioTap = null,
    thoiDiemDat = '2026-12-12T10:00:00',
  } = req.body || {};

  const type = String(caseType).toUpperCase();

  try {
    // Validate datetime inputs BEFORE running fixture reset so invalid inputs return 400 immediately
    const slotStr =
      ngayGioTap || (type === 'C' ? '2026-12-19T18:00:00' : type === 'B' ? '2026-12-18T19:00:00' : '2026-12-18T18:00:00');
    const slotDt = parseSqlDateTime(slotStr);
    const nowDt = type === 'C' ? null : parseSqlDateTime(thoiDiemDat);

    // Mỗi lần race bắt đầu từ fixture sạch để mã lỗi không phụ thuộc thao tác trước đó
    await execQuery(mode, buildPtFixtureSql('RESET'));

    if (type === 'C') {
      const id1 = 'LH89990001';
      const id2 = 'LH89990002';

      // Clean any leftover synthetic Case C rows first
      await execQuery(mode, `DELETE FROM dbo.LICH_HEN_PT WHERE MaLichHen IN ('${id1}', '${id2}');`);

      async function runDirectInsert(maLH, maHV, maGoi) {
        const { pool, database } = await getPool(mode);
        const request = pool.request();
        request.input('MaLH', sql.Char(10), maLH);
        request.input('MaHV', sql.Char(10), maHV);
        request.input('NgayGioTap', sql.DateTime2(0), slotDt);
        request.input('MaGoi', sql.Char(10), maGoi);
        const start = process.hrtime.bigint();
        try {
          await request.query(`
            SET ANSI_NULLS ON; SET ANSI_PADDING ON; SET ANSI_WARNINGS ON;
            SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET QUOTED_IDENTIFIER ON;
            SET NUMERIC_ROUNDABORT OFF;
            INSERT INTO dbo.LICH_HEN_PT (MaLichHen, MaHV, MaPT, MaCN, MaGoiDaMua, NgayGioTap, TrangThai)
            VALUES (@MaLH, @MaHV, 'NV89001', 'CN91', @MaGoi, @NgayGioTap, N'Đã đặt');
          `);
          const elapsedMs = Number((Number(process.hrtime.bigint() - start) / 1e6).toFixed(2));
          return {
            ok: true,
            mode,
            database,
            elapsedMs,
            rows: [{ MaLichHen: maLH, MaHV: maHV, MaPT: 'NV89001', MaCN: 'CN91', NgayGioTap: slotStr, TrangThai: 'Đã đặt' }],
          };
        } catch (err) {
          const elapsedMs = Number((Number(process.hrtime.bigint() - start) / 1e6).toFixed(2));
          const sqlErr = err.originalError?.info || err;
          return {
            ok: false,
            mode,
            database,
            elapsedMs,
            error: {
              number: sqlErr.number || err.number || null,
              message: sqlErr.message || err.message,
            },
          };
        }
      }

      const start = process.hrtime.bigint();
      const [sessionA, sessionB] = await Promise.all([
        runDirectInsert(id1, 'HV89000001', 'GM89000001'),
        runDirectInsert(id2, 'HV89000002', 'GM89000003'),
      ]);
      const totalElapsedMs = Number((Number(process.hrtime.bigint() - start) / 1e6).toFixed(2));

      // Clean synthetic direct-INSERT rows so package counts stay 100% consistent
      await execQuery(mode, `DELETE FROM dbo.LICH_HEN_PT WHERE MaLichHen IN ('${id1}', '${id2}');`);

      const successCount = [sessionA, sessionB].filter((r) => r.ok).length;
      const errNumbers = [sessionA, sessionB].filter((r) => !r.ok).map((r) => r.error?.number);
      const hasDeadlock = errNumbers.includes(1205);

      return res.json({
        ok: true,
        mode,
        caseType: 'C',
        slot: slotStr,
        totalElapsedMs,
        successCount,
        hasDeadlock,
        invariantPassed: successCount === 1 && !hasDeadlock && errNumbers.includes(2601),
        labelA: 'Phiên 1: INSERT trực tiếp (HV89000001 → NV89001)',
        labelB: 'Phiên 2: INSERT trực tiếp (HV89000002 → NV89001)',
        note: 'Đã tự dọn dòng thử nghiệm INSERT trực tiếp sau khi chứng minh lỗi #2601 từ UX_LICH_HEN_PT_CaHLV.',
        sessionA,
        sessionB,
      });
    }

    // Case A or Case B — call dbo.usp_LichHenPT_DatLich concurrently via Promise.all
    const reqA =
      type === 'B'
        ? { maHV: 'HV89000001', maPT: 'NV89001', maCN: 'CN91', maGoiDaMua: 'GM89000001' }
        : { maHV: 'HV89000001', maPT: 'NV89001', maCN: 'CN91', maGoiDaMua: 'GM89000001' };

    const reqB =
      type === 'B'
        ? { maHV: 'HV89000001', maPT: 'NV89002', maCN: 'CN91', maGoiDaMua: 'GM89000002' }
        : { maHV: 'HV89000002', maPT: 'NV89001', maCN: 'CN91', maGoiDaMua: 'GM89000003' };

    // Read package balances BEFORE race
    const beforeBal = await execQuery(
      mode,
      `SELECT MaGoiDaMua, SoBuoiConLai, TrangThai FROM dbo.GOI_DA_MUA WHERE MaGoiDaMua IN (@g1, @g2);`,
      [
        { name: 'g1', type: sql.Char(10), value: reqA.maGoiDaMua },
        { name: 'g2', type: sql.Char(10), value: reqB.maGoiDaMua },
      ]
    );

    const start = process.hrtime.bigint();
    const [sessionA, sessionB] = await Promise.all([
      execProc(
        mode,
        'dbo.usp_LichHenPT_DatLich',
        [
          { name: 'MaHV', type: sql.Char(10), value: reqA.maHV },
          { name: 'MaPT', type: sql.Char(7), value: reqA.maPT },
          { name: 'MaCN', type: sql.Char(4), value: reqA.maCN },
          { name: 'MaGoiDaMua', type: sql.Char(10), value: reqA.maGoiDaMua },
          { name: 'NgayGioTap', type: sql.DateTime2(0), value: slotDt },
          { name: 'ThoiDiemDat', type: sql.DateTime2(0), value: nowDt },
        ],
        [{ name: 'MaLichHen', type: sql.Char(10), value: null }]
      ),
      execProc(
        mode,
        'dbo.usp_LichHenPT_DatLich',
        [
          { name: 'MaHV', type: sql.Char(10), value: reqB.maHV },
          { name: 'MaPT', type: sql.Char(7), value: reqB.maPT },
          { name: 'MaCN', type: sql.Char(4), value: reqB.maCN },
          { name: 'MaGoiDaMua', type: sql.Char(10), value: reqB.maGoiDaMua },
          { name: 'NgayGioTap', type: sql.DateTime2(0), value: slotDt },
          { name: 'ThoiDiemDat', type: sql.DateTime2(0), value: nowDt },
        ],
        [{ name: 'MaLichHen', type: sql.Char(10), value: null }]
      ),
    ]);
    const totalElapsedMs = Number((Number(process.hrtime.bigint() - start) / 1e6).toFixed(2));

    // Read package balances AFTER race
    const afterBal = await execQuery(
      mode,
      `SELECT MaGoiDaMua, SoBuoiConLai, TrangThai FROM dbo.GOI_DA_MUA WHERE MaGoiDaMua IN (@g1, @g2);`,
      [
        { name: 'g1', type: sql.Char(10), value: reqA.maGoiDaMua },
        { name: 'g2', type: sql.Char(10), value: reqB.maGoiDaMua },
      ]
    );

    const successCount = [sessionA, sessionB].filter((r) => r.ok).length;
    const errNumbers = [sessionA, sessionB].filter((r) => !r.ok).map((r) => r.error?.number);
    const hasDeadlock = errNumbers.includes(1205);
    const expectedCode = type === 'B' ? 52024 : 52023;
    const labelA = `${reqA.maHV} (${reqA.maGoiDaMua}) → ${reqA.maPT} @ ${reqA.maCN}`;
    const labelB = `${reqB.maHV} (${reqB.maGoiDaMua}) → ${reqB.maPT} @ ${reqB.maCN}`;

    res.json({
      ok: true,
      mode,
      caseType: type,
      slot: slotStr,
      expectedErrorCode: expectedCode,
      totalElapsedMs,
      successCount,
      hasDeadlock,
      invariantPassed: successCount === 1 && !hasDeadlock && (errNumbers.includes(expectedCode) || errNumbers.includes(2601)),
      labelA,
      labelB,
      balancesBefore: beforeBal.rows,
      balancesAfter: afterBal.rows,
      sessionA,
      sessionB,
    });
  } catch (err) {
    res.status(err.status || 500).json({ ok: false, error: { message: err.message } });
  }
});

// ============================================================================
// 3. KB3.2 — HOÀN THÀNH / HỦY LỊCH PT & BIÊN HOÀN BUỔI 2H00 VS 1H59M59S
// ============================================================================

// POST /api/pt/chuyen-tt -> dbo.usp_LichHenPT_ChuyenTrangThai
router.post('/chuyen-tt', async (req, res) => {
  try {
    const {
      mode = 'tuned',
      maLichHen,
      trangThaiMoi,
      lyDoHuy = null,
      thoiDiemThucHien = null,
    } = req.body || {};

    const result = await execProc(mode, 'dbo.usp_LichHenPT_ChuyenTrangThai', [
      { name: 'MaLichHen', type: sql.Char(10), value: cleanStr(maLichHen) },
      { name: 'TrangThaiMoi', type: sql.NVarChar(20), value: cleanStr(trangThaiMoi) },
      { name: 'LyDoHuy', type: sql.VarChar(12), value: cleanStr(lyDoHuy) },
      { name: 'ThoiDiemThucHien', type: sql.DateTime2(0), value: parseSqlDateTime(thoiDiemThucHien) },
    ]);

    res.status(result.ok ? 200 : 400).json(result);
  } catch (err) {
    res.status(err.status || 500).json({ ok: false, error: { message: err.message } });
  }
});

// POST /api/pt/demo-cancel-boundary — Live 4-step demo of 2h00m00s vs 1h59m59s + duplicate cancel guard + PT cancel
router.post('/demo-cancel-boundary', async (req, res) => {
  const { mode = 'tuned' } = req.body || {};

  try {
    // Ensure clean fixture first on current mode so demo is 100% repeatable
    await execQuery(mode, buildPtFixtureSql('RESET'));

    const steps = [];

    // Step 1: Book slot 2026-12-20 18:00 on GM89000002 (10 -> 9), then cancel at EXACT 16:00:00 (2h00m00s)
    const book1 = await execProc(
      mode,
      'dbo.usp_LichHenPT_DatLich',
      [
        { name: 'MaHV', type: sql.Char(10), value: 'HV89000001' },
        { name: 'MaPT', type: sql.Char(7), value: 'NV89002' },
        { name: 'MaCN', type: sql.Char(4), value: 'CN91' },
        { name: 'MaGoiDaMua', type: sql.Char(10), value: 'GM89000002' },
        { name: 'NgayGioTap', type: sql.DateTime2(0), value: parseSqlDateTime('2026-12-20T18:00:00') },
        { name: 'ThoiDiemDat', type: sql.DateTime2(0), value: parseSqlDateTime('2026-12-12T10:00:00') },
      ],
      [{ name: 'MaLichHen', type: sql.Char(10), value: 'LH89000021' }]
    );

    const cancel2h = await execProc(mode, 'dbo.usp_LichHenPT_ChuyenTrangThai', [
      { name: 'MaLichHen', type: sql.Char(10), value: 'LH89000021' },
      { name: 'TrangThaiMoi', type: sql.NVarChar(20), value: 'Hủy' },
      { name: 'LyDoHuy', type: sql.VarChar(12), value: 'HOI_VIEN' },
      { name: 'ThoiDiemThucHien', type: sql.DateTime2(0), value: parseSqlDateTime('2026-12-20T16:00:00') },
    ]);

    steps.push({
      id: 'B3',
      title: '1. Hội viên hủy ĐÚNG mốc 2h00m00s (16:00:00 cho ca 18:00:00)',
      expected: 'HOÀN 1 buổi (GM89000002: 9 → 10), giữ nguyên NgayKichHoat / NgayHetHan',
      bookMs: book1.elapsedMs,
      result: cancel2h,
      passed: book1.ok && cancel2h.ok && Boolean(cancel2h.rows?.[0]?.DaHoanBuoi) === true && Number(cancel2h.rows?.[0]?.SoBuoiConLai) === 10,
    });

    // Step 2: Retry cancel on same appointment -> must reject with #52037 (no double refund)
    const cancelDup = await execProc(mode, 'dbo.usp_LichHenPT_ChuyenTrangThai', [
      { name: 'MaLichHen', type: sql.Char(10), value: 'LH89000021' },
      { name: 'TrangThaiMoi', type: sql.NVarChar(20), value: 'Hủy' },
      { name: 'LyDoHuy', type: sql.VarChar(12), value: 'HOI_VIEN' },
      { name: 'ThoiDiemThucHien', type: sql.DateTime2(0), value: parseSqlDateTime('2026-12-20T16:00:00') },
    ]);

    steps.push({
      id: 'B4',
      title: '2. Bấm hủy lặp lại đúng lịch LH89000021 đã hủy',
      expected: 'Chặn lỗi #52037 — KHÔNG hoàn buổi lần 2 (GM89000002 giữ nguyên 10 buổi)',
      result: cancelDup,
      passed: !cancelDup.ok && cancelDup.error?.number === 52037,
    });

    // Step 3: Re-book the SAME freed slot (proving filtered unique index allows rebooking canceled slot)
    //         then cancel at 16:00:01 (1h59m59s before 18:00:00) -> NO refund!
    const book2 = await execProc(
      mode,
      'dbo.usp_LichHenPT_DatLich',
      [
        { name: 'MaHV', type: sql.Char(10), value: 'HV89000001' },
        { name: 'MaPT', type: sql.Char(7), value: 'NV89002' },
        { name: 'MaCN', type: sql.Char(4), value: 'CN91' },
        { name: 'MaGoiDaMua', type: sql.Char(10), value: 'GM89000002' },
        { name: 'NgayGioTap', type: sql.DateTime2(0), value: parseSqlDateTime('2026-12-20T18:00:00') },
        { name: 'ThoiDiemDat', type: sql.DateTime2(0), value: parseSqlDateTime('2026-12-20T16:00:00') },
      ],
      [{ name: 'MaLichHen', type: sql.Char(10), value: 'LH89000024' }]
    );

    const cancel1h59 = await execProc(mode, 'dbo.usp_LichHenPT_ChuyenTrangThai', [
      { name: 'MaLichHen', type: sql.Char(10), value: 'LH89000024' },
      { name: 'TrangThaiMoi', type: sql.NVarChar(20), value: 'Hủy' },
      { name: 'LyDoHuy', type: sql.VarChar(12), value: 'HOI_VIEN' },
      { name: 'ThoiDiemThucHien', type: sql.DateTime2(0), value: parseSqlDateTime('2026-12-20T16:00:01') },
    ]);

    steps.push({
      id: 'B5',
      title: '3. Đặt lại ca vừa hủy & Hội viên hủy lúc 1h59m59s (16:00:01)',
      expected: 'Hủy thành công nhưng KHÔNG hoàn buổi (DaHoanBuoi = false, GM89000002: 10 → 9)',
      bookMs: book2.elapsedMs,
      result: cancel1h59,
      passed: book2.ok && cancel1h59.ok && Boolean(cancel1h59.rows?.[0]?.DaHoanBuoi) === false && Number(cancel1h59.rows?.[0]?.SoBuoiConLai) === 9,
    });

    // Step 4: Re-book again, PT cancels at 17:30:00 (< 2h) -> STILL refunds 1 session!
    const book3 = await execProc(
      mode,
      'dbo.usp_LichHenPT_DatLich',
      [
        { name: 'MaHV', type: sql.Char(10), value: 'HV89000001' },
        { name: 'MaPT', type: sql.Char(7), value: 'NV89002' },
        { name: 'MaCN', type: sql.Char(4), value: 'CN91' },
        { name: 'MaGoiDaMua', type: sql.Char(10), value: 'GM89000002' },
        { name: 'NgayGioTap', type: sql.DateTime2(0), value: parseSqlDateTime('2026-12-20T18:00:00') },
        { name: 'ThoiDiemDat', type: sql.DateTime2(0), value: parseSqlDateTime('2026-12-20T16:30:00') },
      ],
      [{ name: 'MaLichHen', type: sql.Char(10), value: 'LH89000025' }]
    );

    const cancelPt = await execProc(mode, 'dbo.usp_LichHenPT_ChuyenTrangThai', [
      { name: 'MaLichHen', type: sql.Char(10), value: 'LH89000025' },
      { name: 'TrangThaiMoi', type: sql.NVarChar(20), value: 'Hủy' },
      { name: 'LyDoHuy', type: sql.VarChar(12), value: 'PT' },
      { name: 'ThoiDiemThucHien', type: sql.DateTime2(0), value: parseSqlDateTime('2026-12-20T17:30:00') },
    ]);

    steps.push({
      id: 'B6',
      title: '4. PT hủy sát giờ 30 phút (17:30:00 < 2h, LyDoHuy = PT)',
      expected: 'VẪN hoàn 1 buổi cho hội viên (DaHoanBuoi = true, GM89000002: 9 → 8 → 9)',
      bookMs: book3.elapsedMs,
      result: cancelPt,
      passed: book3.ok && cancelPt.ok && Boolean(cancelPt.rows?.[0]?.DaHoanBuoi) === true && Number(cancelPt.rows?.[0]?.SoBuoiConLai) === 9,
    });

    res.json({
      ok: true,
      mode,
      allPassed: steps.every((s) => s.passed),
      steps,
    });
  } catch (err) {
    res.status(err.status || 500).json({ ok: false, error: { message: err.message } });
  }
});

// ============================================================================
// 4. KB3.3* — CHUYỂN GIAO LỊCH HẸN PT CHO HLV KHÁC
// ============================================================================

// POST /api/pt/chuyen-giao -> dbo.usp_LichHenPT_ChuyenGiaoPT
router.post('/chuyen-giao', async (req, res) => {
  try {
    const { mode = 'tuned', maLichHen, maPTMoi } = req.body || {};

    const result = await execProc(mode, 'dbo.usp_LichHenPT_ChuyenGiaoPT', [
      { name: 'MaLichHen', type: sql.Char(10), value: cleanStr(maLichHen) },
      { name: 'MaPTMoi', type: sql.Char(7), value: cleanStr(maPTMoi) },
    ]);

    res.status(result.ok ? 200 : 400).json(result);
  } catch (err) {
    res.status(err.status || 500).json({ ok: false, error: { message: err.message } });
  }
});

// ============================================================================
// 5. KB4.1 — HOA HỒNG THÁNG PT & KB4.3* ĐỐI SOÁT + SO SÁNH BASELINE VS TUNED (I3)
// ============================================================================

function parsePeriod(rawNam, rawThang) {
  const nam = Number(rawNam ?? 2026);
  const thang = Number(rawThang ?? 11);
  if (!Number.isInteger(nam) || nam < -32768 || nam > 32767) {
    return { error: 'Năm phải là số nguyên hợp lệ (ví dụ: 2026).' };
  }
  if (!Number.isInteger(thang) || thang < 0 || thang > 255) {
    return { error: 'Tháng phải là số nguyên từ 1 đến 12.' };
  }
  return { nam, thang };
}

// GET /api/pt/hoa-hong?mode=...&nam=2026&thang=11&maPT=... -> dbo.usp_PT_TinhHoaHongThang
router.get('/hoa-hong', async (req, res) => {
  try {
    const mode = req.query.mode || 'tuned';
    const parsed = parsePeriod(req.query.nam, req.query.thang);
    if (parsed.error) {
      return res.status(400).json({
        ok: false,
        nam: req.query.nam,
        thang: req.query.thang,
        error: { number: 52070, message: parsed.error },
      });
    }
    const { nam, thang } = parsed;
    const maPT = cleanStr(req.query.maPT);

    const result = await execProc(mode, 'dbo.usp_PT_TinhHoaHongThang', [
      { name: 'Nam', type: sql.SmallInt, value: nam },
      { name: 'Thang', type: sql.TinyInt, value: thang },
      { name: 'MaPT', type: sql.Char(7), value: maPT },
    ]);

    if (!result.ok) {
      return res.status(400).json({ ...result, nam, thang });
    }

    const branchBreakdown = result.recordsets?.[0] || [];
    const monthlySummary = result.recordsets?.[1] || [];

    res.json({
      ...result,
      nam,
      thang,
      maPT,
      branchBreakdown,
      monthlySummary,
    });
  } catch (err) {
    res.status(err.status || 500).json({ ok: false, error: { message: err.message } });
  }
});

// GET /api/pt/doi-soat?mode=...&nam=2026&thang=11&maPT=... -> dbo.usp_PT_DoiSoatLichSuCongTac
router.get('/doi-soat', async (req, res) => {
  try {
    const mode = req.query.mode || 'tuned';
    const parsed = parsePeriod(req.query.nam, req.query.thang);
    if (parsed.error) {
      return res.status(400).json({
        ok: false,
        nam: req.query.nam,
        thang: req.query.thang,
        error: { number: 52075, message: parsed.error },
      });
    }
    const { nam, thang } = parsed;
    const maPT = cleanStr(req.query.maPT);

    const result = await execProc(mode, 'dbo.usp_PT_DoiSoatLichSuCongTac', [
      { name: 'Nam', type: sql.SmallInt, value: nam },
      { name: 'Thang', type: sql.TinyInt, value: thang },
      { name: 'MaPT', type: sql.Char(7), value: maPT },
    ]);

    res.status(result.ok ? 200 : 400).json({
      ...result,
      nam,
      thang,
      maPT,
      mismatchCount: result.rows?.length || 0,
    });
  } catch (err) {
    res.status(err.status || 500).json({ ok: false, error: { message: err.message } });
  }
});

// POST /api/pt/compare-i3 — Side-by-side Baseline vs Tuned (I3: IX_LICH_HEN_PT_HoanThanh_NgayGioTap)
// Runs BOTH KB4.1 (usp_PT_TinhHoaHongThang) and KB4.3* (usp_PT_DoiSoatLichSuCongTac) on both DBs with live STATISTICS IO!
router.post('/compare-i3', async (req, res) => {
  try {
    const { nam = 2026, thang = 11, maPT = null } = req.body || {};
    const parsed = parsePeriod(nam, thang);
    if (parsed.error) {
      return res.status(400).json({ ok: false, error: { number: 52070, message: parsed.error } });
    }
    const { nam: namNum, thang: thangNum } = parsed;
    const maPTClean = cleanStr(maPT);

    const inputs = [
      { name: 'Nam', type: sql.SmallInt, value: namNum },
      { name: 'Thang', type: sql.TinyInt, value: thangNum },
      { name: 'MaPT', type: sql.Char(7), value: maPTClean },
    ];

    async function measureMode(mode) {
      try {
        const idxCheck = await execQuery(mode, `
          SELECT CASE WHEN EXISTS (
            SELECT 1 FROM sys.indexes
            WHERE object_id = OBJECT_ID(N'dbo.LICH_HEN_PT')
              AND name = N'IX_LICH_HEN_PT_HoanThanh_NgayGioTap'
          ) THEN 1 ELSE 0 END AS HasI3;
        `);

        const kb41 = await execWithStatsIo(
          mode,
          'EXEC dbo.usp_PT_TinhHoaHongThang @Nam = @Nam, @Thang = @Thang, @MaPT = @MaPT;',
          inputs
        );
        const kb43 = await execWithStatsIo(
          mode,
          'EXEC dbo.usp_PT_DoiSoatLichSuCongTac @Nam = @Nam, @Thang = @Thang, @MaPT = @MaPT;',
          inputs
        );

        return {
          ok: kb41.ok && kb43.ok,
          mode,
          database: resolveDbName(mode),
          hasI3: idxCheck.rows[0]?.HasI3 === 1,
          kb41: {
            ok: kb41.ok,
            elapsedMs: kb41.elapsedMs,
            lichHenPtReads: kb41.lichHenPtReads,
            totalLogicalReads: kb41.totalLogicalReads,
            tableReads: kb41.tableReads,
            branchRows: kb41.recordsets?.[0]?.length || 0,
            summaryRows: kb41.recordsets?.[1]?.length || 0,
            error: kb41.error,
          },
          kb43: {
            ok: kb43.ok,
            elapsedMs: kb43.elapsedMs,
            lichHenPtReads: kb43.lichHenPtReads,
            totalLogicalReads: kb43.totalLogicalReads,
            tableReads: kb43.tableReads,
            mismatchCount: kb43.rows?.length || 0,
            error: kb43.error,
          },
        };
      } catch (err) {
        return {
          ok: false,
          mode,
          database: resolveDbName(mode),
          error: { message: err.message },
        };
      }
    }

    const baseline = await measureMode('baseline');
    const tuned = await measureMode('tuned');

    function calcReductionPct(baseVal, tunedVal) {
      if (!baseVal || baseVal <= 0 || tunedVal == null) return null;
      return Number((((baseVal - tunedVal) / baseVal) * 100).toFixed(1));
    }

    res.json({
      ok: true,
      nam: namNum,
      thang: thangNum,
      maPT: maPTClean,
      baseline,
      tuned,
      summary: {
        kb41PtReadsReductionPct: calcReductionPct(baseline.kb41?.lichHenPtReads, tuned.kb41?.lichHenPtReads),
        kb41TotalReadsReductionPct: calcReductionPct(baseline.kb41?.totalLogicalReads, tuned.kb41?.totalLogicalReads),
        kb43PtReadsReductionPct: calcReductionPct(baseline.kb43?.lichHenPtReads, tuned.kb43?.lichHenPtReads),
        kb43TotalReadsReductionPct: calcReductionPct(baseline.kb43?.totalLogicalReads, tuned.kb43?.totalLogicalReads),
        kb43SavedMs:
          baseline.kb43?.ok && tuned.kb43?.ok
            ? Number((baseline.kb43.elapsedMs - tuned.kb43.elapsedMs).toFixed(2))
            : null,
      },
    });
  } catch (err) {
    res.status(err.status || 500).json({ ok: false, error: { message: err.message } });
  }
});

// ============================================================================
// 6. KB4.2 — ĐIỀU CHUYỂN CHI NHÁNH NHÂN SỰ
// ============================================================================

// POST /api/pt/dieu-chuyen -> dbo.usp_NhanVien_DieuChuyenChiNhanh
router.post('/dieu-chuyen', async (req, res) => {
  try {
    const {
      mode = 'tuned',
      maNV,
      maCNMoi,
      thoiDiemChuyen = null,
      maDotMoi = null,
    } = req.body || {};

    const isFixtureStaff = String(maNV || '').trim().toUpperCase().startsWith('NV89');
    if (!isFixtureStaff && ['CN91', 'CN92'].includes(String(maCNMoi || '').trim().toUpperCase())) {
      return res.status(400).json({
        ok: false,
        error: { message: 'Không điều chuyển nhân viên ngoài fixture vào chi nhánh fixture CN91/CN92.' },
      });
    }

    const result = await execProc(
      mode,
      'dbo.usp_NhanVien_DieuChuyenChiNhanh',
      [
        { name: 'MaNV', type: sql.Char(7), value: cleanStr(maNV) },
        { name: 'MaCNMoi', type: sql.Char(4), value: cleanStr(maCNMoi) },
        { name: 'ThoiDiemChuyen', type: sql.DateTime2(0), value: isFixtureStaff ? parseSqlDateTime(thoiDiemChuyen) : null },
      ],
      [{ name: 'MaDotMoi', type: sql.Char(8), value: cleanStr(maDotMoi) }]
    );

    res.status(result.ok ? 200 : 400).json(result);
  } catch (err) {
    res.status(err.status || 500).json({ ok: false, error: { message: err.message } });
  }
});

module.exports = router;
