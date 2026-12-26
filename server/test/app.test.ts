import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { after, before, beforeEach, test } from 'node:test';
import { buildApp } from '../src/app.ts';
import { connect, migrate, type Pool, type Row } from '../src/db.ts';
import { isPlanned, kmBetween, monthDays, weekday } from '../src/rules.ts';

// Runs against a real PostgreSQL: TEST_DATABASE_URL must be an empty database that may be wiped.
const url = process.env.TEST_DATABASE_URL;
if (!url) throw new Error('Set TEST_DATABASE_URL');

let pool: Pool, app: Awaited<ReturnType<typeof buildApp>>;
let clock = new Date();
const codes = new Map<string, string>(), sent: string[] = [];
const at = (india: string) => { clock = new Date(india + ':00+05:30'); };

before(async () => {
  pool = connect(url);
  await pool.query('DROP SCHEMA public CASCADE; CREATE SCHEMA public');
  await Promise.all([migrate(pool), migrate(pool)]); // two servers starting together
  app = await buildApp({
    pool, now: () => clock, perMinute: 100_000,
    messenger: { async otp(p, c) { codes.set(p, c); }, async notify(p, t) { sent.push(`${p} ${t}`); } },
  });
});
after(async () => { await app.close(); await pool.end(); });
beforeEach(async () => {
  await pool.query('TRUNCATE vendors, customers, otps, sessions RESTART IDENTITY CASCADE');
  sent.length = 0;
  at('2026-12-10T07:00'); // a Thursday
});

async function call(token: string | null, method: string, path: string, body?: object, want = 200): Promise<Row> {
  const res = await app.inject({ method: method as 'GET', url: path, headers: token ? { authorization: `Bearer ${token}` } : {}, ...(body ? { payload: body } : {}) });
  assert.equal(res.statusCode, want, `${method} ${path}: ${res.body}`);
  return res.json();
}
async function login(phone: string, role: 'vendor' | 'customer' | 'delivery') {
  await call(null, 'POST', '/auth/otp', { phone, role });
  return (await call(null, 'POST', '/auth/verify', { phone, role, code: codes.get(phone) })).token as string;
}
const PRICES = { jar_plain: 3000, jar_tap: 4000, milk: 6000 };
async function shop(phone = '9000000001', name = 'Shiv Suppliers') {
  const v = await login(phone, 'vendor');
  const { code } = await call(v, 'POST', '/v/register', { name, prices: PRICES });
  return { v, code: code as string };
}
async function join(code: string, phone = '9000000002') {
  const c = await login(phone, 'customer');
  await call(c, 'PUT', '/c/me', { name: 'Ramesh', address: '12 Shanti Nagar' });
  const { accountId } = await call(c, 'POST', '/c/join', { code: code.toLowerCase() });
  return { c, id: accountId as number };
}
const plan = (kind: string, qty = 1, freq = 'daily', weekdays = 0) => ({ kind, qty, freq, weekdays });
const day = (h: Row, d: string) => h.days.find((x: Row) => x.date === d);

test('rules: alternate days, weekdays, leap month, distance', () => {
  const p = { kind: 'milk' as const, qty: 1, freq: 'alternate' as const, weekdays: 0, start_date: '2026-12-31', end_date: null };
  assert.deepEqual(['2026-12-30', '2026-12-31', '2027-01-01', '2027-01-02'].map((d) => isPlanned(p, d)), [false, true, false, true]);
  assert.equal(weekday('2026-12-25'), 4); // Friday
  assert.ok(isPlanned({ ...p, freq: 'weekdays', weekdays: 1 << 4 }, '2027-01-01'));
  assert.equal(monthDays('2028-02').length, 29);
  assert.ok(Math.abs(kmBetween({ lat: 22.3, lng: 70.8 }, { lat: 22.31, lng: 70.8 }) - 1.11) < 0.01);
});

