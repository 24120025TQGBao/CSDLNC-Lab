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

  // CRUD Write-Penalty vs Read-Gain benchmark
  const [batchSize, setBatchSize] = useState(500);
  const [crudBench, setCrudBench] = useState(null);
  const [crudError, setCrudError] = useState(null);

  async function handleResetFL08() {
    setBusy(true);
    setResetMsg(null);
    try {
      const r = await apiRequest('/api/system/reset-fl08', { method: 'POST', body: { both: true } });
      setResetMsg(r.ok ? `✓ ${r.message}` : `✗ ${r.error?.message || r.error}`);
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
          branchB: { maCN: 'CN02', maThietBi: 'TB0001' },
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

  async function handleCrudOverhead() {
    setBusy(true);
    setCrudError(null);
    try {
      const r = await apiRequest('/api/system/compare-crud-overhead', {
        method: 'POST',
        body: { batchSize },
      });
      if (r.ok) {
        setCrudBench(r);
      } else {
        setCrudError(r.error?.message || 'Lỗi đo Write Penalty');
      }
    } finally {
      setBusy(false);
    }
  }

  function formatNum(v) {
    return Number(v || 0).toLocaleString('vi-VN');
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
        <div className="card card-notice-ok">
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
              <div className="muted-text" style={{ fontSize: 12.5, marginBottom: 6 }}>
                Hội viên đo: <strong>{compareResult.maHV}</strong>
                {compareResult.savedMs != null && (
                  Number(compareResult.savedMs) >= 0
                    ? <> · Thời gian giảm thực tế: <strong className="ok-text">-{compareResult.savedMs} ms</strong></>
                    : <> · Chênh lệch thực tế: <strong className="warn-text">+{Math.abs(Number(compareResult.savedMs)).toFixed(2)} ms</strong></>
                )}
              </div>
              <div className="compare-grid">
                {['baseline', 'tuned'].map((k) => {
                  const item = compareResult[k]?.checkIn;
                  const ms = item?.elapsedMs;
                  return (
                    <div className="compare-card" key={k}>
                      <div className="muted-text" style={{ fontSize: 11.5, textTransform: 'uppercase' }}>
                        {k} ({item?.database})
                      </div>
                      <div className={`big-ms ${item?.ok && ms < 50 ? 'ok-text' : 'warn-text'}`}>
                        {ms != null ? `${ms} ms` : 'ERR'}
                      </div>
                      <div className={item?.ok ? 'ok-text' : 'err-text'} style={{ fontSize: 12 }}>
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
                  <strong>Phiên B (CN02 / TB0001)</strong>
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
                maThietBi: 'TB0004',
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
            <div className="soft-text" style={{ fontSize: 12.5, marginBottom: 4 }}>
              Kịch bản: <strong>{edgeResult.label}</strong>
            </div>
            <ResultPanel result={edgeResult} />
          </div>
        )}
      </div>

      {/* Card 4: CRUD Write-Penalty vs Read-Gain Benchmark */}
      <div className="card" style={{ marginTop: 16 }}>
        <div className="page-header" style={{ marginBottom: 10 }}>
          <div>
            <h3>4. Đo Chi Phí Mất Mát Trên CRUD (Write Penalty) vs. Lợi Ích Đọc (Read Gain)</h3>
            <p className="sub" style={{ marginBottom: 0 }}>
              Chạy cùng lô <code>INSERT / UPDATE / DELETE</code> trong <code>BEGIN TRAN ... ROLLBACK</code> (0 dòng bị thay đổi thật) trên{' '}
              <code>FitLifeHub</code> (0 <code>IX_*</code>) và <code>FitLifeHubPartitioned</code> (6 <code>IX_*</code> + Partition) để đo chính xác tổn thất bảo trì chỉ mục.
            </p>
          </div>
          <div style={{ display: 'flex', alignItems: 'center', gap: 10, flexWrap: 'wrap' }}>
            <div className="seg-toggle" role="group" aria-label="Batch size">
              {[100, 500, 1000].map((n) => (
                <button
                  key={n}
                  type="button"
                  className={batchSize === n ? 'active' : ''}
                  disabled={busy}
                  onClick={() => setBatchSize(n)}
                >
                  {n} dòng
                </button>
              ))}
            </div>
            <button className="btn emerald" disabled={busy} onClick={handleCrudOverhead}>
              Chạy đo Write Penalty ({batchSize} dòng)
            </button>
          </div>
        </div>

        {crudError && <div className="error-banner">{crudError}</div>}

        {crudBench && (
          <div style={{ marginTop: 12 }}>
            <div className="metrics">
              <span className="pill">Baseline: {crudBench.baselineDb} (0 IX_*)</span>
              <span className="pill ok">Tuned: {crudBench.tunedDb} (6 IX_* + Partition)</span>
              <span className="pill">Cỡ lô ghi: {formatNum(crudBench.batchSize)} dòng / phép đo (rolled back)</span>
            </div>

            <div className="soft-text" style={{ fontSize: 13, fontWeight: 700, margin: '10px 0 6px' }}>
              A. Tổn thất bảo trì chỉ mục trên các thao tác ghi CRUD (INSERT / UPDATE / DELETE)
            </div>
            <div className="table-wrap">
              <table>
                <thead>
                  <tr>
                    <th>CRUD</th>
                    <th>Bảng &amp; kịch bản</th>
                    <th>Index chịu tác động</th>
                    <th>Baseline LR</th>
                    <th>Tuned LR</th>
                    <th>Chênh lệch LR (mỗi dòng)</th>
                    <th>Thời gian (ms)</th>
                  </tr>
                </thead>
                <tbody>
                  {crudBench.writeProbes.map((p) => {
                    const isZeroLoss = Math.abs(p.delta.perRowLR) < 0.1;
                    const pillCls = isZeroLoss ? 'ok' : p.delta.pctLR > 100 ? 'err' : 'warn';
                    const sign = p.delta.logicalReads > 0 ? '+' : '';
                    return (
                      <tr key={p.probeKey}>
                        <td>
                          <span className="pill">{p.opType}</span>
                        </td>
                        <td style={{ whiteSpace: 'normal', minWidth: 220 }}>
                          <strong>{p.tableName}</strong>
                          <div className="muted-text" style={{ fontSize: 11.5 }}>{p.description}</div>
                        </td>
                        <td><code>{p.indexTarget}</code></td>
                        <td>{formatNum(p.baseline.logicalReads)}</td>
                        <td>{formatNum(p.tuned.logicalReads)}</td>
                        <td>
                          <span className={`pill ${pillCls}`}>
                            {sign}{formatNum(p.delta.logicalReads)} LR ({sign}{p.delta.pctLR}% · {sign}{p.delta.perRowLR}/dòng)
                          </span>
                        </td>
                        <td>
                          {p.baseline.elapsedMs.toFixed(1)} → <strong>{p.tuned.elapsedMs.toFixed(1)}</strong> ms
                        </td>
                      </tr>
                    );
                  })}
                </tbody>
              </table>
            </div>
            <div className="muted-text" style={{ fontSize: 11.5, marginTop: 6 }}>
              <strong>Ghi chú đo đạc:</strong> <code>Logical Reads</code> là chỉ số định lượng chính xác (<code>SYSDATETIME()</code> trên SQL Server Linux/Docker có bước lượng tử ~4 ms).
              Trên lô <code>UPDATE CHECK_IN.ThoiGianRa</code> nhiều dòng, SQL Server chuyển sang <em>Wide Update Plan</em> kèm <code>Worktable</code> spool; ở OLTP thực tế (1 lượt check-out/lần), <code>I2</code> chỉ tăng đúng <code>+3 LR</code> (<code>3 → 6 LR</code>, <code>0</code> Worktable).
            </div>

            <div className="soft-text" style={{ fontSize: 13, fontWeight: 700, margin: '14px 0 6px' }}>
              B. Đối chiếu lợi ích truy vấn đọc (1 lượt SELECT trên đúng các bảng mang chỉ mục)
            </div>
            <div className="table-wrap">
              <table>
                <thead>
                  <tr>
                    <th>Truy vấn đọc</th>
                    <th>Index sử dụng</th>
                    <th>Baseline LR</th>
                    <th>Tuned LR</th>
                    <th>Tiết kiệm mỗi lượt đọc</th>
                    <th>Thời gian (ms)</th>
                  </tr>
                </thead>
                <tbody>
                  {crudBench.readProbes.map((p) => (
                    <tr key={p.probeKey}>
                      <td style={{ whiteSpace: 'normal', minWidth: 240 }}>
                        <strong>{p.tableName}</strong>
                        <div className="muted-text" style={{ fontSize: 11.5 }}>{p.description}</div>
                      </td>
                      <td><code>{p.indexTarget}</code></td>
                      <td>{formatNum(p.baseline.logicalReads)}</td>
                      <td><strong>{formatNum(p.tuned.logicalReads)}</strong></td>
                      <td>
                        <span className="pill ok">
                          {formatNum(p.delta.logicalReads)} LR ({p.delta.pctLR}%)
                        </span>
                      </td>
                      <td>
                        {p.baseline.elapsedMs.toFixed(2)} → <strong className="ok-text">{p.tuned.elapsedMs.toFixed(2)}</strong> ms
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </div>
        )}
      </div>
    </div>
  );
}
