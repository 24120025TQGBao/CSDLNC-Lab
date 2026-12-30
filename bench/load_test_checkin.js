/**
 * FitLife Hub — Peak Concurrency Check-in Load Test (KB1: dbo.usp_CheckIn_VaoCong)
 * Measures single-call & parallel check-in latency (p50, p95, p99, max, throughput)
 * on BOTH Baseline (FitLifeHub, no I1) and Tuned (FitLifeHubPartitioned, with I1).
 *
 * Usage: node bench/load_test_checkin.js
 */
const path = require('path');
require(path.join(__dirname, '../api/node_modules/dotenv')).config({
  path: path.join(__dirname, '../api/.env'),
});
const sql = require(path.join(__dirname, '../api/node_modules/mssql'));

const TOTAL_REQUESTS = 200;
const CONCURRENCY_LEVELS = [1, 20, 50];
const SCAN_TIME = new Date('2026-12-12T18:30:00Z'); // peak hour 18:30 (17:00-20:00)

function percentile(sorted, p) {
  if (!sorted.length) return 0;
  const idx = Math.min(sorted.length - 1, Math.ceil((p / 100) * sorted.length) - 1);
  return sorted[Math.max(0, idx)];
}

async function createPool(database) {
  const pool = new sql.ConnectionPool({
    server: process.env.DB_HOST || '127.0.0.1',
    port: Number(process.env.DB_PORT || 1433),
    user: process.env.DB_USER || 'sa',
    password: process.env.DB_PASSWORD || '',
    database,
    options: { encrypt: false, trustServerCertificate: true, enableArithAbort: true },
    pool: { max: 64, min: 4, idleTimeoutMillis: 30000 },
    requestTimeout: 60000,
  });
  await pool.connect();
  return pool;
}

async function fetchValidMembers(pool, count) {
  const res = await pool.request().query(`
    SELECT TOP (${count})
      h.MaHV,
      g.MaCNApDung
    FROM dbo.HOA_DON AS h
    JOIN dbo.GOI_DA_MUA AS g ON g.MaHD = h.MaHD
    JOIN dbo.GOI_DICH_VU AS d ON d.MaGoi = g.MaGoi
    JOIN dbo.HOI_VIEN AS v ON v.MaHV = h.MaHV
    WHERE h.TrangThai = N'Đã thanh toán'
      AND v.TrangThai = N'Đang hoạt động'
      AND d.MaDV = 'GYM'
      AND g.TrangThai = N'Đang hiệu lực'
      AND g.NgayHetHan > '2026-12-12T18:30:00'
      AND NOT EXISTS (SELECT 1 FROM dbo.CHECK_IN c WHERE c.MaHV = h.MaHV AND c.ThoiGianRa IS NULL)
    GROUP BY h.MaHV, g.MaCNApDung
    ORDER BY h.MaHV DESC;
  `);
  return res.recordset;
}

async function fetchGymGates(pool) {
  const res = await pool.request().query(`
    SELECT MaCN, MIN(MaThietBi) AS MaThietBi
    FROM dbo.CONG_QUET
    WHERE MaDV = 'GYM'
    GROUP BY MaCN
    ORDER BY MaCN;
  `);
  return res.recordset;
}

async function cleanupCheckIns(pool, maCheckIns) {
  if (!maCheckIns.length) return;
  const chunkSize = 100;
  for (let i = 0; i < maCheckIns.length; i += chunkSize) {
    const chunk = maCheckIns.slice(i, i + chunkSize).map((id) => `'${id.trim()}'`).join(',');
    await pool.request().query(`DELETE FROM dbo.CHECK_IN WHERE MaCheckIn IN (${chunk});`);
  }
}

