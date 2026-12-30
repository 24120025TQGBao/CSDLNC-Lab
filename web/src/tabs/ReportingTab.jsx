import React, { useEffect, useMemo, useState } from 'react';
import { apiRequest } from '../api';

// Jade Pebble Morning palette tokens (aligned with web/src/styles.css)
const PALETTE = {
  jade: 'var(--jade)',           // #7B9669
  pebbleTeal: 'var(--pebble-teal)', // #6C8480
  pebbleLight: 'var(--pebble-light)', // #E6E6E6
  sageMist: 'var(--sage-mist)',  // #BAC8B1
  forest: 'var(--forest)',       // #404E3B
  surface: 'var(--surface)',
  surface2: 'var(--surface-2)',
  border: 'var(--border)',
};

function fmtMs(ms) {
  if (typeof ms !== 'number' || Number.isNaN(ms)) return '—';
  if (ms >= 1000) return `${(ms / 1000).toFixed(2)} s`;
  return `${ms.toFixed(ms < 10 ? 2 : 0)} ms`;
}

function fmtVnd(amount) {
  const n = Number(amount || 0);
  return `${new Intl.NumberFormat('vi-VN').format(Math.round(n))} ₫`;
}

function fmtNum(n) {
  return new Intl.NumberFormat('vi-VN').format(Number(n || 0));
}

function statusPillClass(status) {
  if (status === 'Đang hoạt động' || status === 'NO_CHANGE') return 'ok';
  if (status === 'UPDATED' || status === 'INSERTED' || status === 'Tạm ngưng') return 'warn';
  if (status === 'Đóng cửa') return 'err';
  return '';
}

function occupancyColor(pct) {
  if (pct >= 90) return 'var(--err-border)';
  if (pct >= 75) return 'var(--warn-border)';
  return PALETTE.jade;
}

function SpeedCompareBar({ label, subLabel, elapsedMs, maxMs, color, ok, errorMsg }) {
  const ratio = ok && typeof elapsedMs === 'number' && maxMs > 0
    ? Math.max((elapsedMs / maxMs) * 100, 2.5)
    : 0;

  return (
    <div
      className="compare-card"
      style={{
        borderTop: `3px solid ${color}`,
        background: PALETTE.surface,
      }}
    >
      <div>
        <div style={{ fontSize: 11.5, fontWeight: 700, textTransform: 'uppercase', color }}>
          {label}
        </div>
        <div className="muted-text" style={{ fontSize: 11.5 }}>{subLabel}</div>
      </div>

      <div
        className="big-ms"
        style={{ color: ok ? PALETTE.forest : 'var(--err-text)', marginTop: 8, marginBottom: 8 }}
      >
        {ok ? fmtMs(elapsedMs) : 'Lỗi'}
      </div>

      {ok ? (
        <div
          style={{
            height: 10,
            borderRadius: 999,
            background: PALETTE.pebbleLight,
            overflow: 'hidden',
            border: `1px solid ${PALETTE.border}`,
          }}
        >
          <div
            style={{
              height: '100%',
              width: `${Math.min(ratio, 100)}%`,
              background: color,
              borderRadius: 999,
              transition: 'width 0.35s ease',
            }}
          />
        </div>
      ) : (
        <div className="error-banner">{errorMsg || 'Không thể thực thi.'}</div>
      )}
    </div>
  );
}

const inputStyle = {
  background: PALETTE.surface2,
  border: `1px solid ${PALETTE.border}`,
  color: 'var(--text)',
  padding: '8px 10px',
  borderRadius: 8,
  fontSize: 13,
  width: '100%',
};

const labelStyle = {
  display: 'block',
  fontSize: 11.5,
  fontWeight: 700,
  color: PALETTE.forest,
  marginBottom: 4,
};

