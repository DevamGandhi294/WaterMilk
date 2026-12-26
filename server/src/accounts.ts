import { Refuse, type Queryable } from './ctx.ts';
import type { Row } from './db.ts';
import { addDays, amountOf, indiaTime, isPlanned, monthDays, type Kind, type Plan } from './rules.ts';

export interface Item { kind: Kind; qty: number; price: number }

export async function prices(q: Queryable, vendorId: number): Promise<Partial<Record<Kind, number>>> {
  const { rows } = await q.query('SELECT kind, price FROM products WHERE vendor_id = $1 AND active', [vendorId]);
  return Object.fromEntries(rows.map((r) => [r.kind, r.price]));
}

/** Prices of the products sold now, as they were on `date`. */
async function pricesOn(q: Queryable, vendorId: number, date: string) {
  const now = await prices(q, vendorId);
  const { rows } = await q.query(
    'SELECT DISTINCT ON (kind) kind, price FROM price_history WHERE vendor_id = $1 AND from_date <= $2 ORDER BY kind, from_date DESC', [vendorId, date]);
  for (const r of rows) if (now[r.kind as Kind]) now[r.kind as Kind] = r.price;
  return now;
}

export async function plansOf(q: Queryable, accountIds: number[]) {
  const { rows } = await q.query('SELECT * FROM plans WHERE account_id = ANY($1) ORDER BY id', [accountIds]);
  return Map.groupBy(rows as (Plan & Row)[], (p) => p.account_id as number);
}

/** The plan a person sees and edits: what is running on `date` or starts later. */
export const currentPlan = (plans: Plan[], date: string) =>
  plans.filter((p) => p.end_date === null || p.end_date >= addDays(date, 1))
    .map(({ kind, qty, freq, weekdays }) => ({ kind, qty, freq, weekdays }));

/** Today can still change until the vendor's cutoff time. After that, changes start tomorrow. */
export function firstOpenDate(now: Date, cutoff: string) {
  const t = indiaTime(now);
  return t.time < cutoff ? t.date : addDays(t.date, 1);
}

export interface PlanItem { kind: Kind; qty: number; freq: Plan['freq']; weekdays: number }

export async function setPlan(q: Queryable, account: Row, items: PlanItem[], from: string) {
  await q.query('SELECT 1 FROM accounts WHERE id = $1 FOR UPDATE', [account.id]);
  const price = await prices(q, account.vendor_id);
  if (new Set(items.map((i) => i.kind)).size !== items.length) throw new Refuse(400, 'bad_input', 'a product appears twice');
  for (const i of items) if (!price[i.kind]) throw new Refuse(400, 'not_sold');
  const open = (await q.query(
    'SELECT * FROM plans WHERE account_id = $1 AND (end_date IS NULL OR end_date >= $2)', [account.id, from])).rows as (Plan & Row)[];
  // An unchanged line is left alone, so saving again does not shift the alternate days.
  const same = (p: Plan, i: PlanItem) => p.end_date === null && p.kind === i.kind && p.qty === i.qty && p.freq === i.freq && p.weekdays === i.weekdays;
  for (const p of open) {
    if (items.some((i) => same(p, i))) continue;
    if (p.start_date >= from) await q.query('DELETE FROM plans WHERE id = $1', [p.id]);
    else await q.query('UPDATE plans SET end_date = $2 WHERE id = $1', [p.id, addDays(from, -1)]);
  }
  for (const i of items) {
    if (open.some((p) => same(p, i))) continue;
    await q.query('INSERT INTO plans (account_id, kind, qty, freq, weekdays, start_date) VALUES ($1, $2, $3, $4, $5, $6)',
      [account.id, i.kind, i.qty, i.freq, i.freq === 'weekdays' ? i.weekdays : 0, from]);
  }
}

/** What the customer owes now, from all months: delivered minus confirmed payments. Can be negative (advance). */
export async function balances(q: Queryable, accountIds: number[]): Promise<Map<number, number>> {
  const { rows } = await q.query(
    `SELECT a.id,
       coalesce((SELECT sum(amount) FROM deliveries WHERE account_id = a.id), 0)
       - coalesce((SELECT sum(amount) FROM payments WHERE account_id = a.id AND status = 'confirmed'), 0) AS balance
     FROM accounts a WHERE a.id = ANY($1)`, [accountIds]);
  return new Map(rows.map((r) => [r.id, r.balance]));
}

export async function jarsAtHome(q: Queryable, accountId: number): Promise<number> {
  const { rows } = await q.query(
    `SELECT coalesce((SELECT sum(qty) FROM deliveries WHERE account_id = $1 AND status = 'delivered' AND kind IN ('jar_plain', 'jar_tap')), 0)
       - coalesce((SELECT sum(qty) FROM empties WHERE account_id = $1), 0)
       - coalesce((SELECT sum(qty) FROM jar_returns WHERE account_id = $1), 0) AS n`, [accountId]);
  return Math.max(0, rows[0]!.n);
}

