import React, { useState } from 'react';
import { apiRequest } from '../api';
import ResultPanel from '../components/ResultPanel';

export default function BenchmarkLabTab({ mode }) {
  const [busy, setBusy] = useState(false);
  const [resetMsg, setResetMsg] = useState(null);

  // KB1 Baseline vs Tuned comparison
  const [benchMaHV, setBenchMaHV] = useState('');
  const [compareResult, setCompareResult] = useState(null);

  // FL-08 Race test
  const [raceMaHV, setRaceMaHV] = useState('HV99990001');
  const [raceResult, setRaceResult] = useState(null);

  // Edge case quick runner
  const [edgeResult, setEdgeResult] = useState(null);

  async function handleResetFL08() {
    setBusy(true);
    setResetMsg(null);
    try {
      const r = await apiRequest('/api/system/reset-fl08', { method: 'POST', body: { both: true } });
      setResetMsg(r.ok ? `✓ ${r.message}` : `✗ ${r.error}`);
    } finally {
      setBusy(false);
    }
  }

  async function handleCompareKB1() {
    setBusy(true);
    try {
      const r = await apiRequest('/api/checkin/compare-kb1', {
        method: 'POST',
        body: { maHV: benchMaHV.trim(), maCN: 'CN01', maThietBi: 'TB0001', thoiGianVao: '2026-12-12T10:00:00' },
      });
      setCompareResult(r);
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
          branchA: { maCN: 'CN01', maThietBi: 'TB0001' },
          branchB: { maCN: 'CN02', maThietBi: 'TB0005' },
          thoiGianVao: '2026-12-12T10:00:00',
        },
      });
      setRaceResult(r);
    } finally {
      setBusy(false);
    }
  }

  async function runEdgeCase(label, payload) {
    setBusy(true);
    try {
      const r = await apiRequest('/api/checkin/vao-cong', {
        method: 'POST',
        body: { mode, ...payload },
      });
      setEdgeResult({ label, ...r });
    } finally {
      setBusy(false);
    }
  }

  return (
    <div>
      <div className="page-header">
        <div>
          <h2>Phòng Đo Hiệu Năng & Kiểm Thử (CSDLNC Demo Lab)</h2>
          <p>Tách riêng khỏi màn hình vận hành: dùng để trình chiếu Baseline vs Tuned, Race Test đồng thời và các ca biên FL-08</p>
        </div>
        <button className="btn amber" disabled={busy} onClick={handleResetFL08}>
          ↻ Reset Fixture FL-08 (cả 2 DB)
        </button>
      </div>

      {resetMsg && (
        <div className="card" style={{ marginBottom: 16, borderColor: '#166534', color: '#86efac', fontSize: 13 }}>
          {resetMsg}
        </div>
      )}

      <div className="workspace-grid">
        {/* Card 1: KB1 Baseline vs Tuned */}
        <div className="card">
          <h3>1. So sánh KB1: Baseline vs Tuned (IX_HOA_DON_MaHV_TrangThai)</h3>
          <p className="sub">
            Chạy cùng 1 lệnh <code>usp_CheckIn_VaoCong</code> trên <code>FitLifeHub</code> (0 IX_*) và <code>FitLifeHubPartitioned</code> (6 IX_*), sau đó tự dọn dòng thử để lặp lại nhiều lần.
          </p>
          <div className="search-row">
            <input
              value={benchMaHV}
              placeholder="Để trống = tự chọn hội viên hợp lệ chưa vào cổng (VD: HV00080000)"
              onChange={(e) => setBenchMaHV(e.target.value)}
            />
            <button className="btn" disabled={busy} onClick={handleCompareKB1}>
              Chạy so sánh
            </button>
          </div>

          {compareResult && compareResult.ok && (
            <div>
              <div style={{ fontSize: 12.5, color: '#94a3b8', marginBottom: 6 }}>
                Hội viên đo: <strong>{compareResult.maHV}</strong>
                {compareResult.savedMs != null && (
                  <> · Thời gian giảm thực tế: <strong style={{ color: '#4ade80' }}>-{compareResult.savedMs} ms</strong></>
                )}
              </div>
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
                        {item?.ok ? 'Thành công (đã dọn dòng thử)' : item?.error?.message}
                      </div>
                    </div>
                  );
                })}
              </div>
            </div>
          )}
        </div>

        {/* Card 2: FL-08 Race Test */}
        <div className="card">
          <h3>2. Race Test đồng thời liên chi nhánh (FL-08 / BR 48)</h3>
          <p className="sub">
            Bắn song song 2 request <code>usp_CheckIn_VaoCong</code> tại <code>CN01</code> và <code>CN02</code> cùng mili-giây trên DB <strong>{mode}</strong>. Bấm <em>Reset Fixture FL-08</em> trước mỗi lần chạy.
          </p>
          <div className="search-row">
            <input value={raceMaHV} onChange={(e) => setRaceMaHV(e.target.value)} />
            <button className="btn amber" disabled={busy} onClick={handleRaceTest}>
              Bắn 2 request đồng thời
            </button>
          </div>

          {raceResult && (
            <div className="result-box">
              <div className="metrics">
                <span className={`pill ${raceResult.invariantPassed ? 'ok' : 'err'}`}>
                  {raceResult.invariantPassed
                    ? `✓ PASS: Đúng ${raceResult.successCount}/2 phiên thành công`
                    : `✗ FAIL: ${raceResult.successCount}/2 thành công`}
                </span>
                <span className="pill">Tổng song song: {raceResult.totalElapsedMs} ms</span>
              </div>
              <div className="compare-grid">
                <div className="compare-card">
                  <strong>Phiên A (CN01 / TB0001)</strong>
                  <ResultPanel result={raceResult.sessionA} />
                </div>
                <div className="compare-card">
                  <strong>Phiên B (CN02 / TB0005)</strong>
                  <ResultPanel result={raceResult.sessionB} />
                </div>
              </div>
            </div>
          )}
        </div>
      </div>

      {/* Card 3: 1-Click FL-08 Business Rule Edge Cases */}
      <div className="card">
        <h3>3. Kiểm thử nhanh các ca biên nghiệp vụ (FL-08 trên DB {mode})</h3>
        <p className="sub">Bấm từng kịch bản mẫu sau khi Reset Fixture FL-08 để kiểm chứng mã lỗi SQL Server (`53002`, `53006`, `53008`)</p>
        <div className="btn-row">
          <button
            className="btn secondary"
            disabled={busy}
            onClick={() =>
              runEdgeCase('Hội viên bị khóa (kỳ vọng lỗi 53002)', {
                maHV: 'HV99990004',
                maCN: 'CN01',
                maThietBi: 'TB0001',
                thoiGianVao: '2026-12-12T10:00:00',
              })
            }
          >
            HV99990004 — Bị khóa (53002)
          </button>
          <button
            className="btn secondary"
            disabled={busy}
            onClick={() =>
              runEdgeCase('Vé SPA1 chỉ CN01 nhưng quẹt tại CN02 (kỳ vọng lỗi 53008)', {
                maHV: 'HV99990003',
                maCN: 'CN02',
                maThietBi: 'TB0008',
                thoiGianVao: '2026-12-12T10:00:00',
              })
            }
          >
            HV99990003 — SPA1 sai chi nhánh (53008)
          </button>
          <button
            className="btn secondary"
            disabled={busy}
            onClick={() =>
              runEdgeCase('Quẹt ngoài giờ mở cửa 03:00 (kỳ vọng lỗi 53006)', {
                maHV: 'HV99990001',
                maCN: 'CN01',
                maThietBi: 'TB0001',
                thoiGianVao: '2026-12-12T03:00:00',
              })
            }
          >
            HV99990001 — Ngoài giờ 03:00 (53006)
          </button>
        </div>
        {edgeResult && (
          <div style={{ marginTop: 10 }}>
            <div style={{ fontSize: 12.5, color: '#cbd5e1', marginBottom: 4 }}>
              Kịch bản: <strong>{edgeResult.label}</strong>
            </div>
            <ResultPanel result={edgeResult} />
          </div>
        )}
      </div>
    </div>
  );
}
