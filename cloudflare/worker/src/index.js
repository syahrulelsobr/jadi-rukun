const MONTHLY_DUES = 25000;
const SESSION_HOURS = 12;
const MAX_BODY_BYTES = 64 * 1024;
const encoder = new TextEncoder();

export default {
  async fetch(request, env) {
    const origin = request.headers.get('Origin');
    const allowedOrigins = (env.ALLOWED_ORIGINS || '')
      .split(',')
      .map((value) => value.trim())
      .filter(Boolean);

    if (origin && !allowedOrigins.includes(origin)) {
      return json({ error: 'Origin tidak diizinkan' }, 403);
    }

    const corsHeaders = new Headers({
      'Access-Control-Allow-Headers': 'Content-Type, Authorization',
      'Access-Control-Allow-Methods': 'GET, POST, PATCH, OPTIONS',
      'Vary': 'Origin',
    });
    if (origin) corsHeaders.set('Access-Control-Allow-Origin', origin);
    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: corsHeaders });
    }

    try {
      const response = await route(request, env);
      const headers = new Headers(response.headers);
      corsHeaders.forEach((value, key) => headers.set(key, value));
      return new Response(response.body, {
        status: response.status,
        statusText: response.statusText,
        headers,
      });
    } catch (error) {
      if (error instanceof RequestError) {
        return json(
          { error: error.message },
          error.status,
          corsHeaders,
        );
      }
      console.error('API request failed', request.method, new URL(request.url).pathname, error);
      return json({ error: 'Terjadi kesalahan pada server' }, 500, corsHeaders);
    }
  },
};

async function route(request, env) {
  const { pathname, searchParams } = new URL(request.url);
  const method = request.method;

  if (method === 'GET' && pathname === '/api/health') {
    return json({ status: 'ok' });
  }
  if (method === 'POST' && pathname === '/api/auth/login') {
    return login(request, env);
  }
  if (method === 'POST' && pathname === '/api/auth/logout') {
    return logout(request, env);
  }
  if (method === 'GET' && pathname === '/api/dashboard') {
    return dashboard(request, env);
  }
  if (method === 'GET' && pathname === '/api/members') {
    return members(request, env);
  }
  if (method === 'POST' && pathname === '/api/members') {
    return createMember(request, env);
  }
  const memberMatch = pathname.match(/^\/api\/members\/(\d+)$/);
  if (method === 'PATCH' && memberMatch) {
    return updateMember(request, env, Number(memberMatch[1]));
  }
  if (method === 'GET' && pathname === '/api/dues') {
    return dues(request, env, searchParams.get('period'));
  }
  if (method === 'GET' && pathname === '/api/payments') {
    return payments(request, env);
  }
  if (method === 'POST' && pathname === '/api/payments') {
    return createPayment(request, env);
  }
  if (method === 'GET' && pathname === '/api/expenses') {
    return expenses(request, env);
  }
  if (method === 'POST' && pathname === '/api/expenses') {
    return createExpense(request, env);
  }
  if (method === 'GET' && pathname === '/api/reports') {
    return reports(request, env, searchParams);
  }
  if (method === 'GET' && pathname === '/api/users') {
    return users(request, env);
  }
  if (method === 'POST' && pathname === '/api/users') {
    return createUser(request, env);
  }
  return json({ error: 'Endpoint tidak ditemukan' }, 404);
}

function json(body, status = 200, headers = new Headers()) {
  const responseHeaders = new Headers(headers);
  responseHeaders.set('Content-Type', 'application/json; charset=utf-8');
  responseHeaders.set('Cache-Control', 'no-store');
  return new Response(JSON.stringify(body), { status, headers: responseHeaders });
}

async function readBody(request) {
  const declaredLength = Number(request.headers.get('Content-Length') || 0);
  if (declaredLength > MAX_BODY_BYTES) {
    throw new RequestError('Ukuran permintaan terlalu besar', 413);
  }
  const text = await request.text();
  if (encoder.encode(text).byteLength > MAX_BODY_BYTES) {
    throw new RequestError('Ukuran permintaan terlalu besar', 413);
  }
  let value;
  try {
    value = JSON.parse(text);
  } catch {
    throw new RequestError('Format JSON tidak valid', 400);
  }
  if (value === null || Array.isArray(value) || typeof value !== 'object') {
    throw new RequestError('Body harus berupa objek JSON', 400);
  }
  return value;
}