test('whole path: register, join, choose, deliver, hisab, pay', async () => {
  const { v, code } = await shop();
  assert.match(code, /^SHIV\d{2}$/);
  assert.equal((await call(null, 'GET', `/public/vendors/${code}`)).name, 'Shiv Suppliers');
  const { c, id } = await join(code);
  assert.deepEqual(await call(c, 'PUT', `/c/accounts/${id}/plan`, { items: [plan('jar_tap', 1, 'alternate'), plan('milk', 2)] }), { from: '2026-12-10' });

  let list = await call(v, 'GET', '/v/day');
  assert.equal(list.stops.length, 1);
  assert.equal(list.stops[0].items.length, 2);
  await call(v, 'POST', '/v/mark', { accountId: id, date: '2026-12-10', status: 'delivered', empties: 0 });
  at('2026-12-11T10:00');
  await call(v, 'POST', '/v/mark', { accountId: id, date: '2026-12-11', status: 'delivered' }); // only milk
  at('2026-12-12T10:00');
  await call(v, 'POST', '/v/mark', { accountId: id, date: '2026-12-12', status: 'missed' });

  let h = await call(c, 'GET', `/c/accounts/${id}/hisab`);
  assert.equal(h.total, 4000 + 6000 + 6000);
  assert.deepEqual([day(h, '2026-12-10').state, day(h, '2026-12-12').state, day(h, '2026-12-13').state, day(h, '2026-12-09').state], ['delivered', 'missed', 'coming', 'none']);
  assert.equal(h.jars, 1);

  // A missed day marked delivered later, with the empty jar back.
  await call(v, 'POST', '/v/mark', { accountId: id, date: '2026-12-12', status: 'delivered', empties: 1 });
  h = await call(c, 'GET', `/c/accounts/${id}/hisab`);
  assert.equal(h.toPay, 26000);
  assert.equal(h.jars, 1);

  // Claiming does not lower the balance; the vendor confirming does.
  await call(c, 'POST', `/c/accounts/${id}/payments`, { key: randomUUID(), amount: 20000, method: 'upi' });
  let money = await call(v, 'GET', '/v/money');
  assert.deepEqual([money.total, money.claims.length], [26000, 1]);
  await call(v, 'POST', `/v/payments/${money.claims[0].id}/answer`, { got: true });
  await call(v, 'POST', `/v/payments/${money.claims[0].id}/answer`, { got: true }, 409);
  money = await call(v, 'GET', '/v/money');
  assert.deepEqual([money.total, money.received, money.claims.length], [6000, 20000, 0]);

  // Next month starts with what was left.
  at('2027-01-02T10:00');
  h = await call(c, 'GET', `/c/accounts/${id}/hisab?month=2027-01`);
  assert.deepEqual([h.previous, h.total, h.toPay], [6000, 0, 6000]);
});

test('a price change keeps the old days at the old price', async () => {
  const { v, code } = await shop();
  const { c, id } = await join(code);
  await call(c, 'PUT', `/c/accounts/${id}/plan`, { items: [plan('jar_plain', 2)] });
  await call(v, 'POST', '/v/mark', { accountId: id, date: '2026-12-10', status: 'delivered' });
  at('2026-12-11T09:00');
  await call(v, 'PATCH', '/v/settings', { prices: { jar_plain: 3500 } });
  await call(v, 'POST', '/v/mark', { accountId: id, date: '2026-12-11', status: 'delivered' });
  const h = await call(c, 'GET', `/c/accounts/${id}/hisab`);
  assert.deepEqual(h.lines.map((l: Row) => [l.price, l.amount]), [[3000, 6000], [3500, 7000]]);
  // Undo and mark again an already marked old day: it keeps its price.
  await call(v, 'POST', '/v/mark', { accountId: id, date: '2026-12-10', status: 'open' });
  await call(v, 'POST', '/v/mark', { accountId: id, date: '2026-12-10', status: 'delivered' });
  assert.equal((await call(c, 'GET', `/c/accounts/${id}/hisab`)).total, 13000);
});

test('skip and plan changes respect the cutoff time', async () => {
  const { v, code } = await shop();
  const { c, id } = await join(code);
  await call(c, 'PUT', `/c/accounts/${id}/plan`, { items: [plan('jar_tap', 1, 'alternate')] });
  await call(c, 'POST', `/c/accounts/${id}/skip`, { date: '2026-12-12', on: true });
  assert.equal(day(await call(c, 'GET', `/c/accounts/${id}/hisab`), '2026-12-12').state, 'skipped');
  assert.equal((await call(v, 'GET', '/v/day?date=2026-12-12')).stops[0].status, 'skipped');
  await call(c, 'POST', `/c/accounts/${id}/skip`, { date: '2026-12-12', on: false });
  at('2026-12-12T08:30');
  await call(c, 'POST', `/c/accounts/${id}/skip`, { date: '2026-12-12', on: true }, 409);
  // Saving the same plan again must not move the alternate days.
  await call(c, 'PUT', `/c/accounts/${id}/plan`, { items: [plan('jar_tap', 1, 'alternate')] });
  assert.equal(day(await call(c, 'GET', `/c/accounts/${id}/hisab`), '2026-12-14').state, 'coming');
  // A real change after the cutoff starts tomorrow, today stays.
  assert.equal((await call(c, 'PUT', `/c/accounts/${id}/plan`, { items: [plan('jar_plain', 3)] })).from, '2026-12-13');
  assert.equal((await call(v, 'GET', '/v/day')).stops[0].items[0].kind, 'jar_tap');
  assert.equal((await call(v, 'GET', '/v/day?date=2026-12-13')).stops[0].items[0].qty, 3);
  assert.deepEqual((await call(c, 'GET', '/c/me')).accounts[0].plan, [plan('jar_plain', 3)]);
});

