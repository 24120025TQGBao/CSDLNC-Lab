const express = require('express');
const { sql, execProc, execQuery } = require('../db');

const router = express.Router();

function parseMode(raw) {
  return String(raw || '').toLowerCase() === 'baseline' ? 'baseline' : 'tuned';
}

function cleanStr(v) {
  if (v === null || v === undefined) return '';
  return String(v).trim();
}

function parseDateOnly(v) {
  const s = cleanStr(v);
  if (!s) return { valid: true, value: null };
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(s);
  if (!m) return { valid: false, value: null };
  const y = Number(m[1]);
  const mo = Number(m[2]);
  const d = Number(m[3]);
  const dt = new Date(Date.UTC(y, mo - 1, d));
  if (
    dt.getUTCFullYear() !== y ||
    dt.getUTCMonth() !== mo - 1 ||
    dt.getUTCDate() !== d
  ) {
    return { valid: false, value: null };
  }
  return { valid: true, value: dt };
}

function parseTimeOnly(v) {
  const s = cleanStr(v);
  if (!s) return { valid: true, value: null };
  const m = /^(\d{1,2}):(\d{2})(?::(\d{2}))?$/.exec(s);
  if (!m) return { valid: false, value: null };
  const h = Number(m[1]);
  const mi = Number(m[2]);
  const sec = Number(m[3] || 0);
  if (h < 0 || h > 23 || mi < 0 || mi > 59 || sec < 0 || sec > 59) {
    return { valid: false, value: null };
  }
  return { valid: true, value: new Date(Date.UTC(1970, 0, 1, h, mi, sec)) };
}

function formatDateValue(v) {
  if (!v) return null;
  if (v instanceof Date) return v.toISOString().slice(0, 10);
  return String(v).slice(0, 10);
}

function formatDateTimeValue(v) {
  if (!v) return null;
  if (v instanceof Date) return v.toISOString().replace('T', ' ').slice(0, 19);
  return String(v).replace('T', ' ').slice(0, 19);
}

function formatTimeValue(v) {
  if (!v) return '';
  if (v instanceof Date) return v.toISOString().slice(11, 16);
  const s = String(v);
  const m = /(\d{2}:\d{2})/.exec(s);
  return m ? m[1] : s.slice(0, 5);
}

function computeSpeedStats(slowMs, fastMs) {
  if (typeof slowMs !== 'number' || typeof fastMs !== 'number') return null;
  const savedMs = Number((slowMs - fastMs).toFixed(2));
  const speedup = fastMs > 0 ? Number((slowMs / fastMs).toFixed(1)) : null;
  const percentFaster = slowMs > 0 ? Number((((slowMs - fastMs) / slowMs) * 100).toFixed(1)) : null;
  return { savedMs, speedup, percentFaster };
}

function normalizeLapDayRows(rows = []) {
  return rows.map((r) => ({
    MaCN: cleanStr(r.MaCN),
    TenCN: r.TenCN,
    NgayBaoCao: formatDateValue(r.NgayBaoCao),
    Gio: Number(r.Gio),
    MocThoiGian: formatDateTimeValue(r.MocThoiGian),
    SoHoiVienHienDien: Number(r.SoHoiVienHienDien || 0),
    SucChuaToiDa: Number(r.SucChuaToiDa || 0),
    TyLeLapDayPhanTram: Number(r.TyLeLapDayPhanTram || 0),
  }));
}