export default function ReportingTab({ mode }) {
  const [subTab, setSubTab] = useState('kb5'); // 'kb5' | 'kb6' | 'fl07'
  const [overview, setOverview] = useState({
    branches: [],
    services: [],
    managers: [],
    summaryRange: { minDate: '2025-12-12', maxDate: '2026-12-11', rowCount: 0 },
  });
  const [overviewErr, setOverviewErr] = useState(null);

  // ================= KB5 state =================
  const [kb5Branch, setKb5Branch] = useState('CN01');
  const [kb5Date, setKb5Date] = useState('2026-12-01');
  const [kb5Busy, setKb5Busy] = useState(false);
  const [kb5Comparing, setKb5Comparing] = useState(false);
  const [kb5Single, setKb5Single] = useState(null);
  const [kb5Compare, setKb5Compare] = useState(null);

  // ================= KB6 state =================
  const [kb6Branch, setKb6Branch] = useState(''); // '' = all branches
  const [kb6From, setKb6From] = useState('2025-12-12');
  const [kb6To, setKb6To] = useState('2026-12-11');
  const [kb6Source, setKb6Source] = useState('SUMMARY'); // 'SUMMARY' | 'SOURCE'
  const [kb6Busy, setKb6Busy] = useState(false);
  const [kb6Single, setKb6Single] = useState(null);
  const [kb6Compare, setKb6Compare] = useState(null);
  const [kb6ShowAllRows, setKb6ShowAllRows] = useState(false);

  // KB6 protected repair state
  const [repairBranch, setRepairBranch] = useState('CN01');
  const [repairDate, setRepairDate] = useState('2026-12-09');
  const [repairManager, setRepairManager] = useState(''); // '' = NULL (Hệ thống/BGĐ)
  const [repairBusy, setRepairBusy] = useState(false);
  const [repairResult, setRepairResult] = useState(null);

  // ================= FL-07 state =================
  const [fl07Busy, setFl07Busy] = useState(false);
  const [fl07Feedback, setFl07Feedback] = useState(null);
  const [editingBranch, setEditingBranch] = useState(null); // MaCN currently editing
  const [editForm, setEditForm] = useState({
    diaChi: '',
    sdt: '',
    gioMoCua: '06:00',
    gioDongCua: '22:00',
    sucChua: '',
  });
  const [addSvcPick, setAddSvcPick] = useState({}); // { [maCN]: maDV }
  const [createForm, setCreateForm] = useState({
    maCN: '',
    tenCN: '',
    diaChi: '',
    sdt: '0901234567',
    gioMoCua: '06:00',
    gioDongCua: '22:00',
    sucChua: '300',
    services: ['GYM', 'YOGA'],
  });

  async function loadOverview(targetMode = mode) {
    setOverviewErr(null);
    const r = await apiRequest(`/api/reporting/overview?mode=${encodeURIComponent(targetMode)}`);
    if (r.ok) {
      setOverview({
        branches: r.branches || [],
        services: r.services || [],
        managers: r.managers || [],
        summaryRange: r.summaryRange || { minDate: '2025-12-12', maxDate: '2026-12-11', rowCount: 0 },
      });
      if (r.branches?.length) {
        const codes = r.branches.map((b) => b.maCN);
        if (!codes.includes(kb5Branch)) setKb5Branch(codes[0]);
        if (!codes.includes(repairBranch)) setRepairBranch(codes[0]);
        if (kb6Branch && !codes.includes(kb6Branch)) setKb6Branch('');
      }
    } else {
      setOverviewErr(r.error?.message || 'Không thể tải danh sách chi nhánh.');
    }
  }

  useEffect(() => {
    loadOverview(mode);
  }, [mode]);

  const totalGates = useMemo(
    () =>
      overview.branches.reduce(
        (sum, b) => sum + (b.services || []).reduce((s, dv) => s + Number(dv.gateCount || 0), 0),
        0
      ),
    [overview.branches]
  );

  // ================= KB5 handlers =================
  async function runKb5Single(branchCode = kb5Branch, dateVal = kb5Date) {
    setKb5Busy(true);
    try {
      const qs = new URLSearchParams({ mode, maCN: branchCode, ngay: dateVal }).toString();
      const r = await apiRequest(`/api/reporting/lap-day?${qs}`);
      setKb5Single(r);
    } finally {
      setKb5Busy(false);
    }
  }

  async function runKb5Compare() {
    setKb5Busy(true);
    setKb5Comparing(true);
    try {
      const r = await apiRequest('/api/reporting/compare-kb5', {
        method: 'POST',
        body: { maCN: kb5Branch, ngay: kb5Date },
      });
      setKb5Compare(r);
      // Display rows from Tuned (or Baseline if Tuned failed)
      if (r.tuned?.ok) {
        setKb5Single(r.tuned);
      } else if (r.baseline?.ok) {
        setKb5Single(r.baseline);
      }
    } finally {
      setKb5Busy(false);
      setKb5Comparing(false);
    }
  }

  const kb5Rows = kb5Single?.ok ? kb5Single.rows || [] : [];
  const kb5Stats = useMemo(() => {
    if (!kb5Rows.length) return null;
    const peak = kb5Rows.reduce((best, r) =>
      r.SoHoiVienHienDien > best.SoHoiVienHienDien ? r : best
    );
    const avgPct = kb5Rows.reduce((s, r) => s + r.TyLeLapDayPhanTram, 0) / kb5Rows.length;
    return { peak, avgPct: Number(avgPct.toFixed(1)), count: kb5Rows.length };
  }, [kb5Rows]);

  // ================= KB6 handlers =================
  async function runKb6Single(overrideSource = kb6Source, overrideBranch = kb6Branch, overrideFrom = kb6From, overrideTo = kb6To) {
    setKb6Busy(true);
    setKb6ShowAllRows(false);
    try {
      const qs = new URLSearchParams({
        mode,
        maCN: overrideBranch,
        tuNgay: overrideFrom,
        denNgay: overrideTo,
        cheDo: overrideSource,
      }).toString();
      const r = await apiRequest(`/api/reporting/doanh-thu?${qs}`);
      setKb6Single(r);
    } finally {
      setKb6Busy(false);
    }
  }

  async function runKb6Compare() {
    setKb6Busy(true);
    setKb6ShowAllRows(false);
    try {
      const r = await apiRequest('/api/reporting/compare-kb6', {
        method: 'POST',
        body: { mode, maCN: kb6Branch, tuNgay: kb6From, denNgay: kb6To },
      });
      setKb6Compare(r);
      if (r.summary?.ok && kb6Source === 'SUMMARY') {
        setKb6Single({ ...r.summary, cheDo: 'SUMMARY', scope: r.scope });
      } else if (r.source?.ok && kb6Source === 'SOURCE') {
        setKb6Single({ ...r.source, cheDo: 'SOURCE', scope: r.scope });
      } else if (r.summary?.ok) {
        setKb6Single({ ...r.summary, cheDo: 'SUMMARY', scope: r.scope });
      }
    } finally {
      setKb6Busy(false);
    }
  }

  function applyKb6Preset(branch, from, to) {
    setKb6Branch(branch);
    setKb6From(from);
    setKb6To(to);
  }

  function handleKb6SourceToggle(nextSource) {
    setKb6Source(nextSource);
    runKb6Single(nextSource);
  }

  async function runProtectedRepair(e) {
    e.preventDefault();
    setRepairBusy(true);
    try {
      const r = await apiRequest('/api/reporting/doi-soat', {
        method: 'POST',
        body: {
          mode,
          maCN: repairBranch,
          ngayDoiSoat: repairDate,
          maNVThucHien: repairManager || null,
        },
      });
      setRepairResult(r);
      if (r.ok && kb6Single?.ok) {
        // Keep revenue table fresh after repair if user already loaded it
        runKb6Single();
      }
    } finally {
      setRepairBusy(false);
    }
  }

  // ================= FL-07 handlers =================
  function toggleCreateService(maDV) {
    setCreateForm((prev) => {
      const has = prev.services.includes(maDV);
      return {
        ...prev,
        services: has ? prev.services.filter((s) => s !== maDV) : [...prev.services, maDV],
      };
    });
  }

  async function handleCreateBranch(e) {
    e.preventDefault();
    setFl07Busy(true);
    setFl07Feedback(null);
    try {
      const r = await apiRequest('/api/reporting/chi-nhanh', {
        method: 'POST',
        body: {
          mode,
          maCN: createForm.maCN,
          tenCN: createForm.tenCN,
          diaChi: createForm.diaChi,
          sdt: createForm.sdt,
          gioMoCua: createForm.gioMoCua,
          gioDongCua: createForm.gioDongCua,
          sucChua: createForm.sucChua,
          danhSachMaDV: createForm.services,
        },
      });
      setFl07Feedback({
        label: `Tạo chi nhánh ${createForm.maCN.toUpperCase()}`,
        ...r,
        extra: r.ok && r.initializedStockCount != null
          ? `Đã khởi tạo tồn kho = 0 cho ${r.initializedStockCount} sản phẩm đang bán (BR 7).`
          : null,
      });
      if (r.ok) {
        setCreateForm((prev) => ({ ...prev, maCN: '', tenCN: '', diaChi: '' }));
        await loadOverview(mode);
      }
    } finally {
      setFl07Busy(false);
    }
  }

  async function handleBranchServiceAction(maCN, hanhDongDV, maDV) {
    if (!maDV) return;
    setFl07Busy(true);
    setFl07Feedback(null);
    try {
      const r = await apiRequest(`/api/reporting/chi-nhanh/${encodeURIComponent(maCN)}`, {
        method: 'PATCH',
        body: { mode, hanhDongDV, maDV },
      });
      setFl07Feedback({
        label: hanhDongDV === 'ADD'
          ? `Thêm dịch vụ ${maDV} vào ${maCN}`
          : `Gỡ dịch vụ ${maDV} khỏi ${maCN}`,
        ...r,
      });
      if (r.ok) {
        await loadOverview(mode);
      }
    } finally {
      setFl07Busy(false);
    }
  }

  function startEditBranch(b) {
    if (editingBranch === b.maCN) {
      setEditingBranch(null);
      return;
    }
    setEditingBranch(b.maCN);
    setEditForm({
      diaChi: b.diaChi || '',
      sdt: b.sdt || '',
      gioMoCua: b.gioMoCua || '06:00',
      gioDongCua: b.gioDongCua || '22:00',
      sucChua: String(b.sucChua || ''),
    });
  }

  async function handleUpdateBranchInfo(e, maCN) {
    e.preventDefault();
    setFl07Busy(true);
    setFl07Feedback(null);
    try {
      const r = await apiRequest(`/api/reporting/chi-nhanh/${encodeURIComponent(maCN)}`, {
        method: 'PATCH',
        body: {
          mode,
          diaChi: editForm.diaChi,
          sdt: editForm.sdt,
          gioMoCua: editForm.gioMoCua,
          gioDongCua: editForm.gioDongCua,
          sucChua: editForm.sucChua,
        },
      });
      setFl07Feedback({
        label: `Cập nhật thông tin ${maCN}`,
        ...r,
      });
      if (r.ok) {
        setEditingBranch(null);
        await loadOverview(mode);
      }
    } finally {
      setFl07Busy(false);
    }
  }

  const kb6AllRows = kb6Single?.ok ? kb6Single.rows || [] : [];
  const kb6VisibleRows = kb6ShowAllRows ? kb6AllRows : kb6AllRows.slice(0, 50);
  const kb6IsSingleBranch = kb6Single?.scope === 'branch';

  const kb5MaxMs = kb5Compare
    ? Math.max(
        kb5Compare.baseline?.ok ? kb5Compare.baseline.elapsedMs : 0,
        kb5Compare.tuned?.ok ? kb5Compare.tuned.elapsedMs : 0
      )
    : 0;

  const kb6MaxMs = kb6Compare
    ? Math.max(
        kb6Compare.summary?.ok ? kb6Compare.summary.elapsedMs : 0,
        kb6Compare.source?.ok ? kb6Compare.source.elapsedMs : 0
      )
    : 0;

  return (
    <div>
      {/* Header Banner — Jade Pebble Morning */}
      <div
        className="scanner-hero"
        style={{
          borderTopColor: mode === 'tuned' ? PALETTE.jade : PALETTE.pebbleTeal,
          padding: '16px 20px',
          marginBottom: 14,
        }}
      >
        <div className="scanner-top" style={{ marginBottom: 10 }}>
          <div>
            <h2>Chi nhánh & Báo cáo (KB5 · KB6 · FL-07)</h2>
            <p>
              Phân hệ Đăng — So sánh tốc độ Baseline vs Tuned (KB5), SUMMARY vs SOURCE & đối soát bảo vệ (KB6), quản trị chi nhánh & cổng quét (FL-07).
            </p>
          </div>
          <div className="mini-stats">
            <div className="mini-stat">
              <span>Chi nhánh</span>
              <strong>{overview.branches.length}</strong>
            </div>
            <div className="mini-stat">
              <span>Cổng quét</span>
              <strong className="stat-accent">{totalGates}</strong>
            </div>
            <div className="mini-stat">
              <span>DB đang chọn</span>
              <strong
                style={{
                  color: mode === 'tuned' ? PALETTE.jade : PALETTE.pebbleTeal,
                  fontSize: 13.5,
                  paddingTop: 2,
                }}
              >
                {mode === 'tuned' ? 'Tuned' : 'Baseline'}
              </strong>
            </div>
          </div>
        </div>

        <div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'center', gap: 10 }}>
          <div className="seg-toggle">
            <button
              className={subTab === 'kb5' ? 'active' : ''}
              onClick={() => setSubTab('kb5')}
              style={subTab === 'kb5' ? { background: PALETTE.forest } : undefined}
            >
              KB5 · Lấp đầy theo giờ
            </button>
            <button
              className={subTab === 'kb6' ? 'active' : ''}
              onClick={() => setSubTab('kb6')}
              style={subTab === 'kb6' ? { background: PALETTE.forest } : undefined}
            >
              KB6 · Doanh thu & Đối soát
            </button>
            <button
              className={subTab === 'fl07' ? 'active' : ''}
              onClick={() => setSubTab('fl07')}
              style={subTab === 'fl07' ? { background: PALETTE.forest } : undefined}
            >
              FL-07 · Quản trị chi nhánh
            </button>
          </div>

          <span className="pill" style={{ background: PALETTE.surface }}>
            Dữ liệu tổng hợp: {overview.summaryRange.minDate || '—'} → {overview.summaryRange.maxDate || '—'}
          </span>
        </div>
      </div>

      {overviewErr && (
        <div className="error-banner" style={{ marginBottom: 14 }}>
          {overviewErr}
        </div>
      )}

      {/* ==================== KB5: BÁO CÁO LẤP ĐẦY THEO GIỜ ==================== */}
      {subTab === 'kb5' && (
        <div style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
          <div className="card">
            <div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'flex-start', gap: 10, marginBottom: 12 }}>
              <div>
                <h3>KB5 — Báo cáo tỷ lệ lấp đầy theo giờ (<code>usp_BaoCao_LapDayTheoGio</code>)</h3>
                <p className="sub" style={{ marginBottom: 0 }}>
                  Chụp số hội viên phân biệt hiện diện ở 16 mốc đầu giờ mở cửa (06:00–21:00), gồm cả lượt qua đêm còn mở.
                </p>
              </div>
              <div className="btn-row">
                {['2026-11-15', '2026-12-01', '2026-12-11'].map((d) => (
                  <button
                    key={d}
                    type="button"
                    className={`btn sm ${kb5Date === d ? '' : 'secondary'}`}
                    onClick={() => setKb5Date(d)}
                  >
                    {d === '2026-12-01' ? '2026-12-01 (Biên tháng)' : d}
                  </button>
                ))}
              </div>
            </div>

            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 10, alignItems: 'flex-end' }}>
              <div style={{ flex: '1 1 200px' }}>
                <label style={labelStyle}>Chi nhánh</label>
                <select style={inputStyle} value={kb5Branch} onChange={(e) => setKb5Branch(e.target.value)}>
                  {overview.branches.length ? (
                    overview.branches.map((b) => (
                      <option key={b.maCN} value={b.maCN}>
                        {b.maCN} — {b.tenCN} (Sức chứa {b.sucChua})
                      </option>
                    ))
                  ) : (
                    <option value="CN01">CN01</option>
                  )}
                </select>
              </div>
              <div style={{ flex: '1 1 160px' }}>
                <label style={labelStyle}>Ngày báo cáo</label>
                <input
                  type="date"
                  style={inputStyle}
                  value={kb5Date}
                  onChange={(e) => setKb5Date(e.target.value)}
                />
              </div>
              <button className="btn secondary" disabled={kb5Busy} onClick={() => runKb5Single()}>
                {kb5Busy && !kb5Comparing ? 'Đang chạy...' : `Chạy trên ${mode}`}
              </button>
              <button className="btn emerald" disabled={kb5Busy} onClick={runKb5Compare}>
                {kb5Comparing ? 'Đang đo Baseline vs Tuned...' : '⚡ So sánh Baseline vs Tuned'}
              </button>
            </div>

            {kb5Comparing && (
              <div
                style={{
                  marginTop: 12,
                  padding: '9px 12px',
                  borderRadius: 8,
                  background: 'var(--info-bg)',
                  border: '1px solid var(--info-border)',
                  color: 'var(--info-text)',
                  fontSize: 12.5,
                }}
              >
                Đang chạy tuần tự <code>usp_BaoCao_LapDayTheoGio</code> trên <strong>Baseline</strong> (có thể mất ~16 s với dữ liệu benchmark) rồi đến <strong>Tuned</strong> để tránh tranh chấp CPU/IO...
              </div>
            )}

            {/* Side-by-side Speed Comparison */}
            {kb5Compare && (
              <div style={{ marginTop: 14, padding: 14, borderRadius: 10, background: PALETTE.surface2, border: `1px solid ${PALETTE.sageMist}` }}>
                <div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'center', gap: 8, marginBottom: 8 }}>
                  <strong style={{ fontSize: 13.5, color: PALETTE.forest }}>
                    Kết quả đo trực tiếp ({kb5Compare.maCN} · {kb5Compare.ngay})
                  </strong>
                  <div className="btn-row" style={{ gap: 6 }}>
                    {kb5Compare.comparison?.savedMs != null && kb5Compare.baseline?.ok && kb5Compare.tuned?.ok && (
                      <span className="pill ok">
                        <strong>{fmtMs(kb5Compare.baseline.elapsedMs)}</strong> → <strong>{fmtMs(kb5Compare.tuned.elapsedMs)}</strong> (giảm {fmtMs(kb5Compare.comparison.savedMs)})
                      </span>
                    )}
                    {kb5Compare.comparison && (
                      <span className={`pill ${kb5Compare.comparison.parityOk ? 'ok' : 'err'}`}>
                        {kb5Compare.comparison.parityOk
                          ? `✓ Khớp ${kb5Compare.comparison.tunedCount}/${kb5Compare.comparison.baselineCount} khung giờ`
                          : `✗ Lệch ${kb5Compare.comparison.mismatchCount} khung giờ`}
                      </span>
                    )}
                    {typeof kb5Compare.clientMs === 'number' && (
                      <span className="pill">Tổng RTT: {fmtMs(kb5Compare.clientMs)}</span>
                    )}
                  </div>
                </div>

                <div className="compare-grid" style={{ marginTop: 6 }}>
                  <SpeedCompareBar
                    label="Baseline (Unpartitioned · 0 IX_*)"
                    subLabel={kb5Compare.baseline?.database || 'FitLifeHub'}
                    elapsedMs={kb5Compare.baseline?.elapsedMs}
                    maxMs={kb5MaxMs}
                    color={PALETTE.pebbleTeal}
                    ok={kb5Compare.baseline?.ok}
                    errorMsg={kb5Compare.baseline?.error?.message}
                  />
                  <SpeedCompareBar
                    label="Tuned (Partitioned + Covering Index I2)"
                    subLabel={kb5Compare.tuned?.database || 'FitLifeHubPartitioned'}
                    elapsedMs={kb5Compare.tuned?.elapsedMs}
                    maxMs={kb5MaxMs}
                    color={PALETTE.jade}
                    ok={kb5Compare.tuned?.ok}
                    errorMsg={kb5Compare.tuned?.error?.message}
                  />
                </div>

                <div className="muted-text" style={{ fontSize: 11.5, marginTop: 8 }}>
                  Tham chiếu benchmark (<code>docs/FL13-FL16</code>, 6,42M dòng <code>CHECK_IN</code>, <code>CN01</code>, <code>2026-12-01</code>): Baseline <strong>~16.089 ms</strong> → Tuned Covering Index <strong>~200–216 ms</strong> (cả <code>C3/C4</code> tùy <code>DOP</code> có thể dao động — xem chi tiết ở báo cáo đề xuất).
                </div>
              </div>
            )}
          </div>

          {/* 16-Hour Occupancy Table */}
          <div className="card">
            <div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'center', gap: 10, marginBottom: 10 }}>
              <div>
                <h3>Bảng 16 khung giờ lấp đầy</h3>
                <p className="sub" style={{ marginBottom: 0 }}>
                  {kb5Single
                    ? `Nguồn đang hiển thị: ${kb5Single.database || mode} · SQL: ${fmtMs(kb5Single.elapsedMs)}`
                    : 'Chọn chi nhánh/ngày và bấm Chạy hoặc So sánh Baseline vs Tuned để xem dữ liệu.'}
                </p>
              </div>
              {kb5Stats && (
                <div className="btn-row" style={{ gap: 6 }}>
                  <span className="pill">{kb5Stats.count} mốc giờ</span>
                  <span className="pill warn">
                    Cao điểm: {String(kb5Stats.peak.Gio).padStart(2, '0')}:00 ({kb5Stats.peak.SoHoiVienHienDien} HV · {kb5Stats.peak.TyLeLapDayPhanTram}%)
                  </span>
                  <span className="pill ok">TB: {kb5Stats.avgPct}%</span>
                </div>
              )}
            </div>

            {kb5Single && !kb5Single.ok && (
              <div className="error-banner">
                <strong>{kb5Single.error?.number ? `Error ${kb5Single.error.number}: ` : ''}</strong>
                {kb5Single.error?.message}
              </div>
            )}

            {kb5Rows.length > 0 && (
              <div className="table-wrap">
                <table>
                  <thead>
                    <tr>
                      <th>Giờ</th>
                      <th>Mốc thời gian</th>
                      <th style={{ textAlign: 'right' }}>HV hiện diện</th>
                      <th style={{ textAlign: 'right' }}>Sức chứa</th>
                      <th style={{ textAlign: 'right' }}>Tỷ lệ (%)</th>
                      <th style={{ minWidth: 210 }}>Mức độ lấp đầy</th>
                    </tr>
                  </thead>
                  <tbody>
                    {kb5Rows.map((r) => {
                      const pct = Number(r.TyLeLapDayPhanTram || 0);
                      const isPeak = kb5Stats?.peak?.Gio === r.Gio && r.SoHoiVienHienDien > 0;
                      return (
                        <tr
                          key={r.Gio}
                          style={isPeak ? { background: 'var(--ok-bg)' } : undefined}
                        >
                          <td>
                            <strong>{String(r.Gio).padStart(2, '0')}:00</strong>
                            {isPeak && <span className="pill ok" style={{ marginLeft: 6, padding: '1px 6px', fontSize: 10.5 }}>Peak</span>}
                          </td>
                          <td className="muted-text">{r.MocThoiGian}</td>
                          <td style={{ textAlign: 'right', fontWeight: 700 }}>{fmtNum(r.SoHoiVienHienDien)}</td>
                          <td style={{ textAlign: 'right' }} className="muted-text">{fmtNum(r.SucChuaToiDa)}</td>
                          <td style={{ textAlign: 'right', fontWeight: 700, color: pct >= 90 ? 'var(--err-text)' : pct >= 75 ? 'var(--warn-text)' : PALETTE.forest }}>
                            {pct.toFixed(2)}%
                          </td>
                          <td style={{ width: '32%' }}>
                            <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
                              <div style={{ flex: 1, height: 10, borderRadius: 999, background: PALETTE.pebbleLight, overflow: 'hidden', border: `1px solid ${PALETTE.border}` }}>
                                <div
                                  style={{
                                    width: `${Math.min(Math.max(pct, 0), 100)}%`,
                                    height: '100%',
                                    background: occupancyColor(pct),
                                    borderRadius: 999,
                                  }}
                                />
                              </div>
                            </div>
                          </td>
                        </tr>
                      );
                    })}
                  </tbody>
                </table>
              </div>
            )}
          </div>
        </div>
      )}

      {/* ==================== KB6: DOANH THU NGÀY & ĐỐI SOÁT ==================== */}
      {subTab === 'kb6' && (
        <div style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
          <div className="card">
            <div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'flex-start', gap: 10, marginBottom: 12 }}>
              <div>
                <h3>KB6 — Báo cáo doanh thu ngày (<code>usp_BaoCao_DoanhThuNgay</code>)</h3>
                <p className="sub" style={{ marginBottom: 0 }}>
                  Chuyển nhanh giữa bảng tổng hợp <code>TH_DOANH_THU_NGAY</code> (<strong>SUMMARY</strong>) và truy vấn hóa đơn gốc có dấu (<strong>SOURCE</strong>).
                </p>
              </div>
              <div className="btn-row" style={{ gap: 6 }}>
                <button className="btn secondary sm" onClick={() => applyKb6Preset('CN01', '2026-12-09', '2026-12-09')}>
                  1 ngày · CN01
                </button>
                <button className="btn secondary sm" onClick={() => applyKb6Preset('CN01', '2026-11-01', '2026-11-30')}>
                  1 tháng · CN01
                </button>
                <button className="btn secondary sm" onClick={() => applyKb6Preset('', '2026-11-01', '2026-11-30')}>
                  1 tháng · Toàn chuỗi
                </button>
                <button className="btn secondary sm" onClick={() => applyKb6Preset('', '2025-12-12', '2026-12-11')}>
                  12 tháng · Toàn chuỗi
                </button>
              </div>
            </div>

            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 10, alignItems: 'flex-end' }}>
              <div style={{ flex: '1.2 1 180px' }}>
                <label style={labelStyle}>Phạm vi chi nhánh</label>
                <select style={inputStyle} value={kb6Branch} onChange={(e) => setKb6Branch(e.target.value)}>
                  <option value="">Toàn hệ thống (NULL — 12 CN)</option>
                  {overview.branches.map((b) => (
                    <option key={b.maCN} value={b.maCN}>
                      {b.maCN} — {b.tenCN}
                    </option>
                  ))}
                </select>
              </div>
              <div style={{ flex: '1 1 145px' }}>
                <label style={labelStyle}>Từ ngày</label>
                <input type="date" style={inputStyle} value={kb6From} onChange={(e) => setKb6From(e.target.value)} />
              </div>
              <div style={{ flex: '1 1 145px' }}>
                <label style={labelStyle}>Đến ngày</label>
                <input type="date" style={inputStyle} value={kb6To} onChange={(e) => setKb6To(e.target.value)} />
              </div>
              <button className="btn emerald" disabled={kb6Busy} onClick={runKb6Compare}>
                {kb6Busy ? 'Đang chạy...' : '⚡ So sánh SUMMARY vs SOURCE'}
              </button>
            </div>

            {/* Mode Switcher: SUMMARY vs SOURCE */}
            <div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'center', gap: 10, marginTop: 12, paddingTop: 12, borderTop: `1px solid ${PALETTE.border}` }}>
              <div style={{ display: 'flex', alignItems: 'center', gap: 10, flexWrap: 'wrap' }}>
                <span className="station-label">Chế độ nguồn dữ liệu:</span>
                <div className="seg-toggle">
                  <button
                    className={kb6Source === 'SUMMARY' ? 'active' : ''}
                    style={kb6Source === 'SUMMARY' ? { background: PALETTE.jade } : undefined}
                    disabled={kb6Busy}
                    onClick={() => handleKb6SourceToggle('SUMMARY')}
                  >
                    SUMMARY · TH_DOANH_THU_NGAY
                  </button>
                  <button
                    className={kb6Source === 'SOURCE' ? 'active' : ''}
                    style={kb6Source === 'SOURCE' ? { background: PALETTE.pebbleTeal } : undefined}
                    disabled={kb6Busy}
                    onClick={() => handleKb6SourceToggle('SOURCE')}
                  >
                    SOURCE · HOA_DON gốc
                  </button>
                </div>
              </div>

              <button className="btn secondary sm" disabled={kb6Busy} onClick={() => runKb6Single()}>
                ↻ Tải lại chế độ {kb6Source}
              </button>
            </div>

            {/* KB6 Speed Compare Banner */}
            {kb6Compare && (
              <div style={{ marginTop: 14, padding: 14, borderRadius: 10, background: PALETTE.surface2, border: `1px solid ${PALETTE.sageMist}` }}>
                <div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'center', gap: 8, marginBottom: 8 }}>
                  <strong style={{ fontSize: 13.5, color: PALETTE.forest }}>
                    Chênh lệch tốc độ ({kb6Compare.maCN || 'Toàn hệ thống'} · {kb6Compare.tuNgay} → {kb6Compare.denNgay})
                  </strong>
                  <div className="btn-row" style={{ gap: 6 }}>
                    {kb6Compare.comparison?.savedMs != null && kb6Compare.source?.ok && kb6Compare.summary?.ok && (
                      <span className="pill ok">
                        <strong>{fmtMs(kb6Compare.source.elapsedMs)}</strong> → <strong>{fmtMs(kb6Compare.summary.elapsedMs)}</strong> (giảm {fmtMs(kb6Compare.comparison.savedMs)})
                      </span>
                    )}
                    {kb6Compare.comparison && (
                      <span className={`pill ${kb6Compare.comparison.parityOk ? 'ok' : 'err'}`}>
                        {kb6Compare.comparison.parityOk
                          ? '✓ Mismatch = 0 (Khớp hoàn toàn)'
                          : `✗ Lệch ${kb6Compare.comparison.mismatchCount} dòng`}
                      </span>
                    )}
                    {typeof kb6Compare.clientMs === 'number' && (
                      <span className="pill">Tổng RTT: {fmtMs(kb6Compare.clientMs)}</span>
                    )}
                  </div>
                </div>

                <div className="compare-grid" style={{ marginTop: 6 }}>
                  <SpeedCompareBar
                    label="SOURCE (Quét HOA_DON + CHI_TIET_HOA_DON)"
                    subLabel={`Chế độ đối chứng · ${kb6Compare.source?.rows?.length || 0} dòng`}
                    elapsedMs={kb6Compare.source?.elapsedMs}
                    maxMs={kb6MaxMs}
                    color={PALETTE.pebbleTeal}
                    ok={kb6Compare.source?.ok}
                    errorMsg={kb6Compare.source?.error?.message}
                  />
                  <SpeedCompareBar
                    label="SUMMARY (Đọc TH_DOANH_THU_NGAY)"
                    subLabel={`Bảng tổng hợp · ${kb6Compare.summary?.rows?.length || 0} dòng`}
                    elapsedMs={kb6Compare.summary?.elapsedMs}
                    maxMs={kb6MaxMs}
                    color={PALETTE.jade}
                    ok={kb6Compare.summary?.ok}
                    errorMsg={kb6Compare.summary?.error?.message}
                  />
                </div>

                <div className="muted-text" style={{ fontSize: 11.5, marginTop: 8 }}>
                  Tham chiếu benchmark (<code>bench/Report_KB5_KB6.md</code>, 12 tháng toàn hệ thống): <code>SOURCE</code> <strong>2.796 ms</strong> (<code>8.987</code> LR) → <code>SUMMARY</code> <strong>19 ms</strong> (<code>55</code> LR).
                </div>
              </div>
            )}

            {/* Revenue Result Table */}
            {kb6Single && (
              <div style={{ marginTop: 14 }}>
                <div className="metrics">
                  <span className={`pill ${kb6Single.ok ? 'ok' : 'err'}`}>
                    {kb6Single.ok ? `✓ ${kb6Single.cheDo || kb6Source}` : `✗ Lỗi #${kb6Single.error?.number || ''}`}
                  </span>
                  {kb6Single.database && <span className="pill">DB: {kb6Single.database}</span>}
                  {typeof kb6Single.elapsedMs === 'number' && (
                    <span className={`pill ${kb6Single.cheDo === 'SUMMARY' ? 'ok' : ''}`} style={kb6Single.cheDo === 'SOURCE' ? { borderColor: PALETTE.pebbleTeal, color: 'var(--info-text)', background: 'var(--info-bg)' } : undefined}>
                      SQL: <strong>{fmtMs(kb6Single.elapsedMs)}</strong>
                    </span>
                  )}
                  {typeof kb6Single.clientMs === 'number' && (
                    <span className="pill">RTT: {fmtMs(kb6Single.clientMs)}</span>
                  )}
                  {kb6Single.ok && <span className="pill">{kb6AllRows.length} dòng</span>}
                </div>

                {!kb6Single.ok && (
                  <div className="error-banner">{kb6Single.error?.message}</div>
                )}

                {kb6Single.ok && kb6AllRows.length > 0 && (
                  <div className="table-wrap">
                    <table>
                      <thead>
                        <tr>
                          {kb6IsSingleBranch && <th>Ngày</th>}
                          <th>Mã CN</th>
                          <th>Tên chi nhánh</th>
                          <th style={{ textAlign: 'right' }}>Số HĐ ròng</th>
                          <th style={{ textAlign: 'right' }}>DT Gói</th>
                          <th style={{ textAlign: 'right' }}>DT Sản phẩm</th>
                          <th style={{ textAlign: 'right' }}>Tổng doanh thu</th>
                        </tr>
                      </thead>
                      <tbody>
                        {kb6VisibleRows.map((r, i) => {
                          const soHd = kb6IsSingleBranch ? r.SoHoaDon : r.TongSoHoaDon;
                          const dtGoi = kb6IsSingleBranch ? r.DoanhThuGoi : r.TongDoanhThuGoi;
                          const dtSp = kb6IsSingleBranch ? r.DoanhThuSP : r.TongDoanhThuSP;
                          const isNeg = r.TongDoanhThu < 0 || soHd < 0;
                          return (
                            <tr key={`${r.Ngay || ''}-${r.MaCN}-${i}`} style={isNeg ? { background: 'var(--err-bg)' } : undefined}>
                              {kb6IsSingleBranch && <td>{r.Ngay}</td>}
                              <td><strong>{r.MaCN}</strong></td>
                              <td>{r.TenCN}</td>
                              <td style={{ textAlign: 'right', color: soHd < 0 ? 'var(--err-text)' : undefined }}>{fmtNum(soHd)}</td>
                              <td style={{ textAlign: 'right', color: dtGoi < 0 ? 'var(--err-text)' : undefined }}>{fmtVnd(dtGoi)}</td>
                              <td style={{ textAlign: 'right', color: dtSp < 0 ? 'var(--err-text)' : undefined }}>{fmtVnd(dtSp)}</td>
                              <td style={{ textAlign: 'right', fontWeight: 700, color: r.TongDoanhThu < 0 ? 'var(--err-text)' : PALETTE.forest }}>
                                {fmtVnd(r.TongDoanhThu)}
                              </td>
                            </tr>
                          );
                        })}
                      </tbody>
                      {kb6Single.totals && (
                        <tfoot>
                          <tr style={{ background: PALETTE.surface2, fontWeight: 700 }}>
                            <td colSpan={kb6IsSingleBranch ? 3 : 2}>TỔNG CỘNG ({kb6AllRows.length} dòng)</td>
                            <td style={{ textAlign: 'right' }}>{fmtNum(kb6Single.totals.soHoaDon)}</td>
                            <td style={{ textAlign: 'right' }}>{fmtVnd(kb6Single.totals.doanhThuGoi)}</td>
                            <td style={{ textAlign: 'right' }}>{fmtVnd(kb6Single.totals.doanhThuSP)}</td>
                            <td style={{ textAlign: 'right', color: PALETTE.forest }}>{fmtVnd(kb6Single.totals.tongDoanhThu)}</td>
                          </tr>
                        </tfoot>
                      )}
                    </table>

                    {kb6AllRows.length > 50 && (
                      <div style={{ marginTop: 8, textAlign: 'center' }}>
                        <button className="btn secondary sm" onClick={() => setKb6ShowAllRows((v) => !v)}>
                          {kb6ShowAllRows ? 'Thu gọn (50 dòng đầu)' : `Hiện toàn bộ ${kb6AllRows.length} dòng`}
                        </button>
                      </div>
                    )}
                  </div>
                )}
              </div>
            )}
          </div>

          {/* Protected Repair Card */}
          <div className="card" style={{ borderLeft: `4px solid ${PALETTE.pebbleTeal}` }}>
            <h3>Đối soát sửa bảo vệ (<code>usp_DoiSoat_DoanhThuNgay</code>)</h3>
            <p className="sub">
              Khóa trước dòng/khoảng <code>(Ngay, MaCN)</code> trên <code>TH_DOANH_THU_NGAY</code> bằng <code>UPDLOCK, HOLDLOCK</code> rồi tính lại từ nguồn RCSI (idempotent, chống deadlock với KB7/KB8). Chọn quản lý khác chi nhánh để kiểm chứng chặn lỗi phân quyền <code>#50608</code>.
            </p>
            <form onSubmit={runProtectedRepair} style={{ display: 'flex', flexWrap: 'wrap', gap: 10, alignItems: 'flex-end' }}>
              <div style={{ flex: '1 1 160px' }}>
                <label style={labelStyle}>Chi nhánh đối soát</label>
                <select style={inputStyle} value={repairBranch} onChange={(e) => setRepairBranch(e.target.value)}>
                  {overview.branches.map((b) => (
                    <option key={b.maCN} value={b.maCN}>{b.maCN} — {b.tenCN}</option>
                  ))}
                </select>
              </div>
              <div style={{ flex: '1 1 145px' }}>
                <label style={labelStyle}>Ngày đối soát</label>
                <input type="date" style={inputStyle} value={repairDate} onChange={(e) => setRepairDate(e.target.value)} />
              </div>
              <div style={{ flex: '1.4 1 220px' }}>
                <label style={labelStyle}>Người thực hiện (@MaNVThucHien)</label>
                <select style={inputStyle} value={repairManager} onChange={(e) => setRepairManager(e.target.value)}>
                  <option value="">NULL — Ban giám đốc / SQL Agent Job</option>
                  {overview.managers.map((m) => (
                    <option key={m.maNV} value={m.maNV}>
                      {m.maNV} — {m.hoTen} ({m.chiNhanhHienTai})
                    </option>
                  ))}
                </select>
              </div>
              <button type="submit" className="btn" style={{ background: PALETTE.pebbleTeal }} disabled={repairBusy}>
                {repairBusy ? 'Đang đối soát...' : 'Chạy đối soát bảo vệ'}
              </button>
            </form>

            {repairResult && (
              <div className="result-box">
                <div className="metrics">
                  <span className={`pill ${repairResult.ok ? statusPillClass(repairResult.detail?.TrangThaiXuLy) : 'err'}`}>
                    {repairResult.ok
                      ? `Trạng thái: ${repairResult.detail?.TrangThaiXuLy || 'OK'}`
                      : `✗ Lỗi SQL #${repairResult.error?.number || ''}`}
                  </span>
                  <span className="pill">DB: {repairResult.database}</span>
                  <span className="pill">SQL: <strong>{fmtMs(repairResult.elapsedMs)}</strong></span>
                </div>

                {!repairResult.ok && (
                  <div className="error-banner">{repairResult.error?.message}</div>
                )}

                {repairResult.ok && repairResult.detail && (
                  <div className="table-wrap">
                    <table>
                      <thead>
                        <tr>
                          <th>Chỉ tiêu</th>
                          <th style={{ textAlign: 'right' }}>Giá trị Cũ (TH_DOANH_THU_NGAY)</th>
                          <th style={{ textAlign: 'right' }}>Giá trị Mới (Nguồn HOA_DON)</th>
                          <th style={{ textAlign: 'right' }}>Chênh lệch</th>
                        </tr>
                      </thead>
                      <tbody>
                        <tr>
                          <td>Số hóa đơn ròng</td>
                          <td style={{ textAlign: 'right' }}>{fmtNum(repairResult.detail.SoHoaDonCu)}</td>
                          <td style={{ textAlign: 'right' }}>{fmtNum(repairResult.detail.SoHoaDonMoi)}</td>
                          <td style={{ textAlign: 'right', fontWeight: 700 }}>{fmtNum(repairResult.detail.SoHoaDonMoi - repairResult.detail.SoHoaDonCu)}</td>
                        </tr>
                        <tr>
                          <td>Doanh thu sản phẩm</td>
                          <td style={{ textAlign: 'right' }}>{fmtVnd(repairResult.detail.DoanhThuSPCu)}</td>
                          <td style={{ textAlign: 'right' }}>{fmtVnd(repairResult.detail.DoanhThuSPMoi)}</td>
                          <td style={{ textAlign: 'right', fontWeight: 700 }}>{fmtVnd(repairResult.detail.DoanhThuSPMoi - repairResult.detail.DoanhThuSPCu)}</td>
                        </tr>
                        <tr>
                          <td>Doanh thu gói</td>
                          <td style={{ textAlign: 'right' }}>{fmtVnd(repairResult.detail.DoanhThuGoiCu)}</td>
                          <td style={{ textAlign: 'right' }}>{fmtVnd(repairResult.detail.DoanhThuGoiMoi)}</td>
                          <td style={{ textAlign: 'right', fontWeight: 700 }}>{fmtVnd(repairResult.detail.DoanhThuGoiMoi - repairResult.detail.DoanhThuGoiCu)}</td>
                        </tr>
                      </tbody>
                    </table>
                  </div>
                )}
              </div>
            )}
          </div>
        </div>
      )}

      {/* ==================== FL-07: QUẢN TRỊ CHI NHÁNH & DỊCH VỤ ==================== */}
      {subTab === 'fl07' && (
        <div style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
          {fl07Feedback && (
            <div
              className="card"
              style={{
                background: fl07Feedback.ok ? 'var(--ok-bg)' : 'var(--err-bg)',
                borderColor: fl07Feedback.ok ? 'var(--ok-border)' : 'var(--err-border)',
                color: fl07Feedback.ok ? 'var(--ok-text)' : 'var(--err-text)',
                padding: '12px 16px',
              }}
            >
              <div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'center', gap: 8 }}>
                <strong>
                  {fl07Feedback.ok ? '✓' : '✗'} {fl07Feedback.label}
                  {!fl07Feedback.ok && fl07Feedback.error?.number ? ` (Lỗi SQL #${fl07Feedback.error.number})` : ''}
                </strong>
                <div className="btn-row" style={{ gap: 6 }}>
                  {fl07Feedback.database && <span className="pill">{fl07Feedback.database}</span>}
                  {typeof fl07Feedback.elapsedMs === 'number' && (
                    <span className="pill">SQL: {fmtMs(fl07Feedback.elapsedMs)}</span>
                  )}
                </div>
              </div>
              <div style={{ fontSize: 13, marginTop: 4 }}>
                {fl07Feedback.ok
                  ? fl07Feedback.extra || 'Thao tác đã thực thi thành công trên cơ sở dữ liệu.'
                  : fl07Feedback.error?.message}
              </div>
            </div>
          )}

          {/* Create Branch Form */}
          <div className="card" style={{ borderTop: `3px solid ${PALETTE.jade}` }}>
            <h3>Tạo chi nhánh mới (<code>usp_ChiNhanh_TaoMoi</code>)</h3>
            <p className="sub">
              Tự động gán dịch vụ ban đầu và khởi tạo <code>TON_KHO = 0</code> cho mọi sản phẩm đang bán (BR 7) trong 1 giao dịch nguyên tử.
            </p>
            <form onSubmit={handleCreateBranch}>
              <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(160px, 1fr))', gap: 10 }}>
                <div>
                  <label style={labelStyle}>Mã chi nhánh *</label>
                  <input
                    style={inputStyle}
                    maxLength={4}
                    placeholder="VD: CN99"
                    value={createForm.maCN}
                    onChange={(e) => setCreateForm((p) => ({ ...p, maCN: e.target.value.toUpperCase() }))}
                  />
                </div>
                <div style={{ gridColumn: 'span 2' }}>
                  <label style={labelStyle}>Tên chi nhánh *</label>
                  <input
                    style={inputStyle}
                    placeholder="VD: FitLife Hub Thủ Đức"
                    value={createForm.tenCN}
                    onChange={(e) => setCreateForm((p) => ({ ...p, tenCN: e.target.value }))}
                  />
                </div>
                <div>
                  <label style={labelStyle}>Số điện thoại *</label>
                  <input
                    style={inputStyle}
                    placeholder="0901234567"
                    value={createForm.sdt}
                    onChange={(e) => setCreateForm((p) => ({ ...p, sdt: e.target.value }))}
                  />
                </div>
                <div style={{ gridColumn: 'span 2' }}>
                  <label style={labelStyle}>Địa chỉ *</label>
                  <input
                    style={inputStyle}
                    placeholder="VD: 123 Võ Văn Ngân, TP. Thủ Đức"
                    value={createForm.diaChi}
                    onChange={(e) => setCreateForm((p) => ({ ...p, diaChi: e.target.value }))}
                  />
                </div>
                <div>
                  <label style={labelStyle}>Giờ mở cửa</label>
                  <input
                    type="time"
                    style={inputStyle}
                    value={createForm.gioMoCua}
                    onChange={(e) => setCreateForm((p) => ({ ...p, gioMoCua: e.target.value }))}
                  />
                </div>
                <div>
                  <label style={labelStyle}>Giờ đóng cửa</label>
                  <input
                    type="time"
                    style={inputStyle}
                    value={createForm.gioDongCua}
                    onChange={(e) => setCreateForm((p) => ({ ...p, gioDongCua: e.target.value }))}
                  />
                </div>
                <div>
                  <label style={labelStyle}>Sức chứa tối đa</label>
                  <input
                    type="number"
                    min={1}
                    style={inputStyle}
                    value={createForm.sucChua}
                    onChange={(e) => setCreateForm((p) => ({ ...p, sucChua: e.target.value }))}
                  />
                </div>
              </div>

              <div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'center', gap: 12, marginTop: 12, paddingTop: 12, borderTop: `1px solid ${PALETTE.border}` }}>
                <div style={{ display: 'flex', flexWrap: 'wrap', alignItems: 'center', gap: 8 }}>
                  <span style={{ fontSize: 12, fontWeight: 700, color: PALETTE.forest }}>Dịch vụ ban đầu:</span>
                  {overview.services.map((s) => {
                    const checked = createForm.services.includes(s.maDV);
                    return (
                      <label
                        key={s.maDV}
                        style={{
                          display: 'inline-flex',
                          alignItems: 'center',
                          gap: 5,
                          padding: '4px 10px',
                          borderRadius: 999,
                          fontSize: 12,
                          cursor: 'pointer',
                          background: checked ? 'var(--ok-bg)' : PALETTE.surface2,
                          border: `1px solid ${checked ? PALETTE.jade : PALETTE.border}`,
                          color: checked ? 'var(--ok-text)' : 'var(--text-soft)',
                          fontWeight: 600,
                        }}
                      >
                        <input
                          type="checkbox"
                          checked={checked}
                          onChange={() => toggleCreateService(s.maDV)}
                          style={{ accentColor: PALETTE.jade }}
                        />
                        {s.maDV}
                      </label>
                    );
                  })}
                </div>

                <button type="submit" className="btn emerald" disabled={fl07Busy}>
                  {fl07Busy ? 'Đang tạo...' : '+ Tạo chi nhánh mới'}
                </button>
              </div>
            </form>
          </div>

          {/* Branch & Services Management Table */}
          <div className="card">
            <div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'center', gap: 8, marginBottom: 10 }}>
              <div>
                <h3>Danh sách chi nhánh & dịch vụ cung cấp (<code>usp_ChiNhanh_CapNhatThongTinVaDichVu</code>)</h3>
                <p className="sub" style={{ marginBottom: 0 }}>
                  Bấm <strong>×</strong> trên dịch vụ có cổng quét (nhãn <em>cổng</em>) để kiểm chứng chặn lỗi SQL <strong>#50005</strong>. Dịch vụ không có cổng/gói hiệu lực/lịch PT tương lai sẽ gỡ được.
                </p>
              </div>
              <button className="btn secondary sm" disabled={fl07Busy} onClick={() => loadOverview(mode)}>
                ↻ Làm mới danh sách
              </button>
            </div>

            <div className="table-wrap">
              <table>
                <thead>
                  <tr>
                    <th>Chi nhánh</th>
                    <th>Giờ & Sức chứa</th>
                    <th>Trạng thái</th>
                    <th style={{ minWidth: 300 }}>Dịch vụ & cổng quét</th>
                    <th>Thêm dịch vụ</th>
                    <th></th>
                  </tr>
                </thead>
                <tbody>
                  {overview.branches.map((b) => {
                    const offeredSet = new Set((b.services || []).map((s) => s.maDV));
                    const availableToAdd = overview.services.filter((s) => !offeredSet.has(s.maDV));
                    const pickedAdd = addSvcPick[b.maCN] || availableToAdd[0]?.maDV || '';
                    return (
                      <React.Fragment key={b.maCN}>
                        <tr>
                          <td>
                            <strong style={{ color: PALETTE.forest }}>{b.maCN}</strong> — {b.tenCN}
                            <div className="muted-text" style={{ fontSize: 11.5 }}>{b.sdt} · {b.diaChi}</div>
                          </td>
                          <td>
                            {b.gioMoCua}–{b.gioDongCua}
                            <div className="muted-text" style={{ fontSize: 11.5 }}>Sức chứa: {fmtNum(b.sucChua)}</div>
                          </td>
                          <td>
                            <span className={`pill ${statusPillClass(b.trangThai)}`}>{b.trangThai}</span>
                          </td>
                          <td style={{ whiteSpace: 'normal' }}>
                            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6 }}>
                              {(b.services || []).length === 0 && (
                                <span className="muted-text" style={{ fontSize: 12 }}>Chưa có dịch vụ</span>
                              )}
                              {(b.services || []).map((dv) => {
                                const hasGates = dv.gateCount > 0;
                                return (
                                  <span
                                    key={dv.maDV}
                                    className="pill"
                                    style={{
                                      background: hasGates ? 'var(--info-bg)' : 'var(--ok-bg)',
                                      borderColor: hasGates ? PALETTE.pebbleTeal : PALETTE.jade,
                                      color: hasGates ? 'var(--info-text)' : 'var(--ok-text)',
                                      paddingRight: 4,
                                    }}
                                    title={hasGates ? `Đang có ${dv.gateCount} cổng quét — gỡ sẽ bị chặn #50005` : 'Không có cổng quét tham chiếu'}
                                  >
                                    <strong>{dv.maDV}</strong>
                                    <span style={{ fontSize: 10.5, opacity: 0.85 }}>
                                      ({dv.gateCount} cổng)
                                    </span>
                                    <button
                                      type="button"
                                      disabled={fl07Busy}
                                      onClick={() => handleBranchServiceAction(b.maCN, 'REMOVE', dv.maDV)}
                                      style={{
                                        border: 'none',
                                        background: hasGates ? 'rgba(108, 132, 128, 0.2)' : 'rgba(123, 150, 105, 0.22)',
                                        color: 'inherit',
                                        borderRadius: '50%',
                                        width: 18,
                                        height: 18,
                                        lineHeight: '16px',
                                        textAlign: 'center',
                                        cursor: 'pointer',
                                        fontWeight: 800,
                                        fontSize: 12,
                                        padding: 0,
                                      }}
                                      aria-label={`Gỡ ${dv.maDV} khỏi ${b.maCN}`}
                                    >
                                      ×
                                    </button>
                                  </span>
                                );
                              })}
                            </div>
                          </td>
                          <td>
                            {availableToAdd.length > 0 ? (
                              <div style={{ display: 'flex', gap: 6, alignItems: 'center' }}>
                                <select
                                  style={{ ...inputStyle, width: 105, padding: '5px 8px', fontSize: 12 }}
                                  value={pickedAdd}
                                  onChange={(e) => setAddSvcPick((p) => ({ ...p, [b.maCN]: e.target.value }))}
                                >
                                  {availableToAdd.map((s) => (
                                    <option key={s.maDV} value={s.maDV}>{s.maDV}</option>
                                  ))}
                                </select>
                                <button
                                  type="button"
                                  className="btn secondary sm"
                                  disabled={fl07Busy}
                                  onClick={() => handleBranchServiceAction(b.maCN, 'ADD', pickedAdd)}
                                >
                                  + Thêm
                                </button>
                              </div>
                            ) : (
                              <span className="muted-text" style={{ fontSize: 11.5 }}>Đã đủ dịch vụ</span>
                            )}
                          </td>
                          <td>
                            <button
                              type="button"
                              className="btn secondary sm"
                              onClick={() => startEditBranch(b)}
                            >
                              {editingBranch === b.maCN ? 'Đóng' : 'Sửa'}
                            </button>
                          </td>
                        </tr>

                        {editingBranch === b.maCN && (
                          <tr style={{ background: PALETTE.surface2 }}>
                            <td colSpan={6} style={{ whiteSpace: 'normal', padding: 12 }}>
                              <form onSubmit={(e) => handleUpdateBranchInfo(e, b.maCN)} style={{ display: 'flex', flexWrap: 'wrap', gap: 8, alignItems: 'flex-end' }}>
                                <div style={{ flex: '2 1 200px' }}>
                                  <label style={labelStyle}>Địa chỉ ({b.maCN})</label>
                                  <input
                                    style={{ ...inputStyle, background: PALETTE.surface }}
                                    value={editForm.diaChi}
                                    onChange={(e) => setEditForm((p) => ({ ...p, diaChi: e.target.value }))}
                                  />
                                </div>
                                <div style={{ flex: '1 1 130px' }}>
                                  <label style={labelStyle}>SĐT</label>
                                  <input
                                    style={{ ...inputStyle, background: PALETTE.surface }}
                                    value={editForm.sdt}
                                    onChange={(e) => setEditForm((p) => ({ ...p, sdt: e.target.value }))}
                                  />
                                </div>
                                <div style={{ flex: '0 1 115px' }}>
                                  <label style={labelStyle}>Mở cửa</label>
                                  <input
                                    type="time"
                                    style={{ ...inputStyle, background: PALETTE.surface }}
                                    value={editForm.gioMoCua}
                                    onChange={(e) => setEditForm((p) => ({ ...p, gioMoCua: e.target.value }))}
                                  />
                                </div>
                                <div style={{ flex: '0 1 115px' }}>
                                  <label style={labelStyle}>Đóng cửa</label>
                                  <input
                                    type="time"
                                    style={{ ...inputStyle, background: PALETTE.surface }}
                                    value={editForm.gioDongCua}
                                    onChange={(e) => setEditForm((p) => ({ ...p, gioDongCua: e.target.value }))}
                                  />
                                </div>
                                <div style={{ flex: '0 1 100px' }}>
                                  <label style={labelStyle}>Sức chứa</label>
                                  <input
                                    type="number"
                                    min={1}
                                    style={{ ...inputStyle, background: PALETTE.surface }}
                                    value={editForm.sucChua}
                                    onChange={(e) => setEditForm((p) => ({ ...p, sucChua: e.target.value }))}
                                  />
                                </div>
                                <button type="submit" className="btn sm" disabled={fl07Busy}>
                                  Lưu
                                </button>
                              </form>
                            </td>
                          </tr>
                        )}
                      </React.Fragment>
                    );
                  })}
                </tbody>
              </table>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