class RequestError extends Error {
  constructor(message, status) {
    super(message);
    this.status = status;
  }
}

function fail(message, status) {
  return json({ error: message }, status);
}

function currentPeriod() {
  return today().slice(0, 7);
}

function nextPeriod(period) {
  const [year, month] = period.split('-').map(Number);
  return new Date(Date.UTC(year, month, 1)).toISOString().slice(0, 7);
}

function validDate(value) {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value)) {
    return false;
  }
  const date = new Date(`${value}T00:00:00.000Z`);
  return !Number.isNaN(date.valueOf()) && date.toISOString().slice(0, 10) === value;
}

function today() {
  const parts = new Intl.DateTimeFormat('en-GB', {
    timeZone: 'Asia/Jakarta',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(new Date());
  const fields = Object.fromEntries(parts.map(({ type, value }) => [type, value]));
  return `${fields.year}-${fields.month}-${fields.day}`;
}

function randomToken(byteLength = 32) {
  const bytes = crypto.getRandomValues(new Uint8Array(byteLength));
  let binary = '';
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '');
}

function randomSalt(byteLength = 16) {
  const bytes = crypto.getRandomValues(new Uint8Array(byteLength));
  let binary = '';
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '');
}

function decodeBase64Url(value) {
  const normalized = value.replaceAll('-', '+').replaceAll('_', '/');
  const binary = atob(normalized + '='.repeat((4 - normalized.length % 4) % 4));
  return Uint8Array.from(binary, (character) => character.charCodeAt(0));
}

function encodeBase64Url(value) {
  let binary = '';
  for (const byte of new Uint8Array(value)) binary += String.fromCharCode(byte);
  return btoa(binary).replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '');
}

async function digestHex(value) {
  const digest = await crypto.subtle.digest('SHA-256', encoder.encode(value));
  return [...new Uint8Array(digest)]
    .map((byte) => byte.toString(16).padStart(2, '0'))
    .join('');
}

async function hashPassword(password, salt = randomSalt(), iterations = 310000) {
  try {
    const key = await crypto.subtle.importKey(
      'raw',
      encoder.encode(password),
      'PBKDF2',
      false,
      ['deriveBits'],
    );
    const bits = await crypto.subtle.deriveBits(
      { name: 'PBKDF2', hash: 'SHA-256', salt: decodeBase64Url(salt), iterations },
      key,
      256,
    );
    return `pbkdf2$${iterations}$${salt}$${encodeBase64Url(bits)}`;
  } catch (error) {
    const name = error instanceof Error ? error.name : typeof error;
    const message = error instanceof Error ? error.message : String(error);
    console.error('Password hashing failed', name, message);
    throw error;
  }
}

async function verifyPassword(password, encoded) {
  const [algorithm, rawIterations, salt, expected] = String(encoded).split('$');
  const iterations = Number(rawIterations);
  if (
    algorithm !== 'pbkdf2' ||
    !Number.isInteger(iterations) ||
    iterations < 100000 ||
    !salt ||
    !expected
  ) {
    return false;
  }
  const actual = await hashPassword(password, salt, iterations);
  const actualBytes = decodeBase64Url(actual.split('$')[3]);
  const expectedBytes = decodeBase64Url(expected);
  if (actualBytes.length !== expectedBytes.length) return false;
  let mismatch = 0;
  for (let index = 0; index < actualBytes.length; index++) {
    mismatch |= actualBytes[index] ^ expectedBytes[index];
  }
  return mismatch === 0;
}

async function bootstrapAdmin(env) {
  const existing = await env.DB.prepare('SELECT COUNT(*) AS count FROM users').first();
  if (Number(existing?.count || 0) > 0) return true;

  const email = String(env.BOOTSTRAP_ADMIN_EMAIL || '').trim().toLowerCase();
  const password = String(env.BOOTSTRAP_ADMIN_PASSWORD || '');
  const name = String(env.BOOTSTRAP_ADMIN_NAME || '').trim();
  if (!email || password.length < 12 || !name) return false;

  const passwordHash = await hashPassword(password);
  await env.DB.prepare(`
    INSERT INTO users(name, email, password_hash, role)
    SELECT ?, ?, ?, 'super_admin'
    WHERE NOT EXISTS (SELECT 1 FROM users)
  `).bind(name, email, passwordHash).run();
  const created = await env.DB.prepare('SELECT COUNT(*) AS count FROM users').first();
  return Number(created?.count || 0) > 0;
}

