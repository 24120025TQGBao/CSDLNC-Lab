export async function apiRequest(path, { method = 'GET', body } = {}) {
  const start = performance.now();
  try {
    const res = await fetch(path, {
      method,
      headers: body ? { 'Content-Type': 'application/json' } : undefined,
      body: body ? JSON.stringify(body) : undefined,
    });
    const clientMs = Number((performance.now() - start).toFixed(2));
    const data = await res.json().catch(() => ({ ok: false, error: { message: 'Invalid JSON response' } }));
    return { ...data, httpStatus: res.status, clientMs };
  } catch (err) {
    const clientMs = Number((performance.now() - start).toFixed(2));
    return {
      ok: false,
      httpStatus: 0,
      clientMs,
      error: { message: err?.message || 'Không thể kết nối tới API server.' },
    };
  }
}
