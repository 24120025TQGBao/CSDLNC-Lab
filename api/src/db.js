const sql = require('mssql');

const pools = new Map();
const connectingPools = new Map();

function resolveDbName(mode) {
  const baseline = process.env.DB_BASELINE || 'FitLifeHub';
  const tuned = process.env.DB_TUNED || 'FitLifeHubPartitioned';
  return mode === 'tuned' ? tuned : baseline;
}

async function getPool(mode = 'baseline') {
  const database = resolveDbName(mode);
  const existing = pools.get(database);
  if (existing) {
    if (existing.connected) return { pool: existing, database };
    pools.delete(database);
    existing.close().catch(() => {});
  }

  if (connectingPools.has(database)) {
    const pool = await connectingPools.get(database);
    return { pool, database };
  }

  const config = {
    server: process.env.DB_HOST || '127.0.0.1',
    port: Number(process.env.DB_PORT || 1433),
    user: process.env.DB_USER || 'sa',
    password: process.env.DB_PASSWORD || '',
    database,
    options: {
      encrypt: false,
      trustServerCertificate: true,
      enableArithAbort: true,
    },
    pool: {
      max: 10,
      min: 0,
      idleTimeoutMillis: 30000,
    },
    requestTimeout: 60000,
  };

  const pool = new sql.ConnectionPool(config);
  const connectPromise = pool
    .connect()
    .then(() => {
      pools.set(database, pool);
      return pool;
    })
    .finally(() => {
      connectingPools.delete(database);
    });
  connectingPools.set(database, connectPromise);

  const connectedPool = await connectPromise;
  return { pool: connectedPool, database };
}

/**
 * Execute a stored procedure and measure exact server-side execution time (ms).
 * @param {'baseline'|'tuned'} mode
 * @param {string} procName
 * @param {Array<{name: string, type: any, value: any}>} inputs
 * @param {Array<{name: string, type: any, value?: any}>} outputs
 */
async function execProc(mode, procName, inputs = [], outputs = []) {
  const start = process.hrtime.bigint();
  let database = resolveDbName(mode);
  try {
    const conn = await getPool(mode);
    database = conn.database;
    const request = conn.pool.request();

    for (const param of inputs) {
      request.input(param.name, param.type, param.value);
    }
    for (const param of outputs) {
      if (param.value !== undefined) {
        request.output(param.name, param.type, param.value);
      } else {
        request.output(param.name, param.type);
      }
    }

    const execStart = process.hrtime.bigint();
    const result = await request.execute(procName);
    const elapsedMs = Number(process.hrtime.bigint() - execStart) / 1e6;
    return {
      ok: true,
      mode,
      database,
      procName,
      elapsedMs: Number(elapsedMs.toFixed(2)),
      returnValue: result.returnValue,
      output: result.output || {},
      recordsets: result.recordsets || [],
      rows: result.recordset || [],
    };
  } catch (err) {
    const elapsedMs = Number(process.hrtime.bigint() - start) / 1e6;
    const sqlErr = err.originalError?.info || err;
    return {
      ok: false,
      mode,
      database,
      procName,
      elapsedMs: Number(elapsedMs.toFixed(2)),
      error: {
        number: sqlErr.number || err.number || null,
        message: sqlErr.message || err.message || 'Unknown SQL error',
      },
    };
  }
}

async function execQuery(mode, queryText, inputs = []) {
  const { pool, database } = await getPool(mode);
  const request = pool.request();
  for (const param of inputs) {
    request.input(param.name, param.type, param.value);
  }
  const start = process.hrtime.bigint();
  const result = await request.query(queryText);
  const elapsedMs = Number(process.hrtime.bigint() - start) / 1e6;
  return {
    ok: true,
    mode,
    database,
    elapsedMs: Number(elapsedMs.toFixed(2)),
    recordsets: result.recordsets || [],
    rows: result.recordset || [],
  };
}

module.exports = { sql, getPool, execProc, execQuery, resolveDbName };
