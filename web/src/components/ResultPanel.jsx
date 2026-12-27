import React from 'react';

/**
 * Shared result + timing panel for all 4 subsystem tabs.
 */
export default function ResultPanel({ result, slaMs = null }) {
  if (!result) return null;

  const rows = result.rows || [];
  const cols = rows.length > 0 ? Object.keys(rows[0]) : [];
  const meetsSla = slaMs != null && typeof result.elapsedMs === 'number' && result.elapsedMs < slaMs;

  return (
    <div className="result-box">
      <div className="metrics">
        <span className={`pill ${result.ok ? 'ok' : 'err'}`}>
          {result.ok ? '✓ Thành công' : `✗ Lỗi SQL ${result.error?.number ? `#${result.error.number}` : ''}`}
        </span>
        {result.database && <span className="pill">DB: {result.database}</span>}
        {typeof result.elapsedMs === 'number' && (
          <span className={`pill ${slaMs != null ? (meetsSla ? 'ok' : 'warn') : ''}`}>
            SQL: <strong>{result.elapsedMs} ms</strong>
            {slaMs != null && (meetsSla ? ` (< ${slaMs} ms ✓)` : ` (≥ ${slaMs} ms)`)}
          </span>
        )}
        {typeof result.clientMs === 'number' && (
          <span className="pill">API RTT: {result.clientMs} ms</span>
        )}
      </div>

      {!result.ok && (
        <div className="error-banner">
          <strong>{result.error?.number ? `Error ${result.error.number}: ` : ''}</strong>
          {result.error?.message || 'Đã xảy ra lỗi.'}
        </div>
      )}

      {result.ok && rows.length === 0 && (
        <div className="muted-text" style={{ fontSize: 13 }}>Không có dòng nào được trả về.</div>
      )}

      {result.ok && rows.length > 0 && (
        <div className="table-wrap">
          <table>
            <thead>
              <tr>
                {cols.map((c) => (
                  <th key={c}>{c}</th>
                ))}
              </tr>
            </thead>
            <tbody>
              {rows.map((row, idx) => (
                <tr key={idx}>
                  {cols.map((c) => (
                    <td key={c}>{row[c] === null || row[c] === undefined ? 'NULL' : String(row[c])}</td>
                  ))}
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </div>
  );
}