function compareLapDayParity(baseRows = [], tunedRows = []) {
  const byHour = (rows) => new Map(rows.map((r) => [r.Gio, r]));
  const baseMap = byHour(baseRows);
  const tunedMap = byHour(tunedRows);
  const hours = new Set([...baseMap.keys(), ...tunedMap.keys()]);
  let mismatchCount = 0;

  for (const h of hours) {
    const a = baseMap.get(h);
    const b = tunedMap.get(h);
    if (
      !a ||
      !b ||
      a.SoHoiVienHienDien !== b.SoHoiVienHienDien ||
      a.SucChuaToiDa !== b.SucChuaToiDa ||
      Math.abs(a.TyLeLapDayPhanTram - b.TyLeLapDayPhanTram) > 0.01
    ) {
      mismatchCount += 1;
    }
  }

  return {
    baselineCount: baseRows.length,
    tunedCount: tunedRows.length,
    mismatchCount,
    parityOk: mismatchCount === 0 && baseRows.length === tunedRows.length,
  };
}

function normalizeRevenueRows(rows = [], isSingleBranch = false) {
  return rows.map((r) => {
    const base = {
      MaCN: cleanStr(r.MaCN),
      TenCN: r.TenCN,
      TongDoanhThu: Number(r.TongDoanhThu || 0),
    };
    if (isSingleBranch) {
      return {
        Ngay: formatDateValue(r.Ngay),
        ...base,
        SoHoaDon: Number(r.SoHoaDon || 0),
        DoanhThuGoi: Number(r.DoanhThuGoi || 0),
        DoanhThuSP: Number(r.DoanhThuSP || 0),
      };
    }
    return {
      ...base,
      TongSoHoaDon: Number(r.TongSoHoaDon || 0),
      TongDoanhThuGoi: Number(r.TongDoanhThuGoi || 0),
      TongDoanhThuSP: Number(r.TongDoanhThuSP || 0),
    };
  });
}

function summarizeRevenueRows(rows = [], isSingleBranch = false) {
  return rows.reduce(
    (acc, r) => {
      acc.soHoaDon += Number(isSingleBranch ? r.SoHoaDon : r.TongSoHoaDon) || 0;
      acc.doanhThuGoi += Number(isSingleBranch ? r.DoanhThuGoi : r.TongDoanhThuGoi) || 0;
      acc.doanhThuSP += Number(isSingleBranch ? r.DoanhThuSP : r.TongDoanhThuSP) || 0;
      acc.tongDoanhThu += Number(r.TongDoanhThu) || 0;
      return acc;
    },
    { soHoaDon: 0, doanhThuGoi: 0, doanhThuSP: 0, tongDoanhThu: 0 }
  );
}

function compareRevenueParity(summaryRows = [], sourceRows = [], isSingleBranch = false) {
  const keyOf = (r) => (isSingleBranch ? `${r.Ngay}|${r.MaCN}` : r.MaCN);
  const sumMap = new Map(summaryRows.map((r) => [keyOf(r), r]));
  const srcMap = new Map(sourceRows.map((r) => [keyOf(r), r]));
  const allKeys = new Set([...sumMap.keys(), ...srcMap.keys()]);

  const mismatches = [];
  for (const k of allKeys) {
    const a = sumMap.get(k);
    const b = srcMap.get(k);
    const aHd = a ? (isSingleBranch ? a.SoHoaDon : a.TongSoHoaDon) : 0;
    const bHd = b ? (isSingleBranch ? b.SoHoaDon : b.TongSoHoaDon) : 0;
    const aGoi = a ? (isSingleBranch ? a.DoanhThuGoi : a.TongDoanhThuGoi) : 0;
    const bGoi = b ? (isSingleBranch ? b.DoanhThuGoi : b.TongDoanhThuGoi) : 0;
    const aSp = a ? (isSingleBranch ? a.DoanhThuSP : a.TongDoanhThuSP) : 0;
    const bSp = b ? (isSingleBranch ? b.DoanhThuSP : b.TongDoanhThuSP) : 0;
    const aTot = a ? a.TongDoanhThu : 0;
    const bTot = b ? b.TongDoanhThu : 0;

    if (
      !a ||
      !b ||
      aHd !== bHd ||
      Math.abs(aGoi - bGoi) > 0.01 ||
      Math.abs(aSp - bSp) > 0.01 ||
      Math.abs(aTot - bTot) > 0.01
    ) {
      mismatches.push({
        key: k,
        summary: a || null,
        source: b || null,
      });
    }
  }

  return {
    summaryCount: summaryRows.length,
    sourceCount: sourceRows.length,
    mismatchCount: mismatches.length,
    parityOk: mismatches.length === 0,
    mismatches: mismatches.slice(0, 10),
  };
}

