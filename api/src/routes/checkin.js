const express = require('express');
const { sql, execProc, execQuery } = require('../db');

const router = express.Router();

// GET /api/checkin/overview?mode=baseline|tuned — live dashboard stats, branches, gates, and active open visits
router.get('/overview', async (req, res) => {
  const mode = req.query.mode || 'tuned';
  try {
    const [statsRes, branchesRes, gatesRes, openRes] = await Promise.all([
      execQuery(mode, `
        SELECT
          (SELECT COUNT(*) FROM dbo.HOI_VIEN) AS TotalMembers,
          (SELECT COUNT(*) FROM dbo.CHECK_IN WHERE ThoiGianRa IS NULL) AS OpenVisitsCount,
          (SELECT COUNT(*) FROM dbo.CHECK_IN) AS TotalCheckIns,
          (SELECT COUNT(*) FROM dbo.CHI_NHANH WHERE TrangThai = N'Đang hoạt động') AS ActiveBranches;
      `),
      execQuery(mode, `
        SELECT MaCN, TenCN, GioMoCua, GioDongCua, SucChua, TrangThai
        FROM dbo.CHI_NHANH
        ORDER BY MaCN;
      `),
      execQuery(mode, `
        SELECT c.MaCN, c.MaThietBi, c.MaDV, d.TenDV
        FROM dbo.CONG_QUET AS c
        JOIN dbo.DICH_VU AS d ON d.MaDV = c.MaDV
        ORDER BY c.MaCN, c.MaDV, c.MaThietBi;
      `),
      execQuery(mode, `
        SELECT TOP (30)
          ci.MaCheckIn,
          ci.MaHV,
          hv.HoTen,
          hv.HangHoiVien,
          ci.MaCN,
          cn.TenCN,
          ci.MaThietBi,
          cq.MaDV,
          ci.MaGoiDaMua,
          ci.ThoiGianVao
        FROM dbo.CHECK_IN AS ci
        JOIN dbo.HOI_VIEN AS hv ON hv.MaHV = ci.MaHV
        JOIN dbo.CHI_NHANH AS cn ON cn.MaCN = ci.MaCN
        JOIN dbo.CONG_QUET AS cq ON cq.MaCN = ci.MaCN AND cq.MaThietBi = ci.MaThietBi
        WHERE ci.ThoiGianRa IS NULL
        ORDER BY ci.ThoiGianVao DESC;
      `),
    ]);

    res.json({
      ok: true,
      mode,
      database: statsRes.database,
      stats: statsRes.rows[0] || {},
      branches: branchesRes.rows,
      gates: gatesRes.rows,
      openVisits: openRes.rows,
    });
  } catch (err) {
    res.status(500).json({ ok: false, error: { message: err.message } });
  }
});

// GET /api/checkin/members?mode=...&q=... — search real members by MaHV, HoTen, or SDT
router.get('/members', async (req, res) => {
  const mode = req.query.mode || 'tuned';
  const q = (req.query.q || '').trim();
  try {
    const r = await execQuery(
      mode,
      `
        SELECT TOP (12)
          MaHV, HoTen, SDT, HangHoiVien, DiemHienCo, TrangThai
        FROM dbo.HOI_VIEN
        WHERE @q = N''
           OR MaHV LIKE @q + '%'
           OR SDT LIKE @q + '%'
           OR HoTen LIKE N'%' + @q + N'%'
        ORDER BY
          CASE WHEN MaHV LIKE 'HV9999%' THEN 0 ELSE 1 END,
          MaHV;
      `,
      [{ name: 'q', type: sql.NVarChar(100), value: q }]
    );
    res.json({ ok: true, mode, database: r.database, elapsedMs: r.elapsedMs, rows: r.rows });
  } catch (err) {
    res.status(500).json({ ok: false, error: { message: err.message } });
  }
});

