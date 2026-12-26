import React, { useState } from 'react';
import { apiRequest } from '../api';
import ResultPanel from '../components/ResultPanel';

export default function CheckInTab({ mode }) {
  const [busy, setBusy] = useState(false);
  const [resetMsg, setResetMsg] = useState(null);

  // KB1 form state
  const [maHV, setMaHV] = useState('HV99990001');
  const [maCN, setMaCN] = useState('CN01');
  const [maThietBi, setMaThietBi] = useState('TB0001');
  const [thoiGianVao, setThoiGianVao] = useState('2026-12-12T10:00:00');
  const [kb1Result, setKb1Result] = useState(null);
  const [compareResult, setCompareResult] = useState(null);

  // KB2 form state
  const [kb2MaHV, setKb2MaHV] = useState('HV99990002');
  const [kb2MaCI, setKb2MaCI] = useState('');
  const [thoiGianRa, setThoiGianRa] = useState('2026-12-12T11:00:00');
  const [kb2Result, setKb2Result] = useState(null);

  // Race test state
  const [raceMaHV, setRaceMaHV] = useState('HV99990001');
  const [gateA, setGateA] = useState('TB0001');
  const [gateB, setGateB] = useState('TB0005');
  const [raceResult, setRaceResult] = useState(null);

  async function handleResetFL08() {
    setBusy(true);
    setResetMsg(null);
    try {
      const r = await apiRequest('/api/system/reset-fl08', { method: 'POST', body: { both: true } });
      if (r.ok) {
        setMaHV('HV99990001');
        setKb2MaHV('HV99990002');
        setKb2MaCI('');
        setRaceMaHV('HV99990001');
      }
      setResetMsg(r.ok ? `✓ ${r.message}` : `✗ ${r.error}`);
    } finally {
      setBusy(false);
    }
  }

  async function handleLoadFixtures() {
    setBusy(true);
    try {
      const r = await apiRequest(`/api/checkin/fixtures?mode=${mode}`);
      if (r.ok && r.gates?.length) {
        const g1 = r.gates.find((g) => g.MaCN === 'CN01' && g.MaDV === 'GYM');
        const g2 = r.gates.find((g) => g.MaCN === 'CN02' && g.MaDV === 'GYM');
        if (g1) {
          setMaCN(g1.MaCN.trim());
          setMaThietBi(g1.MaThietBi.trim());
          setGateA(g1.MaThietBi.trim());
        }
        if (g2) setGateB(g2.MaThietBi.trim());
        if (r.openVisits?.[0]) {
          setKb2MaHV(r.openVisits[0].MaHV.trim());
        }
        setResetMsg(`✓ Đã nạp mã cổng từ ${r.database} (${g1?.MaThietBi?.trim() || 'TB0001'} / ${g2?.MaThietBi?.trim() || 'TB0005'}).`);
      }
    } finally {
      setBusy(false);
    }
  }

  async function handleKB1() {
    setBusy(true);
    setCompareResult(null);
    try {
      const r = await apiRequest('/api/checkin/vao-cong', {
        method: 'POST',
        body: { mode, maHV, maCN, maThietBi, thoiGianVao: thoiGianVao || null },
      });
      setKb1Result(r);
    } finally {
      setBusy(false);
    }
  }

  async function handleCompareKB1() {
    setBusy(true);
    setKb1Result(null);
    try {
      const r = await apiRequest('/api/checkin/compare-kb1', {
        method: 'POST',
        body: { maHV, maCN, maThietBi, thoiGianVao: thoiGianVao || '2026-12-12T10:00:00' },
      });
      setCompareResult(r);
    } finally {
      setBusy(false);
    }
  }

  async function handleTraLuotMo() {
    setBusy(true);
    try {
      const r = await apiRequest(`/api/checkin/luot-mo/${encodeURIComponent(kb2MaHV)}?mode=${mode}`);
      setKb2Result(r);
      if (r.ok && r.rows?.[0]?.MaCheckIn) {
        setKb2MaCI(r.rows[0].MaCheckIn.trim());
      }
    } finally {
      setBusy(false);
    }
  }

  async function handleCheckOut() {
    setBusy(true);
    try {
      const r = await apiRequest('/api/checkin/check-out', {
        method: 'POST',
        body: { mode, maHV: kb2MaHV, maCheckIn: kb2MaCI || null, thoiGianRa: thoiGianRa || null },
      });
      setKb2Result(r);
    } finally {
      setBusy(false);
    }
  }

  async function handleRaceTest() {
    setBusy(true);
    try {
      const r = await apiRequest('/api/checkin/race-test', {
        method: 'POST',
        body: {
          mode,
          maHV: raceMaHV,
          branchA: { maCN: 'CN01', maThietBi: gateA },
          branchB: { maCN: 'CN02', maThietBi: gateB },
          thoiGianVao: '2026-12-12T10:00:00',
        },
      });
      setRaceResult(r);
    } finally {
      setBusy(false);
    }
  }

  return (
    <div>
      {/* Quick fixture utility bar */}
      <div className="card" style={{ marginBottom: 16, display: 'flex', flexWrap: 'wrap', gap: 10, alignItems: 'center', justifyContent: 'space-between' }}>
        <div>
          <strong>Fixture demo nhanh (FL-08):</strong>{' '}
          <span style={{ color: '#94a3b8', fontSize: 13 }}>
            <code>HV99990001</code> (gói GYM chưa kích hoạt), <code>HV99990002</code> (lượt mở qua đêm), <code>HV99990003</code> (SPA1 chỉ CN01), <code>HV99990004</code> (bị khóa)
          </span>
          {resetMsg && <div style={{ fontSize: 12.5, marginTop: 4, color: '#86efac' }}>{resetMsg}</div>}
        </div>
        <div className="btn-row">
          <button className="btn secondary" disabled={busy} onClick={handleLoadFixtures}>
            Tải cổng quét từ DB
          </button>
          <button className="btn amber" disabled={busy} onClick={handleResetFL08}>
            Reset Fixture FL-08 (cả 2 DB)
          </button>
        </div>
      </div>

      <div className="grid-2">
        {/* Card 1: KB1 Gate Check-in */}
        <div className="card">
          <h2>KB1 — Quẹt thẻ vào cổng (usp_CheckIn_VaoCong)</h2>
          <p className="sub">Mục tiêu &lt; 50 ms · Khóa HOI_VIEN → GOI_DA_MUA → CHECK_IN · Tự kích hoạt gói / trừ lượt Spa.</p>
          <div className="form-grid">
            <div className="field">
              <label>Mã hội viên (MaHV)</label>
              <input value={maHV} onChange={(e) => setMaHV(e.target.value)} />
            </div>
            <div className="field">
              <label>Chi nhánh (MaCN)</label>
              <input value={maCN} onChange={(e) => setMaCN(e.target.value)} />
            </div>
            <div className="field">
              <label>Cổng quét (MaThietBi)</label>
              <input value={maThietBi} onChange={(e) => setMaThietBi(e.target.value)} />
            </div>
            <div className="field">
              <label>Thời gian vào (ISO)</label>
              <input value={thoiGianVao} onChange={(e) => setThoiGianVao(e.target.value)} />
            </div>
          </div>
          <div className="btn-row">
            <button className="btn" disabled={busy} onClick={handleKB1}>
              Quẹt thẻ vào cổng ({mode})
            </button>
            <button className="btn secondary" disabled={busy} onClick={handleCompareKB1}>
              So sánh Baseline vs Tuned
            </button>
          </div>

          <ResultPanel result={kb1Result} slaMs={50} />

          {compareResult && compareResult.ok && (
            <div className="compare-grid">
              {['baseline', 'tuned'].map((k) => {
                const item = compareResult[k]?.checkIn;
                const ms = item?.elapsedMs;
                return (
                  <div className="compare-card" key={k}>
                    <div style={{ fontSize: 12, color: '#94a3b8', textTransform: 'uppercase' }}>
                      {k} ({item?.database})
                    </div>
                    <div className="big-ms" style={{ color: ms < 50 ? '#4ade80' : '#fbbf24' }}>
                      {ms != null ? `${ms} ms` : 'ERR'}
                    </div>
                    <div style={{ fontSize: 12, color: item?.ok ? '#86efac' : '#fca5a5' }}>
                      {item?.ok ? 'Check-in + Check-out OK (đã dọn dòng thử)' : item?.error?.message}
                    </div>
                  </div>
                );
              })}
            </div>
          )}
        </div>

        {/* Card 2: KB2 Open Visit Lookup & Check-out */}
        <div className="card">
          <h2>KB2 — Tra lượt mở & Check-out</h2>
          <p className="sub">Seek global UX_CHECK_IN_LuotMo (0,02 MB) · Hỗ trợ đóng lượt qua đêm.</p>
          <div className="form-grid">
            <div className="field">
              <label>Mã hội viên (MaHV)</label>
              <input value={kb2MaHV} onChange={(e) => setKb2MaHV(e.target.value)} />
            </div>
            <div className="field">
              <label>Mã Check-in (tùy chọn)</label>
              <input value={kb2MaCI} placeholder="Tự tìm lượt mở" onChange={(e) => setKb2MaCI(e.target.value)} />
            </div>
            <div className="field" style={{ gridColumn: '1 / -1' }}>
              <label>Thời gian ra (ThoiGianRa)</label>
              <input value={thoiGianRa} onChange={(e) => setThoiGianRa(e.target.value)} />
            </div>
          </div>
          <div className="btn-row">
            <button className="btn secondary" disabled={busy} onClick={handleTraLuotMo}>
              Tra lượt mở (KB2a)
            </button>
            <button className="btn" disabled={busy} onClick={handleCheckOut}>
              Check-out đóng lượt (KB2b)
            </button>
          </div>
          <ResultPanel result={kb2Result} slaMs={50} />
        </div>
      </div>

      {/* Card 3: Concurrent Cross-Branch Race Test */}
      <div className="card">
        <h2>FL-08 Race Test — Quẹt đồng thời cùng lúc tại 2 chi nhánh (CN01 vs CN02)</h2>
        <p className="sub">
          Gửi song song 2 yêu cầu <code>usp_CheckIn_VaoCong</code> cùng mili-giây bằng <code>Promise.all</code>. Kỳ vọng: đúng <strong>1 phiên thành công</strong>, phiên còn lại bị chặn bởi khóa <code>HOI_VIEN</code> / <code>UX_CHECK_IN_LuotMo</code> (mã <code>53007</code> hoặc <code>2601</code>).
        </p>
        <div className="form-grid" style={{ gridTemplateColumns: 'repeat(3, minmax(0, 1fr))' }}>
          <div className="field">
            <label>Hội viên thử nghiệm</label>
            <input value={raceMaHV} onChange={(e) => setRaceMaHV(e.target.value)} />
          </div>
          <div className="field">
            <label>Cổng GYM tại CN01</label>
            <input value={gateA} onChange={(e) => setGateA(e.target.value)} />
          </div>
          <div className="field">
            <label>Cổng GYM tại CN02</label>
            <input value={gateB} onChange={(e) => setGateB(e.target.value)} />
          </div>
        </div>
        <button className="btn amber" disabled={busy} onClick={handleRaceTest}>
          Gửi 2 yêu cầu quẹt ĐỒNG THỜI ({mode})
        </button>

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
                <strong>Phiên A (CN01 / {gateA})</strong>
                <ResultPanel result={raceResult.sessionA} />
              </div>
              <div className="compare-card">
                <strong>Phiên B (CN02 / {gateB})</strong>
                <ResultPanel result={raceResult.sessionB} />
              </div>
            </div>
          </div>
        )}
      </div>
    </div>
  );
}