/**
 * Jars at each home that came on an earlier day and are not back yet.
 * A jar given today is still full, so it is never expected back today.
 */
export async function oldJars(q: Queryable, accountIds: number[], date: string): Promise<Map<number, number>> {
  const { rows } = await q.query(
    `SELECT a.id, greatest(0,
       coalesce((SELECT sum(qty) FROM deliveries WHERE account_id = a.id AND date < $2 AND status = 'delivered' AND kind IN ('jar_plain', 'jar_tap')), 0)
       - coalesce((SELECT sum(qty) FROM empties WHERE account_id = a.id), 0)
       - coalesce((SELECT sum(qty) FROM jar_returns WHERE account_id = a.id), 0)) AS n
     FROM accounts a WHERE a.id = ANY($1)`, [accountIds, date]);
  return new Map(rows.map((r) => [r.id, r.n]));
}

export const jarCount = (items: { kind: Kind; qty: number }[]) => items.reduce((n, i) => n + (i.kind === 'milk' ? 0 : i.qty), 0);

/** Jars out with all of a vendor's customers together. */
export async function jarsAtHomes(q: Queryable, vendorId: number): Promise<number> {
  const { rows } = await q.query(
    `SELECT coalesce(sum(greatest(0, given - back)), 0) AS n FROM (
       SELECT coalesce((SELECT sum(qty) FROM deliveries WHERE account_id = a.id AND status = 'delivered' AND kind IN ('jar_plain', 'jar_tap')), 0) AS given,
              coalesce((SELECT sum(qty) FROM empties WHERE account_id = a.id), 0) + coalesce((SELECT sum(qty) FROM jar_returns WHERE account_id = a.id), 0) AS back
       FROM accounts a WHERE a.vendor_id = $1) t`, [vendorId]);
  return rows[0]!.n;
}

/** Every day of one month, the total, and what is left to pay. */
export async function hisab(q: Queryable, account: Row, month: string, today: string) {
  const days = monthDays(month);
  const first = days[0]!, last = days.at(-1)!;
  const [given, plans, skips, holidays, paid, before, price] = await Promise.all([
    q.query('SELECT date, kind, qty, price, amount, status, order_id, marked_at FROM deliveries WHERE account_id = $1 AND date BETWEEN $2 AND $3 ORDER BY id', [account.id, first, last]),
    plansOf(q, [account.id]),
    q.query('SELECT date FROM skips WHERE account_id = $1 AND date BETWEEN $2 AND $3', [account.id, first, last]),
    q.query('SELECT date FROM holidays WHERE vendor_id = $1 AND date BETWEEN $2 AND $3', [account.vendor_id, first, last]),
    q.query(`SELECT id, date, amount, method, status FROM payments WHERE account_id = $1 AND date BETWEEN $2 AND $3 AND status <> 'rejected' ORDER BY id`, [account.id, first, last]),
    q.query(`SELECT coalesce((SELECT sum(amount) FROM deliveries WHERE account_id = $1 AND date < $2), 0)
        - coalesce((SELECT sum(amount) FROM payments WHERE account_id = $1 AND date < $2 AND status = 'confirmed'), 0) AS n`, [account.id, first]),
    prices(q, account.vendor_id),
  ]);
  const byDate = Map.groupBy(given.rows, (r) => r.date as string);
  const skipped = new Set(skips.rows.map((r) => r.date)), closed = new Set(holidays.rows.map((r) => r.date));
  const active = account.status === 'active';

  const list = days.map((date) => {
    const rows = byDate.get(date) ?? [];
    const items = rows.map((r) => ({ kind: r.kind, qty: r.qty, price: r.price, amount: r.amount, status: r.status, extra: r.order_id !== null, at: r.marked_at }));
    const planned = date >= today && active ? (plans.get(account.id) ?? []).filter((p) => isPlanned(p, date)) : [];
    const planMarked = rows.some((r) => r.order_id === null);
    let state = 'none';
    if (rows.some((r) => r.status === 'delivered')) state = 'delivered';
    else if (rows.length) state = 'missed';
    else if (planned.length) state = closed.has(date) ? 'holiday' : skipped.has(date) ? 'skipped' : 'coming';
    return {
      date, state, items,
      coming: planMarked ? [] : planned.map((p) => ({ kind: p.kind, qty: p.qty, amount: amountOf(p.kind, p.qty, price[p.kind] ?? 0) })),
    };
  });

  const sums = new Map<string, { kind: string; qty: number; price: number; amount: number }>();
  for (const r of given.rows) {
    if (r.status !== 'delivered') continue;
    const k = `${r.kind}/${r.price}`, s = sums.get(k) ?? { kind: r.kind, qty: 0, price: r.price, amount: 0 };
    s.qty += r.qty; s.amount += r.amount;
    sums.set(k, s);
  }
  const lines = [...sums.values()];
  const total = lines.reduce((a, l) => a + l.amount, 0);
  const received = paid.rows.filter((p) => p.status === 'confirmed').reduce((a, p) => a + p.amount, 0);
  const previous = before.rows[0]!.n as number;
  return { month, days: list, lines, total, previous, received, toPay: previous + total - received, payments: paid.rows };
}