// GET /api/reporting/overview?mode=baseline|tuned
// Returns branches (with offered services + gate counts), service catalog, managers, and summary date range.
router.get('/overview', async (req, res) => {
  const mode = parseMode(req.query.mode);
  try {
    const [branchesRes, servicesRes, branchServicesRes, managersRes, summaryMetaRes] = await Promise.all([
      execQuery(
        mode,
        `SELECT cn.MaCN, cn.TenCN, cn.DiaChi, cn.SDT, cn.GioMoCua, cn.GioDongCua,
                cn.TrangThai, cn.SucChua, cn.MaNVQuanLy, nv.HoTen AS TenQuanLy
         FROM dbo.CHI_NHANH AS cn
         LEFT JOIN dbo.NHAN_VIEN AS nv ON nv.MaNV = cn.MaNVQuanLy
         ORDER BY cn.MaCN;`
      ),
      execQuery(
        mode,
        `SELECT MaDV, TenDV FROM dbo.DICH_VU ORDER BY MaDV;`
      ),
      execQuery(
        mode,
        `SELECT cndv.MaCN, cndv.MaDV, dv.TenDV, COUNT(cq.MaThietBi) AS GateCount
         FROM dbo.CHI_NHANH_DICH_VU AS cndv
         INNER JOIN dbo.DICH_VU AS dv ON dv.MaDV = cndv.MaDV
         LEFT JOIN dbo.CONG_QUET AS cq ON cq.MaCN = cndv.MaCN AND cq.MaDV = cndv.MaDV
         GROUP BY cndv.MaCN, cndv.MaDV, dv.TenDV
         ORDER BY cndv.MaCN, cndv.MaDV;`
      ),
      execQuery(
        mode,
        `SELECT MaNV, HoTen, ChiNhanhHienTai, ChucVu
         FROM dbo.NHAN_VIEN
         WHERE ChucVu = N'Quản lý chi nhánh'
           AND TrangThaiLamViec = N'Đang làm'
         ORDER BY ChiNhanhHienTai, MaNV;`
      ),
      execQuery(
        mode,
        `SELECT MIN(Ngay) AS MinDate, MAX(Ngay) AS MaxDate, COUNT(*) AS RowCountSummary
         FROM dbo.TH_DOANH_THU_NGAY;`
      ),
    ]);

    const svcByBranch = new Map();
    for (const row of branchServicesRes.rows) {
      const key = cleanStr(row.MaCN);
      if (!svcByBranch.has(key)) svcByBranch.set(key, []);
      svcByBranch.get(key).push({
        maDV: cleanStr(row.MaDV),
        tenDV: row.TenDV,
        gateCount: Number(row.GateCount || 0),
      });
    }

    const branches = branchesRes.rows.map((b) => {
      const maCN = cleanStr(b.MaCN);
      return {
        maCN,
        tenCN: b.TenCN,
        diaChi: b.DiaChi,
        sdt: cleanStr(b.SDT),
        gioMoCua: formatTimeValue(b.GioMoCua),
        gioDongCua: formatTimeValue(b.GioDongCua),
        trangThai: b.TrangThai,
        sucChua: Number(b.SucChua || 0),
        maNVQuanLy: cleanStr(b.MaNVQuanLy) || null,
        tenQuanLy: b.TenQuanLy || null,
        services: svcByBranch.get(maCN) || [],
      };
    });

    const services = servicesRes.rows.map((s) => ({
      maDV: cleanStr(s.MaDV),
      tenDV: s.TenDV,
    }));

    const managers = managersRes.rows.map((m) => ({
      maNV: cleanStr(m.MaNV),
      hoTen: m.HoTen,
      chiNhanhHienTai: cleanStr(m.ChiNhanhHienTai),
      chucVu: m.ChucVu,
    }));

    const metaRow = summaryMetaRes.rows[0] || {};

    res.json({
      ok: true,
      mode,
      database: branchesRes.database,
      branches,
      services,
      managers,
      summaryRange: {
        minDate: formatDateValue(metaRow.MinDate),
        maxDate: formatDateValue(metaRow.MaxDate),
        rowCount: Number(metaRow.RowCountSummary || 0),
      },
    });
  } catch (err) {
    res.status(500).json({ ok: false, error: { message: err.message } });
  }
});

