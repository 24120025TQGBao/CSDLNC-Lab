const express = require('express');
const { sql, execProc, execQuery } = require('../db');

const router = express.Router();

/**
 * Parse a wall-clock datetime string (e.g. '2026-12-12T10:00:00' or '2026-12-12 10:00:00')
 * into a UTC Date with the exact same digits so mssql/tedious (useUTC: true) writes the
 * exact wall-clock DATETIME2(0) regardless of host OS timezone (e.g. UTC+7).
 */
function parseSqlDateTime(val) {
  if (val === null || val === undefined) return null;
  if (val instanceof Date) {
    if (Number.isNaN(val.getTime())) {
      throw Object.assign(new Error('Thời điểm không hợp lệ.'), { status: 400 });
    }
    return val;
  }
  const s = String(val).trim();
  if (!s) return null;
  const m = s.match(/^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2})(?::(\d{2}))?(?:\.\d{1,3})?Z?$/);
  if (m) {
    const [, y, mo, d, h, mi, sec = '00'] = m;
    const dt = new Date(Date.UTC(+y, +mo - 1, +d, +h, +mi, +sec));
    if (dt.toISOString().slice(0, 19) === `${y}-${mo}-${d}T${h}:${mi}:${sec}`) return dt;
  }
  throw Object.assign(new Error(`Thời điểm không hợp lệ: "${s}" (cần dạng YYYY-MM-DDTHH:mm:ss).`), { status: 400 });
}

function normalizeMode(val) {
  return val === 'baseline' ? 'baseline' : 'tuned';
}