async function authenticate(request, env) {
  const authorization = request.headers.get('Authorization') || '';
  if (!authorization.startsWith('Bearer ')) return null;
  return env.DB.prepare(`
    SELECT u.id, u.name, u.email, u.role, u.member_id
    FROM sessions s JOIN users u ON u.id = s.user_id
    WHERE s.token = ? AND datetime(s.expires_at) > datetime('now')
  `).bind(authorization.slice(7)).first();
}

function unauthorized() {
  return fail('Sesi tidak valid', 401);
}

function canManage(user) {
  return user.role === 'super_admin' || user.role === 'admin';
}

async function ensureCurrentDues(env) {
  await env.DB.prepare(`
    INSERT OR IGNORE INTO dues(member_id, period, amount)
    SELECT id, ?, ? FROM members
    WHERE status = 'active' AND substr(joined_at, 1, 7) <= ?
  `).bind(currentPeriod(), MONTHLY_DUES, currentPeriod()).run();
}

async function login(request, env) {
  const body = await readBody(request);
  const email = String(body.email || '').trim().toLowerCase();
  const password = typeof body.password === 'string' ? body.password : '';

  if (!await bootstrapAdmin(env)) {
    return fail('Akun awal belum dikonfigurasi. Hubungi pengelola deployment.', 503);
  }
  const clientIp = request.headers.get('CF-Connecting-IP') || 'unknown';
  const ipKey = `ip:${await digestHex(clientIp)}`;
  const emailKey = `email:${await digestHex(email)}`;
  const attempts = await env.DB.prepare(`
    SELECT COALESCE(MAX(attempt_count), 0) AS count FROM (
      SELECT COUNT(*) AS attempt_count
      FROM login_attempts
      WHERE rate_key IN (?, ?) AND datetime(attempted_at) > datetime('now', '-15 minutes')
      GROUP BY rate_key
    )
  `).bind(ipKey, emailKey).first();
  if (Number(attempts?.count || 0) >= 10) {
    return fail('Terlalu banyak percobaan masuk. Coba kembali beberapa menit lagi.', 429);
  }

  const user = await env.DB.prepare(`
    SELECT id, name, email, role, password_hash, member_id
    FROM users WHERE lower(email) = ?
  `).bind(email).first();
  const passwordMatches = user
    ? await verifyPassword(password, user.password_hash)
    : (await hashPassword(password), false);
  if (!passwordMatches) {
    await env.DB.batch([
      env.DB.prepare(`
        DELETE FROM login_attempts
        WHERE datetime(attempted_at) <= datetime('now', '-1 day')
      `),
      env.DB.prepare('INSERT INTO login_attempts(rate_key) VALUES (?)').bind(ipKey),
      env.DB.prepare('INSERT INTO login_attempts(rate_key) VALUES (?)').bind(emailKey),
    ]);
    return fail('Email atau kata sandi tidak sesuai', 401);
  }
  await env.DB.batch([
    env.DB.prepare('DELETE FROM login_attempts WHERE rate_key IN (?, ?)').bind(ipKey, emailKey),
    env.DB.prepare('DELETE FROM sessions WHERE datetime(expires_at) <= datetime(\'now\')'),
  ]);

  const token = randomToken();
  await env.DB.prepare(`
    INSERT INTO sessions(token, user_id, expires_at)
    VALUES (?, ?, datetime('now', '+${SESSION_HOURS} hours'))
  `).bind(token, user.id).run();
  await ensureCurrentDues(env);
  return json({
    token,
    user: {
      id: user.id,
      name: user.name,
      email: user.email,
      role: user.role,
      memberId: user.member_id,
    },
  });
}

async function logout(request, env) {
  const user = await authenticate(request, env);
  if (!user) return unauthorized();
  const token = request.headers.get('Authorization').slice(7);
  await env.DB.prepare('DELETE FROM sessions WHERE token = ?').bind(token).run();
  return json({ success: true });
}