// GET /api/reporting/lap-day?mode=baseline|tuned&maCN=CN01&ngay=2026-12-01 (KB5)
router.get('/lap-day', async (req, res) => {
  try {
    const mode = parseMode(req.query.mode);
    const maCN = cleanStr(req.query.maCN);
    const parsedDate = parseDateOnly(req.query.ngay);
    if (!parsedDate.valid) {
      return res.status(400).json({
        ok: false,
        error: { message: 'Ngày báo cáo không đúng định dạng YYYY-MM-DD.' },
      });
    }

    const result = await execProc(mode, 'dbo.usp_BaoCao_LapDayTheoGio', [
      { name: 'MaCN', type: sql.Char(4), value: maCN || null },
      { name: 'NgayBaoCao', type: sql.Date, value: parsedDate.value },
    ]);

    if (!result.ok) {
      return res.status(400).json(result);
    }

    res.json({
      ...result,
      rows: normalizeLapDayRows(result.rows),
    });
  } catch (err) {
    res.status(500).json({ ok: false, error: { message: err.message } });
  }
});

// POST /api/reporting/compare-kb5 — sequential Baseline vs Tuned comparison for KB5
router.post('/compare-kb5', async (req, res) => {
  try {
    const maCN = cleanStr(req.body?.maCN || 'CN01');
    const ngayStr = cleanStr(req.body?.ngay || '2026-12-01');
    const parsedDate = parseDateOnly(ngayStr);
    if (!parsedDate.valid || !parsedDate.value) {
      return res.status(400).json({
        ok: false,
        error: { message: 'Ngày báo cáo không đúng định dạng YYYY-MM-DD.' },
      });
    }

    const inputs = [
      { name: 'MaCN', type: sql.Char(4), value: maCN || null },
      { name: 'NgayBaoCao', type: sql.Date, value: parsedDate.value },
    ];

    async function runSide(targetMode) {
      try {
        const raw = await execProc(targetMode, 'dbo.usp_BaoCao_LapDayTheoGio', inputs);
        return raw.ok ? { ...raw, rows: normalizeLapDayRows(raw.rows) } : raw;
      } catch (err) {
        return { ok: false, mode: targetMode, error: { message: err.message } };
      }
    }

    // Run sequentially to avoid CPU/IO contention skewing Baseline vs Tuned timings
    const baseline = await runSide('baseline');
    const tuned = await runSide('tuned');

    const comparison =
      baseline.ok && tuned.ok
        ? {
            ...computeSpeedStats(baseline.elapsedMs, tuned.elapsedMs),
            ...compareLapDayParity(baseline.rows, tuned.rows),
          }
        : null;

    res.json({
      ok: true,
      maCN,
      ngay: ngayStr,
      baseline,
      tuned,
      comparison,
    });
  } catch (err) {
    res.status(500).json({ ok: false, error: { message: err.message } });
  }
});

