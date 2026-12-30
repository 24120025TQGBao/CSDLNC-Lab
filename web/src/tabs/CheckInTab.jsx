import React, { useEffect, useMemo, useRef, useState } from 'react';
import { apiRequest } from '../api';

function tierClass(tier) {
  if (tier === 'Platinum') return 'plat';
  if (tier === 'Gold') return 'gold';
  return '';
}

function fmtTime(v) {
  if (!v) return '—';
  return String(v).replace('T', ' ').slice(0, 19);
}

function parseWallUtcMs(v) {
  if (!v) return NaN;
  const iso = `${String(v).trim().replace(' ', 'T').replace(/(\.\d+)?Z$/, '')}Z`;
  return Date.parse(iso);
}

export default function CheckInTab({ mode }) {
  const [busy, setBusy] = useState(false);
  const [overview, setOverview] = useState(null);

  // Pinned station config (pick once at start of shift)
  const [branch, setBranch] = useState('CN01');
  const [gate, setGate] = useState('TB0001');
  const [intent, setIntent] = useState('auto'); // 'auto' | 'in'
  const [clock, setClock] = useState('2026-12-12T10:00:00');
  const [scopeFilter, setScopeFilter] = useState('all'); // 'branch' | 'all'

  // Single unified turnstile input + autocomplete
  const [inputVal, setInputVal] = useState('');
  const [suggestions, setSuggestions] = useState([]);
  const [showSuggest, setShowSuggest] = useState(false);
  const inputRef = useRef(null);

  // Latest kiosk scan feedback + active member detail + live feed
  const [lastScan, setLastScan] = useState(null);
  const [activeMember, setActiveMember] = useState(null);
  const [feed, setFeed] = useState([]);

  async function refreshOverview(targetScope = scopeFilter, targetBranch = branch) {
    const qBranch = targetScope === 'branch' ? targetBranch : '';
    const r = await apiRequest(`/api/checkin/overview?mode=${mode}&maCN=${encodeURIComponent(qBranch)}`);
    if (r.ok) {
      setOverview(r);
      if (r.branches?.length && !r.branches.some((b) => b.MaCN.trim() === targetBranch)) {
        setBranch(r.branches[0].MaCN.trim());
      }
    }
  }

  useEffect(() => {
    refreshOverview(scopeFilter, branch);
  }, [mode, scopeFilter, branch]);

  const branchGates = useMemo(() => {
    return (overview?.gates || []).filter((g) => g.MaCN.trim() === branch);
  }, [overview, branch]);

  useEffect(() => {
    if (branchGates.length && !branchGates.some((g) => g.MaThietBi.trim() === gate)) {
      setGate(branchGates[0].MaThietBi.trim());
    }
  }, [branchGates]);

  // Debounced member autocomplete
  useEffect(() => {
    const q = inputVal.trim();
    if (!q || !showSuggest) {
      setSuggestions([]);
      return;
    }
    const t = setTimeout(async () => {
      const r = await apiRequest(`/api/checkin/members?mode=${mode}&q=${encodeURIComponent(q)}`);
      if (r.ok) setSuggestions(r.rows || []);
    }, 150);
    return () => clearTimeout(t);
  }, [inputVal, mode, showSuggest]);

  async function loadMemberCard(maHV) {
    const r = await apiRequest(`/api/checkin/members/${encodeURIComponent(maHV)}?mode=${mode}`);
    if (r.ok) {
      setActiveMember(r);
    } else if (r.httpStatus === 404) {
      setActiveMember(null);
    }
  }

  async function triggerScan(identifierToScan, overrideIntent = intent) {
    const id = String(identifierToScan || inputVal).trim();
    if (!id) return;
    setBusy(true);
    setShowSuggest(false);
    try {
      const r = await apiRequest('/api/checkin/scan', {
        method: 'POST',
        body: {
          mode,
          identifier: id,
          maCN: branch,
          maThietBi: gate,
          intent: overrideIntent,
          scanTime: clock || null,
        },
      });
      setLastScan(r);
      setFeed((prev) => [
        {
          id: `${Date.now()}-${Math.random()}`,
          at: new Date().toLocaleTimeString('vi-VN'),
          maHV: r.maHV || id,
          hoTen: r.member?.HoTen || '—',
          action: r.action,
          ok: r.ok,
          elapsedMs: r.elapsedMs,
          detail: r.ok
            ? r.action === 'in'
              ? `Vào ${branch}/${gate}`
              : `Check-out thành công`
            : `#${r.error?.number || ''} ${r.error?.message || ''}`,
        },
        ...prev.slice(0, 14),
      ]);

      if (r.maHV) {
        loadMemberCard(r.maHV);
      }
      await refreshOverview(scopeFilter, branch);
      setInputVal('');
      inputRef.current?.focus();
    } finally {
      setBusy(false);
    }
  }

  async function handleQuickCheckOut(visit) {
    setBusy(true);
    try {
      // Ensure checkout time >= ThoiGianVao using timezone-neutral wall-clock comparison
      let outTime = clock || '2026-12-12T11:00:00';
      const inMs = parseWallUtcMs(visit.ThoiGianVao);
      const outMs = parseWallUtcMs(outTime);
      if (Number.isFinite(inMs) && (!Number.isFinite(outMs) || outMs < inMs)) {
        outTime = new Date(inMs + 60 * 60 * 1000).toISOString().slice(0, 19);
      }
      const r = await apiRequest('/api/checkin/check-out', {
        method: 'POST',
        body: {
          mode,
          maHV: visit.MaHV.trim(),
          maCheckIn: visit.MaCheckIn.trim(),
          thoiGianRa: outTime,
        },
      });
      setLastScan({
        ...r,
        action: 'out',
        maHV: visit.MaHV.trim(),
        member: { HoTen: visit.HoTen, HangHoiVien: visit.HangHoiVien },
      });
      setFeed((prev) => [
        {
          id: `${Date.now()}-${Math.random()}`,
          at: new Date().toLocaleTimeString('vi-VN'),
          maHV: visit.MaHV.trim(),
          hoTen: visit.HoTen,
          action: 'out',
          ok: r.ok,
          elapsedMs: r.elapsedMs,
          detail: r.ok ? `Check-out từ ${visit.MaCN.trim()}` : `#${r.error?.number} ${r.error?.message}`,
        },
        ...prev.slice(0, 14),
      ]);
      await refreshOverview(scopeFilter, branch);
      loadMemberCard(visit.MaHV.trim());
    } finally {
      setBusy(false);
    }
  }

  const stats = overview?.stats || {};
  const openVisits = overview?.openVisits || [];

  return (
    <div>
      {/* Top Station Bar — set once for your reception desk */}
      <div className="station-bar">
        <div className="station-group">
          <span className="station-label">Trạm đang trực:</span>
          <select value={branch} onChange={(e) => setBranch(e.target.value)}>
            {(overview?.branches || []).map((b) => (
              <option key={b.MaCN} value={b.MaCN.trim()}>
                {b.MaCN.trim()} — {b.TenCN}
              </option>
            ))}
          </select>
          <select value={gate} onChange={(e) => setGate(e.target.value)}>
            {branchGates.map((g) => (
              <option key={g.MaThietBi} value={g.MaThietBi.trim()}>
                Cổng {g.MaThietBi.trim()} · {g.TenDV}
              </option>
            ))}
          </select>
        </div>

        <div className="station-group">
          <div className="seg-toggle">
            <button
              className={intent === 'auto' ? 'active' : ''}
              onClick={() => setIntent('auto')}
              title="Tự kiểm tra lượt mở: chưa vào thì Check-in, đang ở trong thì Check-out"
            >
              Tự động Vào / Ra
            </button>
            <button
              className={intent === 'in' ? 'active' : ''}
              onClick={() => setIntent('in')}
              title="Luôn gọi cổng vào KB1 (dùng để kiểm chứng chặn quẹt trùng 53007)"
            >
              Chỉ cổng Vào (KB1)
            </button>
          </div>
          <input
            className="clock-input"
            value={clock}
            onChange={(e) => setClock(e.target.value)}
            title="Mốc thời gian quẹt (mặc định mốc dữ liệu 2026-12-12)"
          />
        </div>
      </div>

      {/* Hero Turnstile Scanner */}
      <div className="scanner-hero">
        <div className="scanner-top">
          <div>
            <h2>Quầy Check-in / Check-out</h2>
            <p>Quẹt thẻ, nhập Mã hội viên hoặc SĐT rồi nhấn <strong>Enter</strong> — hệ thống tự xử lý qua Stored Procedure.</p>
          </div>
          <div className="mini-stats">
            <div className="mini-stat">
              <span>Đang tập</span>
              <strong className="stat-accent">{stats.OpenVisitsCount ?? '—'}</strong>
            </div>
            <div className="mini-stat">
              <span>Hội viên</span>
              <strong>{stats.TotalMembers?.toLocaleString('vi-VN') ?? '—'}</strong>
            </div>
            <div className="mini-stat">
              <span>Lượt CHECK_IN</span>
              <strong>{stats.TotalCheckIns?.toLocaleString('vi-VN') ?? '—'}</strong>
            </div>
          </div>
        </div>

        <form
          className="scan-form"
          onSubmit={(e) => {
            e.preventDefault();
            triggerScan(inputVal);
          }}
        >
          <div className="scan-input-wrap">
            <input
              ref={inputRef}
              className="scan-input"
              value={inputVal}
              placeholder="Quẹt thẻ hoặc gõ Mã HV (VD: HV00080000), Tên hoặc SĐT..."
              onFocus={() => setShowSuggest(true)}
              onChange={(e) => {
                setInputVal(e.target.value);
                setShowSuggest(true);
              }}
              autoComplete="off"
            />
            {showSuggest && suggestions.length > 0 && (
              <div className="suggest-menu">
                {suggestions.map((m) => {
                  const id = m.MaHV.trim();
                  return (
                    <button
                      type="button"
                      key={id}
                      className="suggest-item"
                      onClick={() => triggerScan(id)}
                    >
                      <div>
                        <strong>{m.HoTen}</strong>{' '}
                        <span className="muted-text">({id} · {m.SDT})</span>
                      </div>
                      <div style={{ display: 'flex', gap: 6 }}>
                        <span className={`pill ${tierClass(m.HangHoiVien)}`}>{m.HangHoiVien}</span>
                        {m.IsInside === 1 ? (
                          <span className="pill warn">Đang trong phòng → Ra</span>
                        ) : (
                          <span className="pill ok">Sẵn sàng → Vào</span>
                        )}
                      </div>
                    </button>
                  );
                })}
              </div>
            )}
          </div>
          <button className="btn emerald scan-submit" type="submit" disabled={busy || !inputVal.trim()}>
            {intent === 'auto' ? 'Quẹt thẻ (Vào / Ra)' : 'Quẹt vào cổng'}
          </button>
        </form>

        {/* Big clear Turnstile Outcome Display */}
        {lastScan && (
          <div
            className={`turnstile-result ${
              !lastScan.ok ? 'denied' : lastScan.action === 'out' ? 'checked-out' : 'granted'
            }`}
          >
            <div className="turnstile-head">
              <div style={{ display: 'flex', alignItems: 'center', gap: 10, flexWrap: 'wrap' }}>
                <span className="turnstile-badge">
                  {!lastScan.ok
                    ? `✗ TỪ CHỐI #${lastScan.error?.number || ''}`
                    : lastScan.action === 'out'
                      ? '← CHECK-OUT THÀNH CÔNG'
                      : '✓ MỜI VÀO — CHECK-IN'}
                </span>
                <strong style={{ fontSize: 16 }}>
                  {lastScan.member?.HoTen || lastScan.maHV}
                </strong>
                {lastScan.member?.HangHoiVien && (
                  <span className={`pill ${tierClass(lastScan.member.HangHoiVien)}`}>
                    {lastScan.member.HangHoiVien}
                  </span>
                )}
              </div>
              <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap' }}>
                <span className={`pill ${lastScan.elapsedMs < 50 ? 'ok' : 'warn'}`}>
                  SQL: <strong>{lastScan.elapsedMs} ms</strong>
                  {lastScan.elapsedMs < 50 ? ' (< 50 ms ✓)' : ''}
                </span>
                <span className="pill">{lastScan.database}</span>
              </div>
            </div>

            {lastScan.ok && lastScan.rows?.[0] ? (
              <div className="turnstile-meta">
                <span>Mã lượt: <strong>{lastScan.rows[0].MaCheckIn}</strong></span>
                <span>Cổng: <strong>{lastScan.rows[0].MaCN?.trim()}/{lastScan.rows[0].MaThietBi?.trim()}</strong></span>
                <span>Gói: <strong>{lastScan.rows[0].MaGoiDaMua}</strong></span>
                {lastScan.action === 'in' ? (
                  <>
                    <span>Giờ vào: {fmtTime(lastScan.rows[0].ThoiGianVao)}</span>
                    {lastScan.rows[0].SoBuoiConLai != null && (
                      <span>Buổi còn lại: <strong>{lastScan.rows[0].SoBuoiConLai}</strong></span>
                    )}
                  </>
                ) : (
                  <span>Giờ ra: <strong>{fmtTime(lastScan.rows[0].ThoiGianRa)}</strong></span>
                )}
              </div>
            ) : (
              <div className="turnstile-err-msg">
                {lastScan.error?.message}
              </div>
            )}
          </div>
        )}
      </div>

      {/* Bottom 2-column Live Operations: Currently Inside + Member Packages / Feed */}
      <div className="ops-grid">
        {/* Left: Live Inside Table */}
        <div className="card">
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 8, marginBottom: 12, flexWrap: 'wrap' }}>
            <div>
              <h3>Đang tập trong phòng ({openVisits.length})</h3>
              <p className="sub" style={{ marginBottom: 0 }}>Lượt đang mở (<code>ThoiGianRa IS NULL</code>) · Bấm Check-out ngay khi khách ra</p>
            </div>
            <div className="seg-toggle">
              <button className={scopeFilter === 'branch' ? 'active' : ''} onClick={() => setScopeFilter('branch')}>
                Riêng {branch}
              </button>
              <button className={scopeFilter === 'all' ? 'active' : ''} onClick={() => setScopeFilter('all')}>
                Toàn chuỗi
              </button>
            </div>
          </div>

          <div className="table-wrap">
            <table>
              <thead>
                <tr>
                  <th>Hội viên</th>
                  <th>Chi nhánh / Cổng</th>
                  <th>Giờ vào</th>
                  <th></th>
                </tr>
              </thead>
              <tbody>
                {openVisits.map((v) => (
                  <tr key={v.MaCheckIn}>
                    <td>
                      <button
                        type="button"
                        className="link-btn"
                        onClick={() => loadMemberCard(v.MaHV.trim())}
                      >
                        <strong>{v.HoTen}</strong>
                      </button>
                      <div className="muted-text" style={{ fontSize: 11.5 }}>
                        {v.MaHV.trim()} · {v.HangHoiVien}
                      </div>
                    </td>
                    <td>
                      {v.MaCN.trim()} · {v.MaThietBi.trim()} ({v.MaDV})
                    </td>
                    <td>{fmtTime(v.ThoiGianVao)}</td>
                    <td style={{ textAlign: 'right' }}>
                      <button
                        className="btn secondary sm"
                        disabled={busy}
                        onClick={() => handleQuickCheckOut(v)}
                      >
                        Check-out
                      </button>
                    </td>
                  </tr>
                ))}
                {openVisits.length === 0 && (
                  <tr>
                    <td colSpan={4} className="muted-text" style={{ textAlign: 'center', padding: 18 }}>
                      Không có lượt mở nào ở bộ lọc này.
                    </td>
                  </tr>
                )}
              </tbody>
            </table>
          </div>
        </div>

        {/* Right: Active Member Package Summary + Recent Gate Log */}
        <div style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
          {activeMember?.member && (
            <div className="card">
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 8 }}>
                <div>
                  <h3>{activeMember.member.HoTen}</h3>
                  <div className="muted-text" style={{ fontSize: 12 }}>
                    {activeMember.member.MaHV.trim()} · {activeMember.member.SDT} · {activeMember.member.DiemHienCo} điểm
                  </div>
                </div>
                <span className={`pill ${activeMember.member.TrangThai === 'Đang hoạt động' ? 'ok' : 'err'}`}>
                  {activeMember.member.TrangThai}
                </span>
              </div>
              <div className="pkg-list">
                {(activeMember.packages || []).slice(0, 4).map((p) => (
                  <div className="pkg-chip" key={p.MaGoiDaMua}>
                    <div>
                      <strong>{p.TenGoi}</strong> ({p.MaDV}) ·{' '}
                      <span className="muted-text">{p.MaCNApDung ? `Chỉ ${p.MaCNApDung.trim()}` : 'Toàn chuỗi'}</span>
                    </div>
                    <div style={{ display: 'flex', gap: 6 }}>
                      {p.SoBuoiConLai != null && <span className="pill">Còn {p.SoBuoiConLai}b</span>}
                      <span className={`pill ${p.TrangThai === 'Đang hiệu lực' ? 'ok' : p.TrangThai === 'Chưa kích hoạt' ? 'warn' : ''}`}>
                        {p.TrangThai}
                      </span>
                    </div>
                  </div>
                ))}
              </div>
            </div>
          )}

          <div className="card">
            <h3>Nhật ký quẹt cổng phiên này</h3>
            <p className="sub">Ghi nhận các thao tác vừa thực hiện kèm thời gian SQL (ms)</p>
            {feed.length === 0 ? (
              <div className="muted-text" style={{ fontSize: 13 }}>Chưa có lượt quẹt nào trong phiên.</div>
            ) : (
              <div className="feed-list">
                {feed.map((f) => (
                  <div className="feed-item" key={f.id}>
                    <div>
                      <span className={`pill ${!f.ok ? 'err' : f.action === 'out' ? 'plat' : 'ok'}`}>
                        {!f.ok ? 'TỪ CHỐI' : f.action === 'out' ? 'RA' : 'VÀO'}
                      </span>{' '}
                      <strong>{f.hoTen}</strong> <span className="muted-text" style={{ fontSize: 12 }}>({f.maHV})</span>
                      <div className="muted-text" style={{ fontSize: 12, marginTop: 2 }}>{f.detail}</div>
                    </div>
                    <div style={{ textAlign: 'right', fontSize: 12 }}>
                      <strong>{f.elapsedMs} ms</strong>
                      <div className="muted-text">{f.at}</div>
                    </div>
                  </div>
                ))}
              </div>
            )}
          </div>
        </div>
      </div>
    </div>
  );
}