// GET /api/checkin/members/:maHV?mode=... — full member profile + packages + current open visit
router.get('/members/:maHV', async (req, res) => {
  const mode = req.query.mode || 'tuned';
  const maHV = req.params.maHV;
  try {
    const [profileRes, pkgRes, openRes] = await Promise.all([
      execQuery(
        mode,
        `SELECT MaHV, HoTen, SDT, Email, HangHoiVien, DiemHienCo, ChiTieu12Thang, TrangThai
         FROM dbo.HOI_VIEN WHERE MaHV = @MaHV;`,
        [{ name: 'MaHV', type: sql.Char(10), value: maHV }]
      ),
      execQuery(
        mode,
        `SELECT g.MaGoiDaMua, g.MaGoi, d.MaDV, d.TenGoi, g.MaCNApDung,
                g.NgayKichHoat, g.NgayHetHan, g.SoBuoiConLai, g.TrangThai
         FROM dbo.GOI_DA_MUA AS g
         JOIN dbo.HOA_DON AS h ON h.MaHD = g.MaHD
         JOIN dbo.GOI_DICH_VU AS d ON d.MaGoi = g.MaGoi
         WHERE h.MaHV = @MaHV AND h.TrangThai = N'Đã thanh toán'
         ORDER BY CASE g.TrangThai WHEN N'Đang hiệu lực' THEN 0 WHEN N'Chưa kích hoạt' THEN 1 ELSE 2 END, g.NgayHetHan ASC;`,
        [{ name: 'MaHV', type: sql.Char(10), value: maHV }]
      ),
      execProc(mode, 'dbo.usp_CheckIn_TraLuotMo', [
        { name: 'MaHV', type: sql.Char(10), value: maHV },
      ]),
    ]);

    if (!profileRes.rows.length) {
      return res.status(404).json({ ok: false, error: { message: 'Không tìm thấy hội viên.' } });
    }

    res.json({
      ok: true,
      mode,
      database: profileRes.database,
      member: profileRes.rows[0],
      packages: pkgRes.rows,
      openVisit: openRes.rows?.[0] || null,
      openLookupMs: openRes.elapsedMs,
    });
  } catch (err) {
    res.status(500).json({ ok: false, error: { message: err.message } });
  }
});

// POST /api/checkin/vao-cong — KB1: dbo.usp_CheckIn_VaoCong
router.post('/vao-cong', async (req, res) => {
  const { mode = 'tuned', maHV, maCN, maThietBi, thoiGianVao = null } = req.body || {};
  const result = await execProc(
    mode,
    'dbo.usp_CheckIn_VaoCong',
    [
      { name: 'MaHV', type: sql.Char(10), value: maHV },
      { name: 'MaCN', type: sql.Char(4), value: maCN },
      { name: 'MaThietBi', type: sql.Char(6), value: maThietBi },
      { name: 'ThoiGianVao', type: sql.DateTime2(0), value: thoiGianVao ? new Date(thoiGianVao) : null },
    ],
    [{ name: 'MaCheckIn', type: sql.Char(10), value: null }]
  );
  res.status(result.ok ? 200 : 400).json(result);
});

// GET /api/checkin/luot-mo/:maHV?mode=baseline|tuned — KB2a: dbo.usp_CheckIn_TraLuotMo
router.get('/luot-mo/:maHV', async (req, res) => {
  const mode = req.query.mode || 'tuned';
  const result = await execProc(mode, 'dbo.usp_CheckIn_TraLuotMo', [
    { name: 'MaHV', type: sql.Char(10), value: req.params.maHV },
  ]);
  res.status(result.ok ? 200 : 400).json(result);
});

// POST /api/checkin/check-out — KB2b: dbo.usp_CheckIn_CheckOut
router.post('/check-out', async (req, res) => {
  const { mode = 'tuned', maHV, maCheckIn = null, thoiGianRa = null } = req.body || {};
  const result = await execProc(mode, 'dbo.usp_CheckIn_CheckOut', [
    { name: 'MaHV', type: sql.Char(10), value: maHV },
    { name: 'MaCheckIn', type: sql.Char(10), value: maCheckIn || null },
    { name: 'ThoiGianRa', type: sql.DateTime2(0), value: thoiGianRa ? new Date(thoiGianRa) : null },
  ]);
  res.status(result.ok ? 200 : 400).json(result);
});