// GET /api/reporting/doanh-thu?mode=&maCN=&tuNgay=&denNgay=&cheDo=SUMMARY|SOURCE (KB6)
router.get('/doanh-thu', async (req, res) => {
  try {
    const mode = parseMode(req.query.mode);
    const maCN = cleanStr(req.query.maCN) || null;
    const cheDo = cleanStr(req.query.cheDo || 'SUMMARY').toUpperCase();

    const parsedTu = parseDateOnly(req.query.tuNgay);
    const parsedDen = parseDateOnly(req.query.denNgay);
    if (!parsedTu.valid || !parsedDen.valid) {
      return res.status(400).json({
        ok: false,
        error: { message: 'Khoảng ngày báo cáo không đúng định dạng YYYY-MM-DD.' },
      });
    }

    const result = await execProc(mode, 'dbo.usp_BaoCao_DoanhThuNgay', [
      { name: 'MaCN', type: sql.Char(4), value: maCN },
      { name: 'TuNgay', type: sql.Date, value: parsedTu.value },
      { name: 'DenNgay', type: sql.Date, value: parsedDen.value },
      { name: 'CheDoNguon', type: sql.VarChar(10), value: cheDo },
    ]);

    if (!result.ok) {
      return res.status(400).json(result);
    }

    const isSingleBranch = Boolean(maCN);
    const rows = normalizeRevenueRows(result.rows, isSingleBranch);
    res.json({
      ...result,
      cheDo,
      scope: isSingleBranch ? 'branch' : 'all',
      rows,
      totals: summarizeRevenueRows(rows, isSingleBranch),
    });
  } catch (err) {
    res.status(500).json({ ok: false, error: { message: err.message } });
  }
});

// POST /api/reporting/compare-kb6 — sequential SUMMARY vs SOURCE comparison on selected mode
router.post('/compare-kb6', async (req, res) => {
  try {
    const mode = parseMode(req.body?.mode);
    const maCN = cleanStr(req.body?.maCN) || null;
    const tuNgayStr = cleanStr(req.body?.tuNgay || '2025-12-12');
    const denNgayStr = cleanStr(req.body?.denNgay || '2026-12-11');

    const parsedTu = parseDateOnly(tuNgayStr);
    const parsedDen = parseDateOnly(denNgayStr);
    if (!parsedTu.valid || !parsedDen.valid || !parsedTu.value || !parsedDen.value) {
      return res.status(400).json({
        ok: false,
        error: { message: 'Khoảng ngày báo cáo không đúng định dạng YYYY-MM-DD.' },
      });
    }

    const isSingleBranch = Boolean(maCN);
    const baseInputs = [
      { name: 'MaCN', type: sql.Char(4), value: maCN },
      { name: 'TuNgay', type: sql.Date, value: parsedTu.value },
      { name: 'DenNgay', type: sql.Date, value: parsedDen.value },
    ];

    async function runMode(cheDo) {
      try {
        const raw = await execProc(mode, 'dbo.usp_BaoCao_DoanhThuNgay', [
          ...baseInputs,
          { name: 'CheDoNguon', type: sql.VarChar(10), value: cheDo },
        ]);
        if (!raw.ok) return raw;
        const rows = normalizeRevenueRows(raw.rows, isSingleBranch);
        return { ...raw, rows, totals: summarizeRevenueRows(rows, isSingleBranch) };
      } catch (err) {
        return { ok: false, mode, error: { message: err.message } };
      }
    }

    // Run sequentially for clean elapsed comparison
    const summary = await runMode('SUMMARY');
    const source = await runMode('SOURCE');

    const comparison =
      summary.ok && source.ok
        ? {
            ...computeSpeedStats(source.elapsedMs, summary.elapsedMs),
            ...compareRevenueParity(summary.rows, source.rows, isSingleBranch),
          }
        : null;

    res.json({
      ok: true,
      mode,
      maCN,
      tuNgay: tuNgayStr,
      denNgay: denNgayStr,
      scope: isSingleBranch ? 'branch' : 'all',
      summary,
      source,
      comparison,
    });
  } catch (err) {
    res.status(500).json({ ok: false, error: { message: err.message } });
  }
});