async function runLevel(pool, members, gates, concurrency) {
  const latencies = [];
  const createdIds = [];
  let errors = 0;
  let nextIdx = 0;

  // Warm up 5 sequential requests first (not timed)
  const warmIds = [];
  for (let i = 0; i < 5; i++) {
    const m = members[i];
    const gate = gates[i % gates.length];
    const req = pool.request();
    req.input('MaHV', sql.Char(10), m.MaHV.trim());
    req.input('MaCN', sql.Char(4), gate.MaCN.trim());
    req.input('MaThietBi', sql.Char(6), gate.MaThietBi.trim());
    req.input('ThoiGianVao', sql.DateTime2(0), SCAN_TIME);
    req.output('MaCheckIn', sql.Char(10), null);
    const r = await req.execute('dbo.usp_CheckIn_VaoCong');
    if (r.output?.MaCheckIn) warmIds.push(r.output.MaCheckIn);
  }
  await cleanupCheckIns(pool, warmIds);

  const wallStart = process.hrtime.bigint();

  async function worker() {
    while (true) {
      const idx = nextIdx++;
      if (idx >= members.length) break;
      const m = members[idx];
      const gate = m.MaCNApDung
        ? gates.find((g) => g.MaCN.trim() === m.MaCNApDung.trim()) || gates[0]
        : gates[idx % gates.length];

      const t0 = process.hrtime.bigint();
      try {
        const req = pool.request();
        req.input('MaHV', sql.Char(10), m.MaHV.trim());
        req.input('MaCN', sql.Char(4), gate.MaCN.trim());
        req.input('MaThietBi', sql.Char(6), gate.MaThietBi.trim());
        req.input('ThoiGianVao', sql.DateTime2(0), SCAN_TIME);
        req.output('MaCheckIn', sql.Char(10), null);
        const r = await req.execute('dbo.usp_CheckIn_VaoCong');
        const elapsedMs = Number(process.hrtime.bigint() - t0) / 1e6;
        latencies.push(elapsedMs);
        if (r.output?.MaCheckIn) createdIds.push(r.output.MaCheckIn);
      } catch (err) {
        errors++;
        console.error(`Error on ${m.MaHV}: ${err.message}`);
      }
    }
  }

  await Promise.all(Array.from({ length: concurrency }, () => worker()));
  const wallMs = Number(process.hrtime.bigint() - wallStart) / 1e6;

  await cleanupCheckIns(pool, createdIds);

  latencies.sort((a, b) => a - b);
  const avg = latencies.reduce((s, v) => s + v, 0) / (latencies.length || 1);
  const under50 = latencies.filter((v) => v < 50).length;

  return {
    concurrency,
    total: members.length,
    ok: latencies.length,
    errors,
    wallMs: Number(wallMs.toFixed(1)),
    rps: Number(((latencies.length / wallMs) * 1000).toFixed(1)),
    minMs: Number((latencies[0] || 0).toFixed(2)),
    p50Ms: Number(percentile(latencies, 50).toFixed(2)),
    avgMs: Number(avg.toFixed(2)),
    p95Ms: Number(percentile(latencies, 95).toFixed(2)),
    p99Ms: Number(percentile(latencies, 99).toFixed(2)),
    maxMs: Number((latencies[latencies.length - 1] || 0).toFixed(2)),
    pctUnder50: Number(((under50 / (latencies.length || 1)) * 100).toFixed(1)),
  };
}

async function main() {
  const baselineDb = process.env.DB_BASELINE || 'FitLifeHub';
  const tunedDb = process.env.DB_TUNED || 'FitLifeHubPartitioned';

  const tunedPool = await createPool(tunedDb);
  const members = await fetchValidMembers(tunedPool, TOTAL_REQUESTS);
  const gates = await fetchGymGates(tunedPool);
  console.log(`Loaded ${members.length} valid active members across ${gates.length} branches.\n`);

  const results = {};
  for (const [label, dbName] of [['Baseline (FitLifeHub, no I1)', baselineDb], ['Tuned (FitLifeHubPartitioned, +I1)', tunedDb]]) {
    const pool = dbName === tunedDb ? tunedPool : await createPool(dbName);
    results[label] = [];
    console.log(`=== ${label} ===`);
    for (const c of CONCURRENCY_LEVELS) {
      const r = await runLevel(pool, members, gates, c);
      results[label].push(r);
      console.log(
        `  c=${String(c).padStart(2)} | ok=${r.ok}/${r.total} err=${r.errors} | ` +
        `p50=${r.p50Ms} ms | avg=${r.avgMs} ms | p95=${r.p95Ms} ms | p99=${r.p99Ms} ms | max=${r.maxMs} ms | ` +
        `<50ms=${r.pctUnder50}% | ${r.rps} req/s`
      );
    }
    if (pool !== tunedPool) await pool.close();
    console.log('');
  }
  await tunedPool.close();
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