async function dashboard(request, env) {
  const user = await authenticate(request, env);
  if (!user) return unauthorized();
  await ensureCurrentDues(env);
  const [counts, funds, activities, cash, expensesTotal, dueRows, unpaidRows] =
    await Promise.all([
      env.DB.prepare(`
        SELECT
          COALESCE(SUM(CASE WHEN status = 'active' THEN 1 ELSE 0 END), 0) AS active,
          COALESCE(SUM(CASE WHEN status = 'inactive' THEN 1 ELSE 0 END), 0) AS inactive
        FROM members
      `).first(),
      env.DB.prepare('SELECT id, name, balance FROM fund_balances ORDER BY id').all(),
      env.DB.prepare(`
        SELECT title, description, created_at FROM activities ORDER BY id DESC LIMIT 6
      `).all(),
      env.DB.prepare(`
        SELECT COALESCE(SUM(amount), 0) AS total FROM payments
        WHERE substr(received_at, 1, 7) = ?
      `).bind(currentPeriod()).first(),
      env.DB.prepare(`
        SELECT COALESCE(SUM(total_amount), 0) AS total FROM expenses
        WHERE substr(spent_at, 1, 7) = ?
      `).bind(currentPeriod()).first(),
      env.DB.prepare(`
        SELECT status, COUNT(*) AS count FROM dues WHERE period = ? GROUP BY status
      `).bind(currentPeriod()).all(),
      user.role === 'user' && user.member_id
        ? env.DB.prepare(`
            SELECT id, period, amount, paid_amount, status FROM dues
            WHERE member_id = ? AND paid_amount < amount ORDER BY period
          `).bind(user.member_id).all()
        : Promise.resolve({ results: [] }),
    ]);

  const duesThisMonth = {};
  for (const row of dueRows.results) duesThisMonth[row.status] = row.count;
  return json({
    activeMembers: counts?.active || 0,
    inactiveMembers: counts?.inactive || 0,
    funds: funds.results,
    activities: activities.results.map((row) => ({
      title: row.title,
      description: row.description,
      createdAt: row.created_at,
    })),
    month: currentPeriod(),
    cashReceivedThisMonth: cash?.total || 0,
    expensesThisMonth: expensesTotal?.total || 0,
    duesThisMonth,
    memberLinked: user.member_id !== null,
    unpaidDues: unpaidRows.results.map((row) => ({
      id: row.id,
      period: row.period,
      amount: row.amount,
      paidAmount: row.paid_amount,
      remaining: row.amount - row.paid_amount,
      status: row.status,
    })),
  });
}

async function members(request, env) {
  const user = await authenticate(request, env);
  if (!user) return unauthorized();
  const result = user.role === 'user'
    ? await env.DB.prepare(`
        SELECT id, number, name, address, phone, joined_at, status, inactive_reason
        FROM members WHERE id = ?
      `).bind(user.member_id || -1).all()
    : await env.DB.prepare(`
        SELECT id, number, name, address, phone, joined_at, status, inactive_reason
        FROM members ORDER BY id DESC
      `).all();
  return json(result.results.map((row) => ({
    id: row.id,
    number: row.number,
    name: row.name,
    address: row.address,
    phone: row.phone,
    joinedAt: row.joined_at,
    isActive: row.status === 'active',
    inactiveReason: row.inactive_reason,
  })));
}

async function createMember(request, env) {
  const user = await authenticate(request, env);
  if (!user) return unauthorized();
  if (!canManage(user)) return fail('Peran Anda tidak dapat mengubah anggota', 403);
  const body = await readBody(request);
  const number = String(body.number || '').trim();
  const name = String(body.name || '').trim();
  const phone = String(body.phone || '').trim();
  const address = String(body.address || '').trim();
  const joinedAt = body.joinedAt || today();
  if (!number || !name || !validDate(joinedAt)) {
    return fail('Nomor, nama, dan tanggal anggota wajib valid', 400);
  }
  const duplicate = await env.DB.prepare(
    'SELECT id FROM members WHERE lower(number) = lower(?)',
  ).bind(number).first();
  if (duplicate) return fail('Nomor anggota sudah digunakan', 409);

  const created = await env.DB.prepare(`
    INSERT INTO members(number, name, address, phone, joined_at)
    VALUES (?, ?, ?, ?, ?) RETURNING id
  `).bind(number, name, address || null, phone || null, joinedAt).first();
  await ensureCurrentDues(env);
  await env.DB.prepare(`
    INSERT INTO activities(title, description) VALUES ('Anggota baru', ?)
  `).bind(`${name} ditambahkan ke daftar anggota`).run();
  return json({ id: created.id, number, name }, 201);
}