// GET /api/checkin/overview?mode=baseline|tuned&maCN=... — live stats, branches, gates, and open visits
router.get('/overview', async (req, res) => {
  const mode = req.query.mode || 'tuned';
  const maCN = (req.query.maCN || '').trim();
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
      execQuery(
        mode,
        `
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
          AND (@MaCN = '' OR ci.MaCN = @MaCN)
        ORDER BY ci.ThoiGianVao DESC;
        `,
        [{ name: 'MaCN', type: sql.VarChar(4), value: maCN }]
      ),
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

// GET /api/checkin/members?mode=...&q=... — autocomplete lookup by MaHV, HoTen, or SDT
router.get('/members', async (req, res) => {
  const mode = req.query.mode || 'tuned';
  const q = (req.query.q || '').trim();
  try {
    const r = await execQuery(
      mode,
      `
        SELECT TOP (10)
          h.MaHV, h.HoTen, h.SDT, h.HangHoiVien, h.DiemHienCo, h.TrangThai,
          CASE WHEN EXISTS (SELECT 1 FROM dbo.CHECK_IN c WHERE c.MaHV = h.MaHV AND c.ThoiGianRa IS NULL) THEN 1 ELSE 0 END AS IsInside
        FROM dbo.HOI_VIEN AS h
        WHERE @q = N''
           OR h.MaHV LIKE @q + '%'
           OR h.SDT LIKE @q + '%'
           OR h.HoTen LIKE N'%' + @q + N'%'
        ORDER BY
          CASE WHEN h.MaHV LIKE 'HV9999%' THEN 0 ELSE 1 END,
          h.MaHV;
      `,
      [{ name: 'q', type: sql.NVarChar(100), value: q }]
    );
    res.json({ ok: true, mode, database: r.database, elapsedMs: r.elapsedMs, rows: r.rows });
  } catch (err) {
    res.status(500).json({ ok: false, error: { message: err.message } });
  }
});

// GET /api/checkin/members/:maHV?mode=... — member card + active packages + open visit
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

// POST /api/checkin/scan — Unified turnstile scan flow!
//   intent: 'auto' (KB2a -> if inside then KB2b Check-out, else KB1 Check-in)
//         | 'in'   (always KB1 usp_CheckIn_VaoCong — lets you demo duplicate block 53007)
//         | 'out'  (always KB2b usp_CheckIn_CheckOut)
router.post('/scan', async (req, res) => {
  const {
    mode = 'tuned',
    identifier = '',
    maCN = 'CN01',
    maThietBi = 'TB0001',
    intent = 'auto',
    scanTime = '2026-12-12T10:00:00',
  } = req.body || {};

  const raw = String(identifier).trim();
  if (!raw) {
    return res.status(400).json({ ok: false, error: { message: 'Vui lòng nhập Mã hội viên hoặc SĐT.' } });
  }

  try {
    // Resolve phone number -> MaHV if user typed a phone number instead of HVxxxxxxxx
    let maHV = raw;
    if (!raw.toUpperCase().startsWith('HV')) {
      const lookup = await execQuery(
        mode,
        `SELECT TOP (1) MaHV FROM dbo.HOI_VIEN WHERE SDT = @q ORDER BY MaHV;`,
        [{ name: 'q', type: sql.VarChar(12), value: raw }]
      );
      if (lookup.rows?.[0]?.MaHV) {
        maHV = lookup.rows[0].MaHV.trim();
      }
    }

    // Fetch member name/tier for nice kiosk display (non-blocking if missing -> SP throws 53001)
    const memberRes = await execQuery(
      mode,
      `SELECT MaHV, HoTen, HangHoiVien, DiemHienCo, TrangThai FROM dbo.HOI_VIEN WHERE MaHV = @MaHV;`,
      [{ name: 'MaHV', type: sql.Char(10), value: maHV }]
    );
    const member = memberRes.rows?.[0] || null;

    const dt = parseSqlDateTime(scanTime);
    let decidedAction = intent;
    let openLookup = null;

    if (intent === 'auto') {
      openLookup = await execProc(mode, 'dbo.usp_CheckIn_TraLuotMo', [
        { name: 'MaHV', type: sql.Char(10), value: maHV },
      ]);
      decidedAction = openLookup.ok && openLookup.rows?.length > 0 ? 'out' : 'in';
    }

    let actionResult;
    if (decidedAction === 'out') {
      const openVisit = openLookup?.rows?.[0];
      // Ensure checkout time >= ThoiGianVao if auto-checkout runs on the same snapshot time
      let outDt = dt;
      const openInDt = openVisit?.ThoiGianVao ? parseSqlDateTime(openVisit.ThoiGianVao) : null;
      if (openInDt && outDt && outDt < openInDt) {
        outDt = new Date(openInDt.getTime() + 60 * 60 * 1000);
      }
      actionResult = await execProc(mode, 'dbo.usp_CheckIn_CheckOut', [
        { name: 'MaHV', type: sql.Char(10), value: maHV },
        { name: 'MaCheckIn', type: sql.Char(10), value: openVisit?.MaCheckIn || null },
        { name: 'ThoiGianRa', type: sql.DateTime2(0), value: outDt },
      ]);
    } else {
      actionResult = await execProc(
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
    }

    res.status(actionResult.ok ? 200 : 400).json({
      ...actionResult,
      action: decidedAction, // 'in' or 'out'
      maHV,
      member,
      lookupMs: openLookup?.elapsedMs ?? null,
    });
  } catch (err) {
    res.status(err.status || 500).json({ ok: false, error: { message: err.message } });
  }
});

// Direct SP endpoints preserved for teammate/testing compatibility
router.post('/vao-cong', async (req, res) => {
  try {
    const { mode: rawMode = 'tuned', maHV, maCN, maThietBi, thoiGianVao = null } = req.body || {};
    const mode = normalizeMode(rawMode);
    const dt = parseSqlDateTime(thoiGianVao);
    const result = await execProc(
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
    res.status(result.ok ? 200 : 400).json(result);
  } catch (err) {
    res.status(err.status || 500).json({ ok: false, error: { message: err.message } });
  }
});

router.get('/luot-mo/:maHV', async (req, res) => {
  try {
    const mode = normalizeMode(req.query.mode);
    const result = await execProc(mode, 'dbo.usp_CheckIn_TraLuotMo', [
      { name: 'MaHV', type: sql.Char(10), value: req.params.maHV },
    ]);
    res.status(result.ok ? 200 : 400).json(result);
  } catch (err) {
    res.status(err.status || 500).json({ ok: false, error: { message: err.message } });
  }
});

router.post('/check-out', async (req, res) => {
  try {
    const { mode: rawMode = 'tuned', maHV, maCheckIn = null, thoiGianRa = null } = req.body || {};
    const mode = normalizeMode(rawMode);
    const dt = parseSqlDateTime(thoiGianRa);
    const result = await execProc(mode, 'dbo.usp_CheckIn_CheckOut', [
      { name: 'MaHV', type: sql.Char(10), value: maHV },
      { name: 'MaCheckIn', type: sql.Char(10), value: maCheckIn || null },
      { name: 'ThoiGianRa', type: sql.DateTime2(0), value: dt },
    ]);
    res.status(result.ok ? 200 : 400).json(result);
  } catch (err) {
    res.status(err.status || 500).json({ ok: false, error: { message: err.message } });
  }
});

// POST /api/checkin/race-test — FL-08 concurrent cross-branch scan test
router.post('/race-test', async (req, res) => {
  try {
    const {
      mode: rawMode = 'tuned',
      maHV = 'HV99990001',
      branchA = { maCN: 'CN01', maThietBi: 'TB0001' },
      branchB = { maCN: 'CN02', maThietBi: 'TB0001' },
      thoiGianVao = '2026-12-12T10:00:00',
    } = req.body || {};
    const mode = normalizeMode(rawMode);
    const dt = parseSqlDateTime(thoiGianVao);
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
    const sessions = [sessionA, sessionB];
    const successCount = sessions.filter((r) => r.ok).length;
    const dupBlockedCount = sessions.filter(
      (r) => !r.ok && [53007, 2601, 2627].includes(r.error?.number)
    ).length;

    res.json({
      ok: true,
      mode,
      totalElapsedMs,
      invariantPassed: successCount === 1 && dupBlockedCount === 1,
      successCount,
      dupBlockedCount,
      sessionA,
      sessionB,
    });
  } catch (err) {
    res.status(err.status || 500).json({ ok: false, error: { message: err.message } });
  }
});

// POST /api/checkin/compare-kb1 — clean Baseline vs Tuned KB1 benchmark
// Auto-picks a valid member without an open visit if maHV is omitted, runs warm check-in + cleanup.
router.post('/compare-kb1', async (req, res) => {
  let { maHV = '', maCN = 'CN01', maThietBi = 'TB0001', thoiGianVao = '2026-12-12T10:00:00' } = req.body || {};

  try {
    const dt = parseSqlDateTime(thoiGianVao);
    if (!maHV.trim()) {
      const pickSql = `
        SELECT TOP (20) h.MaHV
        FROM dbo.HOA_DON AS h
        JOIN dbo.HOI_VIEN AS v ON v.MaHV = h.MaHV
        JOIN dbo.GOI_DA_MUA AS g ON g.MaHD = h.MaHD
        JOIN dbo.GOI_DICH_VU AS d ON d.MaGoi = g.MaGoi
        WHERE v.TrangThai = N'Đang hoạt động'
          AND h.MaHV NOT LIKE 'HV9999%'
          AND h.TrangThai = N'Đã thanh toán'
          AND d.MaDV = 'GYM'
          AND g.TrangThai = N'Đang hiệu lực'
          AND g.NgayHetHan > @CheckAt
          AND NOT EXISTS (SELECT 1 FROM dbo.CHECK_IN c WHERE c.MaHV = h.MaHV AND c.ThoiGianRa IS NULL)
        ORDER BY h.MaHV DESC;
      `;
      const [pickTuned, pickBaseline] = await Promise.all([
        execQuery('tuned', pickSql, [{ name: 'CheckAt', type: sql.DateTime2(0), value: dt }]),
        execQuery('baseline', pickSql, [{ name: 'CheckAt', type: sql.DateTime2(0), value: dt }]),
      ]);
      const baseSet = new Set((pickBaseline.rows || []).map((r) => r.MaHV.trim()));
      const common = (pickTuned.rows || []).find((r) => baseSet.has(r.MaHV.trim()));
      maHV = common?.MaHV?.trim() || pickTuned.rows?.[0]?.MaHV?.trim() || 'HV99990001';
    }

    async function runOne(mode) {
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

    const baseline = await runOne('baseline');
    const tuned = await runOne('tuned');
    const savedMs =
      baseline.checkIn?.ok && tuned.checkIn?.ok
        ? Number((baseline.checkIn.elapsedMs - tuned.checkIn.elapsedMs).toFixed(2))
        : null;

    res.json({ ok: true, maHV, baseline, tuned, savedMs });
  } catch (err) {
    res.status(err.status || 500).json({ ok: false, error: { message: err.message } });
  }
});

module.exports = router;