test('orders are accepted at once, repeated taps make one order, fee is charged on delivery', async () => {
  const { v, code } = await shop();
  const { c, id } = await join(code);
  at('2026-12-10T10:42');
  const body = { key: randomUUID(), immediate: true, items: [{ kind: 'jar_tap', qty: 1 }, { kind: 'milk', qty: 1 }] };
  const [a, b] = await Promise.all([call(c, 'POST', `/c/accounts/${id}/orders`, body), call(c, 'POST', `/c/accounts/${id}/orders`, body)]);
  assert.equal(a.id, b.id);
  assert.equal(a.total, 4000 + 3000 + 2000);
  assert.equal(sent.length, 1);
  const o = (await call(v, 'GET', '/v/orders')).orders[0];
  assert.equal(o.phone, '9000000002');
  await call(v, 'POST', '/v/mark', { accountId: id, orderId: o.id, date: '2026-12-10', status: 'delivered', empties: 0 });
  assert.equal((await call(c, 'GET', '/c/me')).accounts[0].balance, 9000);
  await call(v, 'POST', '/v/mark', { accountId: id, orderId: o.id, date: '2026-12-10', status: 'open' });
  assert.equal((await call(c, 'GET', '/c/me')).accounts[0].balance, 0);
  await call(v, 'POST', `/v/orders/${o.id}/cancel`, {});
  await call(v, 'POST', `/v/orders/${o.id}/cancel`, {}, 409);
  // After the cutoff a normal order comes tomorrow, or after a holiday.
  await call(v, 'POST', '/v/holidays', { date: '2026-12-11', on: true });
  assert.equal((await call(c, 'POST', `/c/accounts/${id}/orders`, { ...body, key: randomUUID(), immediate: false })).date, '2026-12-12');
  // No immediate orders at night.
  at('2026-12-10T21:00');
  assert.equal((await call(c, 'GET', '/c/me')).accounts[0].vendor.immediateOn, false);
  await call(c, 'POST', `/c/accounts/${id}/orders`, { ...body, key: randomUUID() }, 409);
});

test('need it tomorrow: yes and no, with and without a plan', async () => {
  const { v, code } = await shop();
  const { c, id } = await join(code);
  at('2026-12-10T23:00');
  const tomorrow = async () => (await call(c, 'GET', '/c/me')).accounts[0].tomorrow;
  assert.deepEqual(await tomorrow(), { date: '2026-12-11', state: 'none', items: [] });
  const body = () => ({ key: randomUUID(), immediate: false, tomorrow: true, items: [{ kind: 'jar_tap', qty: 2 }] });
  const o = await call(c, 'POST', `/c/accounts/${id}/orders`, body());
  assert.equal(o.date, '2026-12-11');
  const other = await join(code, '9000000003');
  await call(other.c, 'DELETE', `/c/orders/${o.id}`, undefined, 409);
  await call(c, 'DELETE', `/c/orders/${o.id}`);
  assert.equal((await call(v, 'GET', '/v/day?date=2026-12-11')).stops.length, 0);
  // Early in the morning "tomorrow" is still the next day, not today's round.
  at('2026-12-11T06:00');
  const late = await call(c, 'POST', `/c/accounts/${id}/orders`, body());
  assert.equal(late.date, '2026-12-12');
  at('2026-12-12T09:00');
  await call(c, 'DELETE', `/c/orders/${late.id}`, undefined, 409);
  await call(c, 'PUT', `/c/accounts/${id}/plan`, { items: [plan('jar_plain')] });
  assert.deepEqual(await tomorrow(), { date: '2026-12-13', state: 'coming', items: [{ kind: 'jar_plain', qty: 1 }] });
  await call(c, 'POST', `/c/accounts/${id}/skip`, { date: '2026-12-13', on: true });
  assert.equal((await tomorrow()).state, 'skipped');
  await call(v, 'POST', '/v/holidays', { date: '2026-12-13', on: true });
  assert.equal((await tomorrow()).state, 'holiday');
  await call(c, 'POST', `/c/accounts/${id}/orders`, body(), 409);
});