async function updateMember(request, env, memberId) {
  const user = await authenticate(request, env);
  if (!user) return unauthorized();
  if (!canManage(user)) return fail('Peran Anda tidak dapat mengubah anggota', 403);
  const body = await readBody(request);
  if (typeof body.isActive !== 'boolean') {
    return fail('Status anggota wajib diisi', 400);
  }
  const reason = String(body.inactiveReason || '').trim();
  if (!body.isActive && !reason) return fail('Alasan nonaktif wajib diisi', 400);
  const result = await env.DB.prepare(`
    UPDATE members SET status = ?, inactive_reason = ? WHERE id = ?
  `).bind(body.isActive ? 'active' : 'inactive', body.isActive ? null : reason, memberId).run();
  if (!result.meta.changes) return fail('Anggota tidak ditemukan', 404);
  await ensureCurrentDues(env);
  return json({ success: true });
}

async function dues(request, env, period) {
  const user = await authenticate(request, env);
  if (!user) return unauthorized();
  await ensureCurrentDues(env);
  const isUser = user.role === 'user';
  const clauses = [];
  const parameters = [];
  if (isUser) {
    clauses.push('d.member_id = ?');
    parameters.push(user.member_id || -1);
  }
  if (period) {
    clauses.push('d.period = ?');
    parameters.push(period);
  }
  const where = clauses.length ? `WHERE ${clauses.join(' AND ')}` : '';
  const result = await env.DB.prepare(`
    SELECT d.id, d.member_id, d.period, d.amount, d.paid_amount, d.status,
           m.number AS member_number, m.name AS member_name
    FROM dues d JOIN members m ON m.id = d.member_id
    ${where}
    ORDER BY d.period DESC, m.name
  `).bind(...parameters).all();
  return json(result.results.map((row) => ({
    id: row.id,
    memberId: row.member_id,
    memberNumber: row.member_number,
    memberName: row.member_name,
    period: row.period,
    amount: row.amount,
    paidAmount: row.paid_amount,
    remaining: row.amount - row.paid_amount,
    status: row.status,
  })));
}

async function payments(request, env) {
  const user = await authenticate(request, env);
  if (!user) return unauthorized();
  if (!canManage(user)) return fail('Hanya Admin yang dapat melihat daftar penerimaan', 403);
  const result = await env.DB.prepare(`
    SELECT p.id, p.transaction_no, p.amount, p.received_at, p.method, p.note,
           m.number AS member_number, m.name AS member_name, u.name AS recorded_by
    FROM payments p
    JOIN members m ON m.id = p.member_id
    JOIN users u ON u.id = p.created_by
    ORDER BY p.id DESC LIMIT 500
  `).all();
  return json(result.results.map((row) => ({
    id: row.id,
    transactionNo: row.transaction_no,
    amount: row.amount,
    receivedAt: row.received_at,
    method: row.method,
    note: row.note,
    memberNumber: row.member_number,
    memberName: row.member_name,
    recordedBy: row.recorded_by,
  })));
}

