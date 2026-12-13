import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';

const baseUrl = process.env.API_BASE_URL || 'http://127.0.0.1:8787';
const adminEmail = process.env.BOOTSTRAP_ADMIN_EMAIL;
const adminPassword = process.env.BOOTSTRAP_ADMIN_PASSWORD;
const testClientIp = `198.51.100.${Math.floor(Math.random() * 254) + 1}`;
const dateInJakarta = new Intl.DateTimeFormat('en-CA', {
  timeZone: 'Asia/Jakarta',
  year: 'numeric',
  month: '2-digit',
  day: '2-digit',
}).format(new Date());

if (!adminEmail || !adminPassword) {
  throw new Error('Set BOOTSTRAP_ADMIN_EMAIL and BOOTSTRAP_ADMIN_PASSWORD for the smoke test.');
}

async function request(path, { method = 'GET', token, body, expectedStatus = 200 } = {}) {
  const response = await fetch(`${baseUrl}${path}`, {
    method,
    headers: {
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
      ...(body ? { 'Content-Type': 'application/json' } : {}),
      ...(path === '/api/auth/login' ? { 'CF-Connecting-IP': testClientIp } : {}),
    },
    ...(body ? { body: JSON.stringify(body) } : {}),
  });
  const result = await response.json();
  assert.equal(response.status, expectedStatus, `${method} ${path}: ${JSON.stringify(result)}`);
  return result;
}

await request('/api/health');
const admin = await request('/api/auth/login', {
  method: 'POST',
  body: { email: adminEmail, password: adminPassword },
});
const adminToken = admin.token;
assert.equal(admin.user.role, 'super_admin');

const beforeDashboard = await request('/api/dashboard', { token: adminToken });
const memberSuffix = randomUUID().slice(0, 8).toUpperCase();
const member = await request('/api/members', {
  method: 'POST',
  token: adminToken,
  expectedStatus: 201,
  body: {
    number: `SMOKE-${memberSuffix}`,
    name: 'Smoke Test Member',
    joinedAt: dateInJakarta,
  },
});

const payment = await request('/api/payments', {
  method: 'POST',
  token: adminToken,
  expectedStatus: 201,
  body: {
    memberId: member.id,
    amount: 25000,
    method: 'transfer',
    receivedAt: dateInJakarta,
    note: 'automated smoke test',
  },
});
assert.equal(payment.allocations.reduce((sum, item) => sum + item.amount, 0), 25000);

const afterPayment = await request('/api/dashboard', { token: adminToken });
const fundsBefore = new Map(beforeDashboard.funds.map((fund) => [fund.id, fund.balance]));
const fundsAfterPayment = new Map(afterPayment.funds.map((fund) => [fund.id, fund.balance]));
assert.equal(fundsAfterPayment.get(1) - fundsBefore.get(1), 10000);
assert.equal(fundsAfterPayment.get(2) - fundsBefore.get(2), 10000);
assert.equal(fundsAfterPayment.get(3) - fundsBefore.get(3), 5000);

await request('/api/expenses', {
  method: 'POST',
  token: adminToken,
  expectedStatus: 201,
  body: {
    description: 'Smoke test expense',
    category: 'Testing',
    totalAmount: 1000,
    spentAt: dateInJakarta,
    allocations: [{ fundId: 1, amount: 1000 }],
  },
});

const userEmail = `smoke-${memberSuffix.toLowerCase()}@example.test`;
const userPassword = 'Smoke-Test-Password-908!';
const unpaidMember = await request('/api/members', {
  method: 'POST',
  token: adminToken,
  expectedStatus: 201,
  body: {
    number: `SMOKE-U-${memberSuffix}`,
    name: 'Smoke Test Unpaid Member',
    joinedAt: dateInJakarta,
  },
});
await request('/api/users', {
  method: 'POST',
  token: adminToken,
  expectedStatus: 201,
  body: {
    name: 'Smoke Test User',
    email: userEmail,
    password: userPassword,
    role: 'user',
    memberId: unpaidMember.id,
  },
});
const user = await request('/api/auth/login', {
  method: 'POST',
  body: { email: userEmail, password: userPassword },
});
const ownMembers = await request('/api/members', { token: user.token });
assert.deepEqual(ownMembers.map((item) => item.id), [unpaidMember.id]);
const ownDues = await request('/api/dues', { token: user.token });
assert.deepEqual(ownDues.map((item) => item.memberId), [unpaidMember.id]);
const userDashboard = await request('/api/dashboard', { token: user.token });
assert.equal(userDashboard.unpaidDues.length, 1);
await request('/api/payments', { token: user.token, expectedStatus: 403 });

const rateLimitedEmail = `rate-limit-${memberSuffix.toLowerCase()}@example.test`;
for (let attempt = 0; attempt < 10; attempt++) {
  await request('/api/auth/login', {
    method: 'POST',
    expectedStatus: 401,
    body: { email: rateLimitedEmail, password: 'wrong-password' },
  });
}
await request('/api/auth/login', {
  method: 'POST',
  expectedStatus: 429,
  body: { email: rateLimitedEmail, password: 'wrong-password' },
});

console.log('Cloudflare Worker API smoke test passed.');