/** Everything a vendor delivers on one date, one entry per house, plus one per extra order. */
export async function dayList(q: Queryable, vendorId: number, date: string) {
  const [accounts, skips, closed, orders, given, back, extra] = await Promise.all([
    q.query(`SELECT a.id, a.status, a.vendor_id, a.person_id AS "personId", p.name AS person, c.name, nullif(concat_ws(', ', c.address, c.pincode), '') AS address, c.phone, c.lat, c.lng FROM accounts a JOIN customers c ON c.id = a.customer_id
             LEFT JOIN delivery_people p ON p.id = a.person_id WHERE a.vendor_id = $1 ORDER BY a.id`, [vendorId]),
    q.query('SELECT s.account_id FROM skips s JOIN accounts a ON a.id = s.account_id WHERE a.vendor_id = $1 AND s.date = $2', [vendorId, date]),
    q.query('SELECT 1 FROM holidays WHERE vendor_id = $1 AND date = $2', [vendorId, date]),
    q.query(`SELECT o.* FROM orders o JOIN accounts a ON a.id = o.account_id WHERE a.vendor_id = $1 AND o.date = $2 AND o.status <> 'cancelled' ORDER BY o.id`, [vendorId, date]),
    q.query('SELECT d.*, p.name AS by FROM deliveries d JOIN accounts a ON a.id = d.account_id LEFT JOIN delivery_people p ON p.id = d.marked_by WHERE a.vendor_id = $1 AND d.date = $2 AND d.order_id IS NULL', [vendorId, date]),
    q.query('SELECT e.account_id, e.order_id, e.qty FROM empties e JOIN accounts a ON a.id = e.account_id WHERE a.vendor_id = $1 AND e.date = $2', [vendorId, date]),
    q.query('SELECT DISTINCT d.order_id, d.marked_by, p.name AS by FROM deliveries d JOIN accounts a ON a.id = d.account_id LEFT JOIN delivery_people p ON p.id = d.marked_by WHERE a.vendor_id = $1 AND d.date = $2 AND d.order_id IS NOT NULL', [vendorId, date]),
  ]);
  const plans = await plansOf(q, accounts.rows.map((a) => a.id));
  const price = await pricesOn(q, vendorId, date);
  const skipped = new Set(skips.rows.map((r) => r.account_id));
  const done = Map.groupBy(given.rows, (r) => r.account_id as number);
  const holiday = closed.rows.length > 0;
  const stops: Row[] = [];
  for (const { status: accountStatus, vendor_id: _, id, ...who } of accounts.rows) {
    const marked = done.get(id);
    if (marked) {
      stops.push({ accountId: id, orderId: null, ...who, status: marked[0]!.status, by: marked[0]!.by, byId: marked[0]!.marked_by, items: marked.map(({ kind, qty, price }) => ({ kind, qty, price })) });
    } else if (accountStatus === 'active' && !holiday) {
      const items = (plans.get(id) ?? []).filter((p) => isPlanned(p, date) && price[p.kind]).map((p) => ({ kind: p.kind, qty: p.qty, price: price[p.kind]! }));
      if (items.length) stops.push({ accountId: id, orderId: null, ...who, status: skipped.has(id) ? 'skipped' : 'open', items });
    }
    for (const o of orders.rows.filter((o) => o.account_id === id)) {
      const who2 = extra.rows.find((e) => e.order_id === o.id);
      stops.push({ accountId: id, orderId: o.id, ...who, status: o.status, by: who2?.by ?? null, byId: who2?.marked_by ?? null, items: o.items, immediate: o.immediate, dueBy: o.due_by, fee: o.fee });
    }
  }
  const old = await oldJars(q, stops.map((s) => s.accountId), date);
  for (const s of stops) {
    // Before Done this is the usual count, one empty jar back for each full one. After Done it is what was taken.
    s.empties = s.status === 'open' ? Math.min(jarCount(s.items), old.get(s.accountId) ?? 0)
      : back.rows.find((e) => e.account_id === s.accountId && e.order_id === s.orderId)?.qty ?? 0;
  }
  return { date, holiday, stops };
}