async function createPayment(request, env) {
  const user = await authenticate(request, env);
  if (!user) return unauthorized();
  if (!canManage(user)) return fail('Hanya Admin yang dapat mencatat pembayaran', 403);
  const body = await readBody(request);
  const memberId = Number(body.memberId);
  const amount = Number(body.amount);
  const method = body.method || 'cash';
  const receivedAt = body.receivedAt || today();
  if (
    !Number.isInteger(memberId) ||
    !Number.isInteger(amount) ||
    amount <= 0 ||
    amount > 25000000 ||
    !['cash', 'transfer'].includes(method) ||
    !validDate(receivedAt)
  ) {
    return fail('Data pembayaran tidak valid', 400);
  }
  const member = await env.DB.prepare('SELECT id FROM members WHERE id = ?')
    .bind(memberId).first();
  if (!member) return fail('Anggota tidak ditemukan', 404);
  await ensureCurrentDues(env);

  const duesResult = await env.DB.prepare(`
    SELECT id, period, amount, paid_amount FROM dues
    WHERE member_id = ? AND paid_amount < amount ORDER BY period
  `).bind(memberId).all();
  const plans = [];
  let remaining = amount;
  for (const due of duesResult.results) {
    if (remaining <= 0) break;
    const allocated = Math.min(remaining, due.amount - due.paid_amount);
    plans.push({ period: due.period, amount: allocated, create: false });
    remaining -= allocated;
  }

  const latest = await env.DB.prepare(
    'SELECT MAX(period) AS period FROM dues WHERE member_id = ?',
  ).bind(memberId).first();
  let latestPeriod = latest?.period || currentPeriod();
  while (remaining > 0) {
    latestPeriod = nextPeriod(latestPeriod);
    const allocated = Math.min(remaining, MONTHLY_DUES);
    plans.push({ period: latestPeriod, amount: allocated, create: true });
    remaining -= allocated;
  }

  const transactionNo = `JR-${Date.now()}-${randomToken(6)}`;
  const statements = [
    env.DB.prepare(`
      INSERT INTO payments(transaction_no, member_id, amount, received_at, method, note, created_by)
      VALUES (?, ?, ?, ?, ?, ?, ?)
    `).bind(
      transactionNo,
      memberId,
      amount,
      receivedAt,
      method,
      String(body.note || '').trim() || null,
      user.id,
    ),
  ];
  for (const plan of plans) {
    if (plan.create) {
      statements.push(env.DB.prepare(`
        INSERT OR IGNORE INTO dues(member_id, period, amount) VALUES (?, ?, ?)
      `).bind(memberId, plan.period, MONTHLY_DUES));
    }
    statements.push(env.DB.prepare(`
      INSERT INTO payment_allocations(payment_id, due_id, amount)
      SELECT p.id, d.id, ?
      FROM payments p JOIN dues d ON d.member_id = ? AND d.period = ?
      WHERE p.transaction_no = ?
    `).bind(plan.amount, memberId, plan.period, transactionNo));
  }
  statements.push(env.DB.prepare(`
    INSERT INTO activities(title, description) VALUES ('Iuran diterima', ?)
  `).bind(`Pembayaran Rp${amount.toLocaleString('id-ID')} dari anggota ${memberId} dicatat oleh ${user.name}`));

  try {
    await env.DB.batch(statements);
  } catch (error) {
    if (String(error).includes('payment allocation exceeds due')) {
      return fail('Tagihan berubah saat pembayaran diproses. Silakan coba kembali.', 409);
    }
    throw error;
  }
  const payment = await env.DB.prepare(
    'SELECT id FROM payments WHERE transaction_no = ?',
  ).bind(transactionNo).first();
  return json({
    id: payment.id,
    transactionNo,
    amount,
    allocations: plans.map(({ period, amount: allocated }) => ({
      period,
      amount: allocated,
    })),
  }, 201);
}

async function expenses(request, env) {
  const user = await authenticate(request, env);
  if (!user) return unauthorized();
  if (!canManage(user)) {
    return fail('Hanya Admin yang dapat melihat transaksi pengeluaran', 403);
  }
  const result = await env.DB.prepare(`
    SELECT e.id, e.description, e.category, e.total_amount, e.spent_at, e.note,
           u.name AS recorded_by
    FROM expenses e JOIN users u ON u.id = e.created_by
    ORDER BY e.id DESC LIMIT 500
  `).all();
  const ids = result.results.map((row) => row.id);
  const allocationRows = ids.length
    ? await env.DB.prepare(`
        SELECT a.expense_id, f.name, a.amount
        FROM expense_allocations a JOIN fund_balances f ON f.id = a.fund_id
        WHERE a.expense_id IN (${ids.map(() => '?').join(',')})
      `).bind(...ids).all()
    : { results: [] };
  const allocationsByExpense = new Map();
  for (const allocation of allocationRows.results) {
    const allocations = allocationsByExpense.get(allocation.expense_id) || [];
    allocations.push({ fund: allocation.name, amount: allocation.amount });
    allocationsByExpense.set(allocation.expense_id, allocations);
  }
  const rows = result.results.map((row) => ({
    id: row.id,
    description: row.description,
    category: row.category,
    totalAmount: row.total_amount,
    spentAt: row.spent_at,
    note: row.note,
    recordedBy: row.recorded_by,
    allocations: allocationsByExpense.get(row.id) || [],
  }));
  return json(rows);
}