// POST /api/checkin/race-test — FL-08: fire 2 concurrent KB1 scans at 2 branches simultaneously
router.post('/race-test', async (req, res) => {
  const {
    mode = 'tuned',
    maHV = 'HV99990001',
    branchA = { maCN: 'CN01', maThietBi: 'TB0001' },
    branchB = { maCN: 'CN02', maThietBi: 'TB0005' },
    thoiGianVao = '2026-12-12T10:00:00',
  } = req.body || {};

  const dt = thoiGianVao ? new Date(thoiGianVao) : null;
  const start = process.hrtime.bigint();

  const [sessionA, sessionB] = await Promise.all([
    execProc(
      mode,
      'dbo.usp_CheckIn_VaoCong',
      [
        { name: 'MaHV', type: sql.Char(10), value: maHV },
        { name: 'MaCN', type: sql.Char(4), value: branchA.maCN },
        { name: 'MaThietBi', type: sql.Char(6), value: branchA.maThietBi },
        { name: 'ThoiGianVao', type: sql.DateTime2(0), value: dt },
      ],
      [{ name: 'MaCheckIn', type: sql.Char(10), value: null }]
    ),
    execProc(
      mode,
      'dbo.usp_CheckIn_VaoCong',
      [
        { name: 'MaHV', type: sql.Char(10), value: maHV },
        { name: 'MaCN', type: sql.Char(4), value: branchB.maCN },
        { name: 'MaThietBi', type: sql.Char(6), value: branchB.maThietBi },
        { name: 'ThoiGianVao', type: sql.DateTime2(0), value: dt },
      ],
      [{ name: 'MaCheckIn', type: sql.Char(10), value: null }]
    ),
  ]);

  const totalElapsedMs = Number((Number(process.hrtime.bigint() - start) / 1e6).toFixed(2));
  const successCount = [sessionA, sessionB].filter((r) => r.ok).length;

  res.json({
    ok: true,
    mode,
    totalElapsedMs,
    invariantPassed: successCount <= 1,
    successCount,
    sessionA,
    sessionB,
  });
});

// POST /api/checkin/compare-kb1 — compare KB1 + KB2 round-trip latency on Baseline vs Tuned
router.post('/compare-kb1', async (req, res) => {
  const { maHV, maCN = 'CN01', maThietBi = 'TB0001', thoiGianVao = '2026-12-12T10:00:00' } = req.body || {};

  async function runOne(mode) {
    const dt = new Date(thoiGianVao);
    const outDt = new Date(dt.getTime() + 60 * 60 * 1000);
    const checkIn = await execProc(
      mode,
      'dbo.usp_CheckIn_VaoCong',
      [
        { name: 'MaHV', type: sql.Char(10), value: maHV },
        { name: 'MaCN', type: sql.Char(4), value: maCN },
        { name: 'MaThietBi', type: sql.Char(6), value: maThietBi },
        { name: 'ThoiGianVao', type: sql.DateTime2(0), value: dt },
      ],
      [{ name: 'MaCheckIn', type: sql.Char(10), value: null }]
    );
    let checkOut = null;
    if (checkIn.ok && checkIn.output?.MaCheckIn) {
      checkOut = await execProc(mode, 'dbo.usp_CheckIn_CheckOut', [
        { name: 'MaHV', type: sql.Char(10), value: maHV },
        { name: 'MaCheckIn', type: sql.Char(10), value: checkIn.output.MaCheckIn },
        { name: 'ThoiGianRa', type: sql.DateTime2(0), value: outDt },
      ]);
      await execQuery(mode, 'DELETE FROM dbo.CHECK_IN WHERE MaCheckIn = @ci;', [
        { name: 'ci', type: sql.Char(10), value: checkIn.output.MaCheckIn },
      ]);
    }
    return { checkIn, checkOut };
  }

  try {
    const baseline = await runOne('baseline');
    const tuned = await runOne('tuned');
    res.json({ ok: true, baseline, tuned });
  } catch (err) {
    res.status(500).json({ ok: false, error: { message: err.message } });
  }
});

module.exports = router;