test('jars: a second jar on the same day is not taken as an empty back, and empties can come back any time', async () => {
  const { v, code } = await shop();
  const { c, id } = await join(code);
  await call(c, 'PUT', `/c/accounts/${id}/plan`, { items: [plan('jar_plain')] });
  await call(c, 'POST', `/c/accounts/${id}/orders`, { key: randomUUID(), immediate: false, items: [{ kind: 'jar_plain', qty: 1 }] });
  const stops = async () => (await call(v, 'GET', '/v/day')).stops as Row[];
  const done = async (s: Row) => call(v, 'POST', '/v/mark', { accountId: id, orderId: s.orderId, date: '2026-12-10', status: 'delivered' });
  for (const s of await stops()) await done(s);
  const customer = async () => { const x = await call(v, 'GET', `/v/customers/${id}`); return [x.jars, x.takenToday]; };
  assert.deepEqual(await customer(), [2, 0]);

  at('2026-12-11T07:00');
  assert.equal((await stops())[0]!.empties, 1); // the usual count, shown before Done
  await call(v, 'PUT', `/v/customers/${id}/empties`, { qty: 3 }, 409);
  await call(v, 'PUT', `/v/customers/${id}/empties`, { qty: 2 });
  assert.deepEqual(await customer(), [0, 2]);
  assert.equal((await stops())[0]!.empties, 0);
  await call(v, 'PUT', `/v/customers/${id}/empties`, { qty: 1 }); // a wrong count put right
  assert.deepEqual(await customer(), [1, 1]);
  assert.equal((await call(v, 'GET', '/v/me')).jarsAtHomes, 1);
});

test('delivery people see only their houses, never money, and stop working when removed', async () => {
  const { v, code } = await shop();
  const one = await join(code), two = await join(code, '9000000003');
  for (const x of [one, two]) await call(x.c, 'PUT', `/c/accounts/${x.id}/plan`, { items: [plan('jar_tap')] });
  await call(null, 'POST', '/auth/otp', { phone: '9000000010', role: 'delivery' }, 404);
  const { id: raju } = await call(v, 'POST', '/v/people', { name: 'Raju', phone: '9000000010' });
  await call(v, 'POST', '/v/people', { name: 'Again', phone: '9000000010' }, 409);
  const { id: amit } = await call(v, 'POST', '/v/people', { name: 'Amit', phone: '9000000011' });
  const r = await login('9000000010', 'delivery'), a = await login('9000000011', 'delivery');
  assert.deepEqual(await call(r, 'GET', '/d/me'), { name: 'Raju', shop: 'Shiv Suppliers', shopPhone: '9000000001' });
  const houses = async (t: string) => (await call(t, 'GET', '/d/day')).stops.map((s: Row) => s.accountId);
  assert.deepEqual(await houses(r), [one.id, two.id]);
  await call(v, 'PUT', `/v/customers/${two.id}/person`, { personId: amit });
  assert.deepEqual(await houses(r), [one.id]);
  assert.deepEqual(await houses(a), [one.id, two.id]);
  assert.doesNotMatch(JSON.stringify(await call(r, 'GET', '/d/day')), /price|fee|amount|balance/);

  const mark = (accountId: number, date = '2026-12-10') => ({ accountId, orderId: null, date, status: 'delivered' });
  await call(r, 'POST', '/d/mark', mark(two.id), 404);
  await call(r, 'POST', '/d/mark', mark(one.id, '2026-12-09'), 409);
  await call(r, 'POST', '/d/mark', mark(one.id));
  const stop = (await call(v, 'GET', '/v/day')).stops[0];
  assert.deepEqual([stop.status, stop.by], ['delivered', 'Raju']);
  assert.equal((await call(one.c, 'GET', '/c/me')).accounts[0].balance, 4000);
  assert.deepEqual((await call(v, 'GET', '/v/people')).people.map((p: Row) => [p.name, p.customers, p.doneToday]), [['Raju', 0, 1], ['Amit', 1, 0]]);
  for (const path of ['/v/me', '/v/money', '/v/customers', '/c/me']) await call(r, 'GET', path, undefined, 401);

  // Another shop can't touch them.
  const other = await shop('9000000005', 'Other Water');
  await call(other.v, 'DELETE', `/v/people/${raju}`, undefined, 404);
  const far = await join(other.code, '9000000006');
  await call(other.v, 'PUT', `/v/customers/${far.id}/person`, { personId: raju }, 404);
  await call(r, 'POST', '/d/mark', mark(far.id), 404);

  await call(v, 'DELETE', `/v/people/${raju}`);
  await call(v, 'DELETE', `/v/people/${amit}`);
  await call(r, 'GET', '/d/day', undefined, 401);
  await call(null, 'POST', '/auth/otp', { phone: '9000000010', role: 'delivery' }, 404);
  assert.equal((await call(v, 'GET', '/v/day')).stops[0].by, 'Raju');
  assert.equal((await call(v, 'GET', '/v/customers')).customers.find((x: Row) => x.id === two.id).personId, null);
  await call(v, 'POST', '/v/people', { name: 'Raju', phone: '9000000010' });
});