async function createExpense(request, env) {
  const user = await authenticate(request, env);
  if (!user) return unauthorized();
  if (!canManage(user)) return fail('Hanya Admin yang dapat mencatat pengeluaran', 403);
  const body = await readBody(request);
  const description = String(body.description || '').trim();
  const category = String(body.category || '').trim();
  const total = Number(body.totalAmount);
  const spentAt = body.spentAt || today();
  const rawAllocations = body.allocations;
  if (
    !description ||
    !category ||
    !Number.isInteger(total) ||
    total <= 0 ||
    !validDate(spentAt) ||
    !Array.isArray(rawAllocations) ||
    rawAllocations.length === 0
  ) {
    return fail('Data pengeluaran tidak valid', 400);
  }
  const allocations = rawAllocations.map((entry) => ({
    fundId: Number(entry?.fundId),
    amount: Number(entry?.amount),
  }));
  if (allocations.some((entry) =>
    !Number.isInteger(entry.fundId) ||
    !Number.isInteger(entry.amount) ||
    entry.amount <= 0
  )) {
    return fail('Rincian alokasi dana tidak valid', 400);
  }
  if (new Set(allocations.map((entry) => entry.fundId)).size !== allocations.length) {
    return fail('Setiap pos dana hanya boleh dipilih sekali', 400);
  }
  if (allocations.reduce((sum, entry) => sum + entry.amount, 0) !== total) {
    return fail('Jumlah alokasi harus sama dengan total pengeluaran', 400);
  }

  const fundIds = allocations.map((entry) => entry.fundId);
  const funds = await env.DB.prepare(`
    SELECT id, name, balance FROM fund_balances
    WHERE id IN (${fundIds.map(() => '?').join(',')})
  `).bind(...fundIds).all();
  const fundById = new Map(funds.results.map((fund) => [fund.id, fund]));
  for (const allocation of allocations) {
    const fund = fundById.get(allocation.fundId);
    if (!fund) return fail('Pos dana tidak ditemukan', 400);
    if (fund.balance < allocation.amount) {
      return fail(`Saldo ${fund.name} tidak mencukupi`, 409);
    }
  }

  const operationId = randomToken(24);
  const statements = [
    env.DB.prepare(`
      INSERT INTO expenses(operation_id, description, category, total_amount, spent_at, note, created_by)
      VALUES (?, ?, ?, ?, ?, ?, ?)
    `).bind(
      operationId,
      description,
      category,
      total,
      spentAt,
      String(body.note || '').trim() || null,
      user.id,
    ),
  ];
  for (const allocation of allocations) {
    statements.push(env.DB.prepare(`
      INSERT INTO expense_allocations(expense_id, fund_id, amount)
      SELECT id, ?, ? FROM expenses WHERE operation_id = ?
    `).bind(allocation.fundId, allocation.amount, operationId));
  }
  statements.push(env.DB.prepare(`
    INSERT INTO activities(title, description) VALUES ('Pengeluaran dicatat', ?)
  `).bind(`${description} sebesar Rp${total.toLocaleString('id-ID')} dicatat oleh ${user.name}`));
  try {
    await env.DB.batch(statements);
  } catch (error) {
    if (String(error).includes('fund balance cannot be negative')) {
      return fail('Saldo dana berubah dan tidak mencukupi. Silakan coba kembali.', 409);
    }
    throw error;
  }
  const expense = await env.DB.prepare(
    'SELECT id FROM expenses WHERE operation_id = ?',
  ).bind(operationId).first();
  return json({ id: expense.id, totalAmount: total }, 201);
}

