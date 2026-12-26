export async function apiRequest(path, { method = 'GET', body } = {}) {
  const start = performance.now();
  const res = await fetch(path, {
    method,
    headers: body ? { 'Content-Type': 'application/json' } : undefined,
    body: body ? JSON.stringify(body) : undefined,
  });
  const clientMs = Number((performance.now() - start).toFixed(2));
  const data = await res.json().catch(() => ({ ok: false, error: { message: 'Invalid JSON response' } }));
  return { ...data, httpStatus: res.status, clientMs };
}