// POST /api/reporting/doi-soat — protected repair (usp_DoiSoat_DoanhThuNgay)
router.post('/doi-soat', async (req, res) => {
  try {
    const mode = parseMode(req.body?.mode);
    const maCN = cleanStr(req.body?.maCN) || null;
    const parsedDate = parseDateOnly(req.body?.ngayDoiSoat);
    const maNVThucHien = cleanStr(req.body?.maNVThucHien) || null;

    if (!parsedDate.valid) {
      return res.status(400).json({
        ok: false,
        error: { message: 'Ngày đối soát không đúng định dạng YYYY-MM-DD.' },
      });
    }

    const result = await execProc(mode, 'dbo.usp_DoiSoat_DoanhThuNgay', [
      { name: 'MaCN', type: sql.Char(4), value: maCN },
      { name: 'NgayDoiSoat', type: sql.Date, value: parsedDate.value },
      { name: 'MaNVThucHien', type: sql.Char(7), value: maNVThucHien },
    ]);

    if (!result.ok) {
      return res.status(400).json(result);
    }

    const rows = (result.rows || []).map((r) => ({
      MaCN: cleanStr(r.MaCN),
      NgayDoiSoat: formatDateValue(r.NgayDoiSoat),
      TrangThaiXuLy: cleanStr(r.TrangThaiXuLy),
      SoHoaDonCu: Number(r.SoHoaDonCu || 0),
      SoHoaDonMoi: Number(r.SoHoaDonMoi || 0),
      DoanhThuSPCu: Number(r.DoanhThuSPCu || 0),
      DoanhThuSPMoi: Number(r.DoanhThuSPMoi || 0),
      DoanhThuGoiCu: Number(r.DoanhThuGoiCu || 0),
      DoanhThuGoiMoi: Number(r.DoanhThuGoiMoi || 0),
    }));

    res.json({
      ...result,
      rows,
      detail: rows[0] || null,
    });
  } catch (err) {
    res.status(500).json({ ok: false, error: { message: err.message } });
  }
});

// POST /api/reporting/chi-nhanh — FL-07 create branch + initial services + TON_KHO=0
router.post('/chi-nhanh', async (req, res) => {
  try {
    const mode = parseMode(req.body?.mode);
    const maCN = cleanStr(req.body?.maCN).toUpperCase();
    const tenCN = cleanStr(req.body?.tenCN);
    const diaChi = cleanStr(req.body?.diaChi);
    const sdt = cleanStr(req.body?.sdt);

    const openTime = parseTimeOnly(req.body?.gioMoCua);
    const closeTime = parseTimeOnly(req.body?.gioDongCua);
    if (!openTime.valid || !closeTime.valid) {
      return res.status(400).json({
        ok: false,
        error: { message: 'Giờ mở/đóng cửa không đúng định dạng HH:mm.' },
      });
    }

    const sucChuaRaw = req.body?.sucChua;
    const sucChua = sucChuaRaw === '' || sucChuaRaw === null || sucChuaRaw === undefined ? null : Number(sucChuaRaw);
    if (sucChua !== null && !Number.isFinite(sucChua)) {
      return res.status(400).json({
        ok: false,
        error: { message: 'Sức chứa phải là số nguyên hợp lệ.' },
      });
    }

    let danhSachMaDV = null;
    if (Array.isArray(req.body?.danhSachMaDV)) {
      const joined = req.body.danhSachMaDV.map((s) => cleanStr(s).toUpperCase()).filter(Boolean).join(',');
      danhSachMaDV = joined || null;
    } else if (cleanStr(req.body?.danhSachMaDV)) {
      danhSachMaDV = cleanStr(req.body.danhSachMaDV).toUpperCase();
    }

    const result = await execProc(mode, 'dbo.usp_ChiNhanh_TaoMoi', [
      { name: 'MaCN', type: sql.Char(4), value: maCN || null },
      { name: 'TenCN', type: sql.NVarChar(100), value: tenCN || null },
      { name: 'DiaChi', type: sql.NVarChar(200), value: diaChi || null },
      { name: 'SDT', type: sql.VarChar(15), value: sdt || null },
      { name: 'GioMoCua', type: sql.Time(0), value: openTime.value },
      { name: 'GioDongCua', type: sql.Time(0), value: closeTime.value },
      { name: 'SucChua', type: sql.SmallInt, value: sucChua },
      { name: 'DanhSachMaDV', type: sql.VarChar(200), value: danhSachMaDV },
    ]);

    if (!result.ok) {
      return res.status(400).json(result);
    }

    let initializedStockCount = null;
    try {
      const tk = await execQuery(
        mode,
        `SELECT COUNT(*) AS StockRows FROM dbo.TON_KHO WHERE MaCN = @MaCN AND SoLuongTon = 0;`,
        [{ name: 'MaCN', type: sql.Char(4), value: maCN }]
      );
      initializedStockCount = Number(tk.rows?.[0]?.StockRows ?? 0);
    } catch {
      initializedStockCount = null;
    }

    res.status(201).json({
      ...result,
      maCN,
      initializedStockCount,
    });
  } catch (err) {
    res.status(500).json({ ok: false, error: { message: err.message } });
  }
});