test('the vendor sees the PIN code with the address', async () => {
  const { v, code } = await shop();
  const { c } = await join(code);
  await call(c, 'PUT', '/c/me', { name: 'Ramesh', address: '12 Shanti Nagar', pincode: '380015' });
  assert.equal((await call(c, 'GET', '/c/me')).pincode, '380015');
  assert.equal((await call(v, 'GET', '/v/customers')).customers[0].address, '12 Shanti Nagar, 380015');
  await call(c, 'PUT', '/c/me', { name: 'Ramesh', address: '12 Shanti Nagar', pincode: '012345' }, 400);
});

test('orders outside the area or while paused are refused', async () => {
  const { v, code } = await shop();
  const { c, id } = await join(code);
  await call(v, 'PATCH', '/v/settings', { lat: 22.3, lng: 70.8, radiusKm: 3 });
  await call(c, 'PUT', '/c/me', { name: 'R', address: 'Far', lat: 22.4, lng: 70.8 });
  const order = () => ({ key: randomUUID(), immediate: false, items: [{ kind: 'milk', qty: 1 }] });
  assert.equal((await call(c, 'POST', `/c/accounts/${id}/orders`, order(), 409)).code, 'outside_area');
  assert.equal((await call(c, 'GET', '/c/vendors?kind=milk')).vendors.length, 0);
  await call(c, 'PUT', '/c/me', { name: 'R', address: 'Near', lat: 22.31, lng: 70.8 });
  assert.equal((await call(c, 'GET', '/c/vendors?kind=milk')).vendors[0].accountId, id);
  await call(v, 'PATCH', '/v/settings', { paused: true });
  assert.equal((await call(c, 'POST', `/c/accounts/${id}/orders`, order(), 409)).code, 'vendor_paused');
});

test('holiday: nothing is on the list and customers are told once', async () => {
  const { v, code } = await shop();
  const { c, id } = await join(code);
  await call(c, 'PUT', `/c/accounts/${id}/plan`, { items: [plan('milk')] });
  await call(v, 'POST', '/v/holidays', { date: '2026-12-15', on: true });
  await call(v, 'POST', '/v/holidays', { date: '2026-12-15', on: true });
  assert.equal(sent.length, 1);
  assert.equal((await call(v, 'GET', '/v/day?date=2026-12-15')).stops.length, 0);
  assert.equal(day(await call(c, 'GET', `/c/accounts/${id}/hisab`), '2026-12-15').state, 'holiday');
});

test('jars: owned, at homes', async () => {
  const { v, code } = await shop();
  const { c, id } = await join(code);
  await call(c, 'PUT', `/c/accounts/${id}/plan`, { items: [plan('jar_plain', 3), plan('milk', 4)] });
  await call(v, 'PATCH', '/v/settings', { totalJars: 100 });
  await call(v, 'POST', '/v/mark', { accountId: id, date: '2026-12-10', status: 'delivered', empties: 1 });
  const me = await call(v, 'GET', '/v/me');
  assert.deepEqual([me.totalJars, me.jarsAtHomes], [100, 2]);
  // Not told how many came back: one for each full jar, but never more than the house had.
  at('2026-12-11T09:00');
  await call(v, 'POST', '/v/mark', { accountId: id, date: '2026-12-11', status: 'delivered' });
  assert.equal((await call(v, 'GET', '/v/day')).stops[0].empties, 2);
  assert.equal((await call(v, 'GET', '/v/me')).jarsAtHomes, 3);
});