async function reports(request, env, searchParams) {
  const user = await authenticate(request, env);
  if (!user) return unauthorized();
  const end = searchParams.get('to') || today();
  const start = searchParams.get('from') || `${end.slice(0, 7)}-01`;
  if (!validDate(start) || !validDate(end) || start > end) {
    return fail('Rentang tanggal tidak valid', 400);
  }
  const [cash, incomeRows, expense, funds, expenseRows, periodIncome] = await Promise.all([
    env.DB.prepare(`
      SELECT COALESCE(SUM(amount), 0) AS total FROM payments
      WHERE date(received_at) BETWEEN date(?) AND date(?)
    `).bind(start, end).first(),
    env.DB.prepare(`
      SELECT d.period, COALESCE(SUM(a.amount), 0) AS total
      FROM payment_allocations a
      JOIN dues d ON d.id = a.due_id
      JOIN payments p ON p.id = a.payment_id
      WHERE date(p.received_at) BETWEEN date(?) AND date(?)
      GROUP BY d.period ORDER BY d.period
    `).bind(start, end).all(),
    env.DB.prepare(`
      SELECT COALESCE(SUM(total_amount), 0) AS total FROM expenses
      WHERE date(spent_at) BETWEEN date(?) AND date(?)
    `).bind(start, end).first(),
    env.DB.prepare(`
      SELECT f.id, f.name, f.balance, f.opening_balance,
        COALESCE(SUM(CASE WHEN l.direction = 'in' THEN l.amount ELSE 0 END), 0) AS income,
        COALESCE(SUM(CASE WHEN l.direction = 'out' THEN l.amount ELSE 0 END), 0) AS expense
      FROM fund_balances f
      LEFT JOIN fund_ledger l ON l.fund_id = f.id
        AND date(l.occurred_at) BETWEEN date(?) AND date(?)
      GROUP BY f.id ORDER BY f.id
    `).bind(start, end).all(),
    user.role === 'user'
      ? Promise.resolve({ results: [] })
      : env.DB.prepare(`
          SELECT e.id, e.description, e.category, e.total_amount, e.spent_at,
                 u.name AS recorded_by
          FROM expenses e JOIN users u ON u.id = e.created_by
          WHERE date(e.spent_at) BETWEEN date(?) AND date(?)
          ORDER BY e.spent_at DESC, e.id DESC
        `).bind(start, end).all(),
    env.DB.prepare(`
      SELECT d.period, COALESCE(SUM(a.amount), 0) AS total
      FROM payment_allocations a JOIN dues d ON d.id = a.due_id
      WHERE d.period BETWEEN ? AND ?
      GROUP BY d.period ORDER BY d.period
    `).bind(start.slice(0, 7), end.slice(0, 7)).all(),
  ]);
  return json({
    from: start,
    to: end,
    cashReceived: cash.total,
    duesIncomeByPaymentDate: incomeRows.results.map((row) => ({
      period: row.period,
      amount: row.total,
    })),
    duesIncomeByPeriod: periodIncome.results.map((row) => ({
      period: row.period,
      amount: row.total,
    })),
    expenses: expense.total,
    expenseTransactions: expenseRows.results.map((row) => ({
      id: row.id,
      description: row.description,
      category: row.category,
      amount: row.total_amount,
      spentAt: row.spent_at,
      recordedBy: row.recorded_by,
    })),
    funds: funds.results.map((row) => ({
      id: row.id,
      name: row.name,
      balance: row.balance,
      openingBalance: row.opening_balance,
      income: row.income,
      expense: row.expense,
    })),
  });
}

async function users(request, env) {
  const user = await authenticate(request, env);
  if (!user) return unauthorized();
  if (user.role !== 'super_admin') {
    return fail('Hanya Super Admin yang dapat mengelola pengguna', 403);
  }
  const result = await env.DB.prepare(`
    SELECT u.id, u.name, u.email, u.role, u.member_id, m.number AS member_number
    FROM users u LEFT JOIN members m ON m.id = u.member_id ORDER BY u.id
  `).all();
  return json(result.results.map((row) => ({
    id: row.id,
    name: row.name,
    email: row.email,
    role: row.role,
    memberId: row.member_id,
    memberNumber: row.member_number,
  })));
}

async function createUser(request, env) {
  const user = await authenticate(request, env);
  if (!user) return unauthorized();
  if (user.role !== 'super_admin') {
    return fail('Hanya Super Admin yang dapat mengelola pengguna', 403);
  }
  const body = await readBody(request);
  const name = String(body.name || '').trim();
  const email = String(body.email || '').trim().toLowerCase();
  const password = typeof body.password === 'string' ? body.password : '';
  const role = body.role || 'user';
  const memberId = body.memberId == null ? null : Number(body.memberId);
  if (
    !name ||
    !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) ||
    password.length < 8 ||
    !['super_admin', 'admin', 'user'].includes(role) ||
    (memberId !== null && !Number.isInteger(memberId)) ||
    (role === 'user' && memberId === null)
  ) {
    return fail('Data pengguna tidak valid', 400);
  }
  if (memberId !== null) {
    const member = await env.DB.prepare('SELECT id FROM members WHERE id = ?')
      .bind(memberId).first();
    if (!member) return fail('Anggota tidak ditemukan', 404);
    const linked = await env.DB.prepare(
      'SELECT id FROM users WHERE member_id = ?',
    ).bind(memberId).first();
    if (linked) return fail('Anggota sudah terhubung ke akun pengguna lain', 409);
  }
  const duplicate = await env.DB.prepare(
    'SELECT id FROM users WHERE lower(email) = ?',
  ).bind(email).first();
  if (duplicate) return fail('Email sudah digunakan', 409);

  const passwordHash = await hashPassword(password);
  const created = await env.DB.prepare(`
    INSERT INTO users(name, email, password_hash, role, member_id)
    VALUES (?, ?, ?, ?, ?) RETURNING id
  `).bind(name, email, passwordHash, role, memberId).first();
  return json({
    id: created.id,
    name,
    email,
    role,
    memberId,
  }, 201);
}