// PATCH /api/reporting/chi-nhanh/:maCN — FL-07 update branch info and/or ADD/REMOVE service
router.patch('/chi-nhanh/:maCN', async (req, res) => {
  try {
    const mode = parseMode(req.body?.mode || req.query.mode);
    const maCN = cleanStr(req.params.maCN).toUpperCase();

    const hasDiaChi = req.body?.diaChi !== undefined && req.body?.diaChi !== null;
    const hasSdt = req.body?.sdt !== undefined && req.body?.sdt !== null;
    const openTime = req.body?.gioMoCua ? parseTimeOnly(req.body.gioMoCua) : { valid: true, value: null };
    const closeTime = req.body?.gioDongCua ? parseTimeOnly(req.body.gioDongCua) : { valid: true, value: null };

    if (!openTime.valid || !closeTime.valid) {
      return res.status(400).json({
        ok: false,
        error: { message: 'Giờ mở/đóng cửa không đúng định dạng HH:mm.' },
      });
    }

    const sucChuaRaw = req.body?.sucChua;
    const sucChua = sucChuaRaw === '' || sucChuaRaw === null || sucChuaRaw === undefined ? null : Number(sucChuaRaw);
    if (sucChua !== null && !Number.isFinite(sucChua)) {
      return res.status(400).json({
        ok: false,
        error: { message: 'Sức chứa phải là số nguyên hợp lệ.' },
      });
    }

    const hanhDongDV = cleanStr(req.body?.hanhDongDV).toUpperCase() || null;
    const maDV = cleanStr(req.body?.maDV).toUpperCase() || null;

    const result = await execProc(mode, 'dbo.usp_ChiNhanh_CapNhatThongTinVaDichVu', [
      { name: 'MaCN', type: sql.Char(4), value: maCN || null },
      { name: 'DiaChi', type: sql.NVarChar(200), value: hasDiaChi ? String(req.body.diaChi) : null },
      { name: 'SDT', type: sql.VarChar(15), value: hasSdt ? String(req.body.sdt) : null },
      { name: 'GioMoCua', type: sql.Time(0), value: openTime.value },
      { name: 'GioDongCua', type: sql.Time(0), value: closeTime.value },
      { name: 'SucChua', type: sql.SmallInt, value: sucChua },
      { name: 'HanhDongDV', type: sql.VarChar(10), value: hanhDongDV },
      { name: 'MaDV', type: sql.VarChar(10), value: maDV },
    ]);

    res.status(result.ok ? 200 : 400).json({
      ...result,
      maCN,
      hanhDongDV,
      maDV,
    });
  } catch (err) {
    res.status(500).json({ ok: false, error: { message: err.message } });
  }
});

module.exports = router;