test('customer without a phone is managed by the vendor; others are not', async () => {
  const { v, code } = await shop();
  const { accountId } = await call(v, 'POST', '/v/customers', { name: 'Ba', address: '3 Lake View', items: [plan('milk', 1)] });
  assert.equal((await call(v, 'GET', '/v/day')).stops[0].name, 'Ba');
  await call(v, 'PUT', `/v/customers/${accountId}/plan`, { items: [plan('jar_plain', 1)] });
  const { id } = await join(code);
  await call(v, 'PUT', `/v/customers/${id}/plan`, { items: [plan('milk')] }, 403);
});

test('one vendor or customer can never reach another one', async () => {
  const one = await shop(), two = await shop('9000000003', 'Patel Dairy');
  const { c, id } = await join(one.code);
  const other = await join(two.code, '9000000004');
  await call(c, 'PUT', `/c/accounts/${id}/plan`, { items: [plan('milk')] });
  await call(two.v, 'GET', `/v/customers/${id}`, undefined, 404);
  await call(two.v, 'POST', '/v/mark', { accountId: id, date: '2026-12-10', status: 'delivered' }, 404);
  await call(two.v, 'POST', '/v/payments', { accountId: id, key: randomUUID(), amount: 1000, method: 'cash' }, 404);
  for (const [m, p, b] of [['GET', 'hisab'], ['PUT', 'plan', { items: [] }], ['POST', 'skip', { date: '2026-12-20', on: true }], ['POST', 'stop', {}]] as const) {
    await call(other.c, m, `/c/accounts/${id}/${p}`, b, 404);
  }
  await call(c, 'GET', '/v/me', undefined, 401);
  await call(one.v, 'GET', '/c/me', undefined, 401);
  await call(null, 'GET', '/c/me', undefined, 401);
});

test('login: wrong codes run out, codes work once, too many requests are refused', async () => {
  const phone = '9000000009';
  await call(null, 'POST', '/auth/otp', { phone, role: 'customer' });
  const code = codes.get(phone)!, wrong = code === '111111' ? '222222' : '111111';
  const tries = await Promise.all(Array.from({ length: 8 }, () => app.inject({ method: 'POST', url: '/auth/verify', payload: { phone, role: 'customer', code: wrong } })));
  assert.equal(tries.filter((t) => t.json().code === 'code_wrong').length, 5);
  assert.equal((await call(null, 'POST', '/auth/verify', { phone, role: 'customer', code }, 400)).code, 'code_expired');
  await login(phone, 'customer');
  await call(null, 'POST', '/auth/verify', { phone, role: 'customer', code: codes.get(phone) }, 400);
  for (let i = 0; i < 3; i++) await call(null, 'POST', '/auth/otp', { phone, role: 'customer' });
  await call(null, 'POST', '/auth/otp', { phone, role: 'customer' }, 429);
  await call(null, 'POST', '/auth/otp', { phone: '12345', role: 'customer' }, 400);
});

test('stopping keeps the hisab; deleting removes who it was', async () => {
  const { v, code } = await shop();
  const { c, id } = await join(code);
  await call(c, 'PUT', `/c/accounts/${id}/plan`, { items: [plan('milk', 2)] });
  await call(v, 'POST', '/v/mark', { accountId: id, date: '2026-12-10', status: 'delivered' });
  await call(c, 'POST', `/c/accounts/${id}/stop`, {});
  assert.equal((await call(v, 'GET', '/v/day?date=2026-12-11')).stops.length, 0);
  assert.equal((await call(c, 'GET', `/c/accounts/${id}/hisab`)).toPay, 6000);
  await call(c, 'POST', `/c/accounts/${id}/payments`, { key: randomUUID(), amount: 6000, method: 'cash' });
  await call(c, 'DELETE', '/c/me');
  await call(c, 'GET', '/c/me', undefined, 401);
  const kept = (await call(v, 'GET', '/v/customers')).customers[0];
  assert.deepEqual([kept.name, kept.phone, kept.address, kept.balance], ['Deleted customer', null, null, 6000]);
  await call(v, 'DELETE', '/v/me');
  await call(null, 'GET', `/public/vendors/${code}`, undefined, 404);
});
