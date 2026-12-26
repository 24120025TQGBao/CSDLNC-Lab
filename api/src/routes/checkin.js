const express = require('express');
const { sql, execProc, execQuery } = require('../db');

const router = express.Router();

// GET /api/checkin/fixtures?mode=baseline|tuned — sample gates + open visits for quick demo autofill
router.get('/fixtures', async (req, res) => {
  const mode = req.query.mode || 'baseline';
  try {
    const gatesRes = await execQuery(mode, `
      SELECT MaCN, MaThietBi, MaDV
      FROM dbo.CONG_QUET
      WHERE MaCN IN ('CN01', 'CN02')
      ORDER BY MaCN, MaDV, MaThietBi;
    `);
    const openRes = await execQuery(mode, `
      SELECT TOP (5) MaCheckIn, MaHV, MaCN, MaThietBi, ThoiGianVao
      FROM dbo.CHECK_IN
      WHERE ThoiGianRa IS NULL
      ORDER BY MaHV;
    `);
    res.json({
      ok: true,
      mode,
      database: gatesRes.database,
      gates: gatesRes.rows,
      openVisits: openRes.rows,
    });
  } catch (err) {
    res.status(500).json({ ok: false, error: err.message });
  }
});

// POST /api/checkin/vao-cong — KB1: dbo.usp_CheckIn_VaoCong
router.post('/vao-cong', async (req, res) => {
  const { mode = 'baseline', maHV, maCN, maThietBi, thoiGianVao = null } = req.body || {};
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
  const mode = req.query.mode || 'baseline';
  const result = await execProc(mode, 'dbo.usp_CheckIn_TraLuotMo', [
    { name: 'MaHV', type: sql.Char(10), value: req.params.maHV },
  ]);
  res.status(result.ok ? 200 : 400).json(result);
});

// POST /api/checkin/check-out — KB2b: dbo.usp_CheckIn_CheckOut
router.post('/check-out', async (req, res) => {
  const { mode = 'baseline', maHV, maCheckIn = null, thoiGianRa = null } = req.body || {};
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
    mode = 'baseline',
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
// Runs on a temporary synthetic check-in and cleans up so demo data stays reusable
router.post('/compare-kb1', async (req, res) => {
  const { maHV = 'HV99990001', maCN = 'CN01', maThietBi = 'TB0001', thoiGianVao = '2026-12-12T10:00:00' } = req.body || {};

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
      // Clean up the temporary probe row so repeat comparisons work cleanly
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
    res.status(500).json({ ok: false, error: err.message });
  }
});

module.exports = router;
