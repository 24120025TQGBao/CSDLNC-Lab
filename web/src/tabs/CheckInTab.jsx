import React, { useEffect, useMemo, useState } from 'react';
import { apiRequest } from '../api';
import ResultPanel from '../components/ResultPanel';

function tierClass(tier) {
  if (tier === 'Platinum') return 'plat';
  if (tier === 'Gold') return 'gold';
  return '';
}

function fmtDate(v) {
  if (!v) return '—';
  return String(v).replace('T', ' ').slice(0, 19);
}

export default function CheckInTab({ mode }) {
  const [busy, setBusy] = useState(false);
  const [overview, setOverview] = useState(null);

  // Real member search + selected member detail
  const [searchQ, setSearchQ] = useState('');
  const [members, setMembers] = useState([]);
  const [selectedMaHV, setSelectedMaHV] = useState('');
  const [memberDetail, setMemberDetail] = useState(null);

  // Gate kiosk controls (populated from real CHI_NHANH & CONG_QUET)
  const [selectedBranch, setSelectedBranch] = useState('CN01');
  const [selectedGate, setSelectedGate] = useState('TB0001');
  const [scanTime, setScanTime] = useState('2026-12-12T10:00:00');
  const [scanResult, setScanResult] = useState(null);
  const [compareResult, setCompareResult] = useState(null);

  // Check-out feedback
  const [checkoutTime, setCheckoutTime] = useState('2026-12-12T11:00:00');
  const [checkoutFeedback, setCheckoutFeedback] = useState(null);

  // Demo / Race test drawer state
  const [resetMsg, setResetMsg] = useState(null);
  const [raceResult, setRaceResult] = useState(null);

  async function loadOverview() {
    const r = await apiRequest(`/api/checkin/overview?mode=${mode}`);
    if (r.ok) {
      setOverview(r);
      const firstBranch = r.branches?.[0]?.MaCN?.trim() || 'CN01';
      setSelectedBranch((prev) => (r.branches?.some((b) => b.MaCN.trim() === prev) ? prev : firstBranch));
    }
  }

  async function searchMembers(q = searchQ) {
    const r = await apiRequest(`/api/checkin/members?mode=${mode}&q=${encodeURIComponent(q)}`);
    if (r.ok) {
      setMembers(r.rows || []);
      if (!selectedMaHV && r.rows?.[0]) {
        selectMember(r.rows[0].MaHV.trim());
      }
    }
  }

  async function selectMember(maHV) {
    setSelectedMaHV(maHV);
    setScanResult(null);
    setCompareResult(null);
    const r = await apiRequest(`/api/checkin/members/${encodeURIComponent(maHV)}?mode=${mode}`);
    if (r.ok) setMemberDetail(r);
  }

  useEffect(() => {
    loadOverview();
    searchMembers(searchQ);
    if (selectedMaHV) selectMember(selectedMaHV);
  }, [mode]);

  const branchGates = useMemo(() => {
    const all = overview?.gates || [];
    return all.filter((g) => g.MaCN.trim() === selectedBranch);
  }, [overview, selectedBranch]);

  useEffect(() => {
    if (branchGates.length && !branchGates.some((g) => g.MaThietBi.trim() === selectedGate)) {
      setSelectedGate(branchGates[0].MaThietBi.trim());
    }
  }, [branchGates]);

  async function handleGateScan() {
    if (!selectedMaHV) return;
    setBusy(true);
    setCompareResult(null);
    try {
      const r = await apiRequest('/api/checkin/vao-cong', {
        method: 'POST',
        body: {
          mode,
          maHV: selectedMaHV,
          maCN: selectedBranch,
          maThietBi: selectedGate,
          thoiGianVao: scanTime || null,
        },
      });
      setScanResult(r);
      await Promise.all([loadOverview(), selectMember(selectedMaHV)]);
    } finally {
      setBusy(false);
    }
  }

  async function handleCompareScan() {
    if (!selectedMaHV) return;
    setBusy(true);
    setScanResult(null);
    try {
      const r = await apiRequest('/api/checkin/compare-kb1', {
        method: 'POST',
        body: {
          maHV: selectedMaHV,
          maCN: selectedBranch,
          maThietBi: selectedGate,
          thoiGianVao: scanTime || '2026-12-12T10:00:00',
        },
      });
      setCompareResult(r);
    } finally {
      setBusy(false);
    }
  }

  async function handleCheckOutRow(maHV, maCheckIn) {
    setBusy(true);
    try {
      const r = await apiRequest('/api/checkin/check-out', {
        method: 'POST',
        body: {
          mode,
          maHV: maHV.trim(),
          maCheckIn: maCheckIn.trim(),
          thoiGianRa: checkoutTime || null,
        },
      });
      setCheckoutFeedback(r);
      await loadOverview();
      if (selectedMaHV === maHV.trim()) await selectMember(selectedMaHV);
    } finally {
      setBusy(false);
    }
  }

  async function handleResetFL08() {
    setBusy(true);
    setResetMsg(null);
    try {
      const r = await apiRequest('/api/system/reset-fl08', { method: 'POST', body: { both: true } });
      setResetMsg(r.ok ? `✓ ${r.message}` : `✗ ${r.error}`);
      await loadOverview();
      await searchMembers('');
      setSearchQ('');
      await selectMember('HV99990001');
    } finally {
      setBusy(false);
    }
  }

  async function handleRaceTest() {
    setBusy(true);
    try {
      const g1 = overview?.gates?.find((g) => g.MaCN.trim() === 'CN01' && g.MaDV === 'GYM')?.MaThietBi?.trim() || 'TB0001';
      const g2 = overview?.gates?.find((g) => g.MaCN.trim() === 'CN02' && g.MaDV === 'GYM')?.MaThietBi?.trim() || 'TB0005';
      const targetHV = selectedMaHV || 'HV99990001';
      const r = await apiRequest('/api/checkin/race-test', {
        method: 'POST',
        body: {
          mode,
          maHV: targetHV,
          branchA: { maCN: 'CN01', maThietBi: g1 },
          branchB: { maCN: 'CN02', maThietBi: g2 },
          thoiGianVao: scanTime || '2026-12-12T10:00:00',
        },
      });
      setRaceResult(r);
      await loadOverview();
      if (selectedMaHV) await selectMember(selectedMaHV);
    } finally {
      setBusy(false);
    }
  }

  const stats = overview?.stats || {};
  const member = memberDetail?.member;
  const openVisits = overview?.openVisits || [];

  return (
    <div>
      <div className="page-header">
        <div>
          <h2>Cổng Kiểm soát Ra/Vào & Hội viên</h2>
          <p>Quẹt thẻ cổng (KB1), tra lượt đang mở & đóng lượt check-out (KB2) trực tiếp trên SQL Server</p>
        </div>
        <button className="btn secondary sm" disabled={busy} onClick={() => { loadOverview(); searchMembers(searchQ); }}>
          ↻ Làm mới dữ liệu
        </button>
      </div>

      {/* Live KPI row */}
      <div className="kpi-grid">
        <div className="kpi-card">
          <div className="kpi-label">Tổng hội viên</div>
          <div className="kpi-value">{stats.TotalMembers?.toLocaleString('vi-VN') ?? '—'}</div>
        </div>
        <div className="kpi-card">
          <div className="kpi-label">Đang tập tại chuỗi (lượt mở)</div>
          <div className="kpi-value" style={{ color: '#38bdf8' }}>{stats.OpenVisitsCount ?? '—'}</div>
        </div>
        <div className="kpi-card">
          <div className="kpi-label">Tổng lịch sử CHECK_IN</div>
          <div className="kpi-value">{stats.TotalCheckIns?.toLocaleString('vi-VN') ?? '—'}</div>
        </div>
        <div className="kpi-card">
          <div className="kpi-label">Chi nhánh hoạt động</div>
          <div className="kpi-value" style={{ color: '#4ade80' }}>{stats.ActiveBranches ?? '—'}</div>
        </div>
      </div>

      {/* Main 2-column workspace: Member lookup/card + Gate scanner */}
      <div className="workspace-grid">
        {/* Left: Member Search + Profile & Packages */}
        <div className="card">
          <h3>1. Tra cứu & Chọn Hội viên</h3>
          <p className="sub">Tìm theo Mã HV, Họ tên hoặc SĐT từ bảng <code>HOI_VIEN</code></p>

          <form
            className="search-row"
            onSubmit={(e) => {
              e.preventDefault();
              searchMembers(searchQ);
            }}
          >
            <input
              value={searchQ}
              placeholder="Nhập mã HV (VD: HV00000001), tên hoặc SĐT..."
              onChange={(e) => setSearchQ(e.target.value)}
            />
            <button className="btn secondary" type="submit" disabled={busy}>Tìm</button>
          </form>

          <div className="member-list">
            {members.map((m) => {
              const id = m.MaHV.trim();
              return (
                <div
                  key={id}
                  className={`member-row ${selectedMaHV === id ? 'selected' : ''}`}
                  onClick={() => selectMember(id)}
                >
                  <div>
                    <strong>{m.HoTen}</strong>{' '}
                    <span style={{ color: '#94a3b8', fontSize: 12 }}>({id} · {m.SDT})</span>
                  </div>
                  <div style={{ display: 'flex', gap: 6 }}>
                    <span className={`pill ${tierClass(m.HangHoiVien)}`}>{m.HangHoiVien}</span>
                    <span className={`pill ${m.TrangThai === 'Đang hoạt động' ? 'ok' : 'err'}`}>{m.TrangThai}</span>
                  </div>
                </div>
              );
            })}
          </div>

          {member && (
            <div className="profile-card">
              <div className="profile-top">
                <div>
                  <strong style={{ fontSize: 15 }}>{member.HoTen}</strong>
                  <div style={{ fontSize: 12, color: '#94a3b8' }}>
                    {member.MaHV.trim()} · {member.SDT} · {member.DiemHienCo} điểm
                  </div>
                </div>
                <div style={{ display: 'flex', gap: 6 }}>
                  <span className={`pill ${tierClass(member.HangHoiVien)}`}>{member.HangHoiVien}</span>
                  <span className={`pill ${memberDetail.openVisit ? 'warn' : 'ok'}`}>
                    {memberDetail.openVisit
                      ? `Đang ở ${memberDetail.openVisit.MaCN.trim()} (${memberDetail.openLookupMs} ms)`
                      : `Chưa vào cổng (${memberDetail.openLookupMs} ms)`}
                  </span>
                </div>
              </div>

              <div style={{ fontSize: 12, color: '#94a3b8', fontWeight: 600 }}>
                Gói dịch vụ đã mua ({memberDetail.packages?.length || 0}):
              </div>
              <div className="pkg-list">
                {(memberDetail.packages || []).slice(0, 4).map((p) => (
                  <div className="pkg-chip" key={p.MaGoiDaMua}>
                    <div>
                      <strong>{p.TenGoi}</strong> ({p.MaDV}) ·{' '}
                      <span style={{ color: '#94a3b8' }}>{p.MaCNApDung ? `Chỉ ${p.MaCNApDung.trim()}` : 'Toàn chuỗi'}</span>
                    </div>
                    <div style={{ display: 'flex', gap: 6, alignItems: 'center' }}>
                      {p.SoBuoiConLai != null && <span className="pill">Còn {p.SoBuoiConLai} buổi</span>}
                      <span className={`pill ${p.TrangThai === 'Đang hiệu lực' ? 'ok' : p.TrangThai === 'Chưa kích hoạt' ? 'warn' : ''}`}>
                        {p.TrangThai}
                      </span>
                    </div>
                  </div>
                ))}
                {(!memberDetail.packages || memberDetail.packages.length === 0) && (
                  <div style={{ fontSize: 12, color: '#94a3b8' }}>Hội viên chưa có gói dịch vụ nào.</div>
                )}
              </div>
            </div>
          )}
        </div>

        {/* Right: Turnstile Gate Kiosk (KB1) */}
        <div className="card">
          <h3>2. Cổng Quẹt Thẻ Vào Phòng (KB1)</h3>
          <p className="sub">Gọi <code>dbo.usp_CheckIn_VaoCong</code> · SLA kiểm soát cổng &lt; 50 ms</p>

          <div className="gate-grid">
            <div className="field">
              <label>Chi nhánh</label>
              <select value={selectedBranch} onChange={(e) => setSelectedBranch(e.target.value)}>
                {(overview?.branches || []).map((b) => (
                  <option key={b.MaCN} value={b.MaCN.trim()}>
                    {b.MaCN.trim()} — {b.TenCN}
                  </option>
                ))}
              </select>
            </div>
            <div className="field">
              <label>Thiết bị cổng quét</label>
              <select value={selectedGate} onChange={(e) => setSelectedGate(e.target.value)}>
                {branchGates.map((g) => (
                  <option key={g.MaThietBi} value={g.MaThietBi.trim()}>
                    {g.MaThietBi.trim()} ({g.TenDV} · {g.MaDV})
                  </option>
                ))}
              </select>
            </div>
            <div className="field" style={{ gridColumn: '1 / -1' }}>
              <label>Thời điểm quẹt (để trống = giờ hệ thống; mặc định mốc snapshot 2026-12-12)</label>
              <input value={scanTime} onChange={(e) => setScanTime(e.target.value)} />
            </div>
          </div>

          <div className="btn-row">
            <button className="btn emerald" disabled={busy || !selectedMaHV} onClick={handleGateScan}>
              Quẹt thẻ vào cổng ({selectedMaHV || 'chọn HV'})
            </button>
            <button className="btn secondary" disabled={busy || !selectedMaHV} onClick={handleCompareScan}>
              So sánh tốc độ Baseline vs Tuned
            </button>
          </div>

          {scanResult && (
            <div className={`kiosk-banner ${scanResult.ok ? 'granted' : 'denied'}`}>
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 6 }}>
                <strong style={{ fontSize: 15 }}>
                  {scanResult.ok ? '✓ MỜI VÀO — ACCESS GRANTED' : `✗ TỪ CHỐI — LỖI #${scanResult.error?.number || ''}`}
                </strong>
                <span className={`pill ${scanResult.elapsedMs < 50 ? 'ok' : 'warn'}`}>
                  SQL: {scanResult.elapsedMs} ms {scanResult.elapsedMs < 50 ? '(< 50 ms ✓)' : '(≥ 50 ms)'}
                </span>
              </div>
              {scanResult.ok && scanResult.rows?.[0] ? (
                <div style={{ fontSize: 13, color: '#cbd5e1' }}>
                  Mã lượt: <strong>{scanResult.rows[0].MaCheckIn}</strong> · Gói dùng:{' '}
                  <strong>{scanResult.rows[0].MaGoiDaMua}</strong> ({scanResult.rows[0].TrangThaiGoi}) · Giờ vào:{' '}
                  {fmtDate(scanResult.rows[0].ThoiGianVao)}
                </div>
              ) : (
                <div style={{ fontSize: 13, color: '#fecaca' }}>{scanResult.error?.message}</div>
              )}
            </div>
          )}

          {compareResult && compareResult.ok && (
            <div className="compare-grid">
              {['baseline', 'tuned'].map((k) => {
                const item = compareResult[k]?.checkIn;
                const ms = item?.elapsedMs;
                return (
                  <div className="compare-card" key={k}>
                    <div style={{ fontSize: 11.5, color: '#94a3b8', textTransform: 'uppercase' }}>
                      {k} ({item?.database})
                    </div>
                    <div className="big-ms" style={{ color: item?.ok && ms < 50 ? '#4ade80' : '#fbbf24' }}>
                      {ms != null ? `${ms} ms` : 'ERR'}
                    </div>
                    <div style={{ fontSize: 12, color: item?.ok ? '#86efac' : '#fca5a5' }}>
                      {item?.ok ? 'KB1 + KB2 thành công (đã dọn dòng thử)' : item?.error?.message}
                    </div>
                  </div>
                );
              })}
            </div>
          )}
        </div>
      </div>

      {/* Live Open Visits Table (KB2) */}
      <div className="card" style={{ marginBottom: 16 }}>
        <div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'center', gap: 10, marginBottom: 10 }}>
          <div>
            <h3>3. Hội viên đang tập trong hệ thống — Check-out (KB2)</h3>
            <p className="sub" style={{ marginBottom: 0 }}>
              Truy xuất qua <code>UX_CHECK_IN_LuotMo</code> · Bấm <strong>Check-out</strong> trực tiếp từng dòng (hỗ trợ cả lượt mở qua đêm)
            </p>
          </div>
          <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
            <label style={{ fontSize: 12, color: '#94a3b8' }}>Giờ ra:</label>
            <input
              style={{ width: 190, background: '#0d1526', border: '1px solid #26344d', color: '#f1f5f9', padding: '6px 8px', borderRadius: 7, fontSize: 12.5 }}
              value={checkoutTime}
              onChange={(e) => setCheckoutTime(e.target.value)}
            />
          </div>
        </div>

        <div className="table-wrap">
          <table>
            <thead>
              <tr>
                <th>Mã lượt</th>
                <th>Hội viên</th>
                <th>Hạng</th>
                <th>Chi nhánh</th>
                <th>Cổng / Dịch vụ</th>
                <th>Giờ vào</th>
                <th>Thao tác</th>
              </tr>
            </thead>
            <tbody>
              {openVisits.map((v) => (
                <tr key={v.MaCheckIn}>
                  <td><code>{v.MaCheckIn.trim()}</code></td>
                  <td><strong>{v.HoTen}</strong> <span style={{ color: '#94a3b8' }}>({v.MaHV.trim()})</span></td>
                  <td><span className={`pill ${tierClass(v.HangHoiVien)}`}>{v.HangHoiVien}</span></td>
                  <td>{v.MaCN.trim()} — {v.TenCN}</td>
                  <td>{v.MaThietBi.trim()} ({v.MaDV})</td>
                  <td>{fmtDate(v.ThoiGianVao)}</td>
                  <td>
                    <button
                      className="btn sm"
                      disabled={busy}
                      onClick={() => handleCheckOutRow(v.MaHV, v.MaCheckIn)}
                    >
                      Check-out
                    </button>
                  </td>
                </tr>
              ))}
              {openVisits.length === 0 && (
                <tr>
                  <td colSpan={7} style={{ color: '#94a3b8', textAlign: 'center', padding: 16 }}>
                    Hiện không có lượt check-in nào đang mở.
                  </td>
                </tr>
              )}
            </tbody>
          </table>
        </div>

        <ResultPanel result={checkoutFeedback} slaMs={50} />
      </div>

      {/* Collapsible Demo & Concurrency Lab Drawer (FL-08) */}
      <details className="demo-drawer">
        <summary>Công cụ Demo & Kiểm thử đồng thời (FL-08: Reset Fixture & Race Test 2 chi nhánh)</summary>
        <div style={{ marginTop: 12 }}>
          <p className="sub">
            Dùng để reset 4 hồ sơ mẫu <code>HV99990001..04</code> trên cả 2 DB hoặc bắn đồng thời 2 yêu cầu quẹt cổng tại <code>CN01</code> và <code>CN02</code> cho hội viên đang chọn (<code>{selectedMaHV || 'HV99990001'}</code>).
          </p>
          <div className="btn-row">
            <button className="btn amber" disabled={busy} onClick={handleResetFL08}>
              Reset Fixture FL-08 (cả 2 DB)
            </button>
            <button className="btn secondary" disabled={busy} onClick={handleRaceTest}>
              Chạy Race Test đồng thời CN01 vs CN02 ({selectedMaHV || 'HV99990001'})
            </button>
          </div>
          {resetMsg && <div style={{ fontSize: 12.5, marginTop: 8, color: '#86efac' }}>{resetMsg}</div>}

          {raceResult && (
            <div className="result-box">
              <div className="metrics">
                <span className={`pill ${raceResult.invariantPassed ? 'ok' : 'err'}`}>
                  {raceResult.invariantPassed
                    ? `✓ PASS: Tối đa 1 lượt mở (${raceResult.successCount}/2 thành công)`
                    : `✗ FAIL: ${raceResult.successCount}/2 thành công`}
                </span>
                <span className="pill">Tổng thời gian song song: {raceResult.totalElapsedMs} ms</span>
              </div>
              <div className="compare-grid">
                <div className="compare-card">
                  <strong>Phiên A (CN01)</strong>
                  <ResultPanel result={raceResult.sessionA} />
                </div>
                <div className="compare-card">
                  <strong>Phiên B (CN02)</strong>
                  <ResultPanel result={raceResult.sessionB} />
                </div>
              </div>
            </div>
          )}
        </div>
      </details>
    </div>
  );
}
