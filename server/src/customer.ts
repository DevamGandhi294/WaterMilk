import { z } from 'zod';
import { requireRole } from './auth.ts';
import { balances, currentPlan, firstOpenDate, hisab, jarsAtHome, plansOf, prices, setPlan } from './accounts.ts';
import { Refuse, idParam, parse, type Ctx, type Queryable } from './ctx.ts';
import { tx, type Row } from './db.ts';
import { addDays, amountOf, immediateHours, indiaTime, isPlanned, kmBetween, type Kind } from './rules.ts';

export const KindIn = z.enum(['jar_plain', 'jar_tap', 'milk']);
export const DateIn = z.iso.date();
export const Month = z.string().regex(/^20\d\d-(0[1-9]|1[0-2])$/);
export const PlanIn = z.object({
  items: z.array(z.object({
    kind: KindIn, qty: z.int().min(1).max(200),
    freq: z.enum(['daily', 'alternate', 'weekdays']), weekdays: z.int().min(0).max(127).default(0),
  }).refine((i) => i.freq !== 'weekdays' || i.weekdays > 0, 'choose at least one day')).max(3),
});
const Lat = z.number().min(-90).max(90), Lng = z.number().min(-180).max(180);
const Text = (max: number) => z.string().trim().min(1).max(max);

const VENDOR = 'id, name, code, address, lat, lng, radius_km, window_from, window_to, cutoff, immediate_on, immediate_fee, upi_id, paused';

/** What anyone may see. The phone number and UPI ID are only for the vendor's own customers. */
async function vendorCard(q: Queryable, v: Row, now: Date) {
  return {
    id: v.id, name: v.name, code: v.code, address: v.address, windowFrom: v.window_from, windowTo: v.window_to, cutoff: v.cutoff,
    immediateOn: v.immediate_on && immediateHours(indiaTime(now).time), immediateFee: v.immediate_fee, paused: v.paused, prices: await prices(q, v.id),
  };
}

export function customerRoutes(ctx: Ctx) {
  const { app, pool, now, messenger } = ctx;

  const findVendor = async (code: string) => {
    const { rows } = await pool.query(`SELECT ${VENDOR} FROM vendors WHERE code = $1 AND deleted_at IS NULL`, [code.trim().toUpperCase()]);
    if (!rows[0]) throw new Refuse(404, 'vendor_not_found');
    return rows[0];
  };

  // Open to everyone: this is what a scanned QR code shows before login.
  app.get('/public/vendors/:code', async (req) => vendorCard(pool, await findVendor((req.params as { code: string }).code), now()));

  app.register(async (r) => {
    r.addHook('onRequest', requireRole(ctx, 'customer'));

    const myAccount = async (q: Queryable, id: number, userId: number, active = true) => {
      const { rows } = await q.query('SELECT * FROM accounts WHERE id = $1 AND customer_id = $2', [id, userId]);
      if (!rows[0]) throw new Refuse(404, 'not_found');
      if (active && rows[0].status !== 'active') throw new Refuse(409, 'vendor_stopped');
      return rows[0];
    };
    const vendorById = async (q: Queryable, id: number) => (await q.query(`SELECT ${VENDOR}, phone FROM vendors WHERE id = $1`, [id])).rows[0]!;

    r.get('/me', async (req) => {
      const me = (await pool.query('SELECT name, phone, address, pincode, lat, lng FROM customers WHERE id = $1', [req.userId])).rows[0]!;
      const accounts = (await pool.query('SELECT * FROM accounts WHERE customer_id = $1 ORDER BY id', [req.userId])).rows;
      const ids = accounts.map((a) => a.id);
      const [plans, owed] = [await plansOf(pool, ids), await balances(pool, ids)];
      const { date } = indiaTime(now());
      const orders = (await pool.query(
        `SELECT id, account_id, date, immediate, due_by, fee, items, status FROM orders WHERE account_id = ANY($1) AND (status = 'open' OR date = $2) ORDER BY id DESC`, [ids, date])).rows;
      const out = [];
      for (const a of accounts) {
        const v = await vendorById(pool, a.vendor_id);
        const mine = plans.get(a.id) ?? [];
        const skips = new Set((await pool.query('SELECT date FROM skips WHERE account_id = $1 AND date >= $2', [a.id, date])).rows.map((x) => x.date));
        const holidays = new Set((await pool.query('SELECT date FROM holidays WHERE vendor_id = $1 AND date >= $2', [a.vendor_id, date])).rows.map((x) => x.date));
        const marked = (await pool.query('SELECT status FROM deliveries WHERE account_id = $1 AND date = $2 AND order_id IS NULL LIMIT 1', [a.id, date])).rows[0];
        let next: string | null = null;
        for (let i = marked ? 1 : 0; i < 60 && !next && a.status === 'active'; i++) {
          const d = addDays(date, i);
          if (!skips.has(d) && !holidays.has(d) && mine.some((p) => isPlanned(p, d))) next = d;
        }
        const tomorrow = addDays(date, 1);
        const planned = mine.filter((p) => isPlanned(p, tomorrow)).map(({ kind, qty }) => ({ kind, qty }));
        out.push({
          id: a.id, status: a.status, balance: owed.get(a.id) ?? 0, plan: a.status === 'active' ? currentPlan(mine, date) : [], next, today: marked?.status ?? null,
          tomorrow: { date: tomorrow, state: holidays.has(tomorrow) ? 'holiday' : !planned.length ? 'none' : skips.has(tomorrow) ? 'skipped' : 'coming', items: planned },
          vendor: { ...(await vendorCard(pool, v, now())), phone: v.phone, upiId: v.upi_id },
          orders: orders.filter((o) => o.account_id === a.id).map((o) => ({ id: o.id, date: o.date, immediate: o.immediate, dueBy: o.due_by, fee: o.fee, items: o.items, status: o.status })),
        });
      }
      return { ...me, date, accounts: out };
    });

    r.put('/me', async (req) => {
      const b = parse(z.object({ name: Text(80), address: Text(200), pincode: z.string().regex(/^[1-9]\d{5}$/).nullable().default(null), lat: Lat.nullable().default(null), lng: Lng.nullable().default(null) }), req.body);
      await pool.query('UPDATE customers SET name = $2, address = $3, lat = $4, lng = $5, pincode = $6 WHERE id = $1', [req.userId, b.name, b.address, b.lat, b.lng, b.pincode]);
      return { ok: true };
    });

    r.post('/join', async (req) => {
      const { code } = parse(z.object({ code: Text(20) }), req.body);
      const v = await findVendor(code);
      const { rows } = await pool.query(
        `INSERT INTO accounts (vendor_id, customer_id) VALUES ($1, $2)
         ON CONFLICT (vendor_id, customer_id) DO UPDATE SET status = 'active' RETURNING id`, [v.id, req.userId]);
      return { accountId: rows[0]!.id };
    });

    r.get('/vendors', async (req) => {
      const { kind } = parse(z.object({ kind: z.enum(['water', 'milk']) }), req.query);
      const me = (await pool.query('SELECT lat, lng FROM customers WHERE id = $1', [req.userId])).rows[0]!;
      if (me.lat === null) return { needLocation: true, vendors: [] };
      const { rows } = await pool.query(
        `SELECT ${VENDOR} FROM vendors v WHERE deleted_at IS NULL AND NOT paused AND code IS NOT NULL AND lat IS NOT NULL
           AND EXISTS (SELECT 1 FROM products p WHERE p.vendor_id = v.id AND p.active AND p.kind = ANY($1))`,
        [kind === 'milk' ? ['milk'] : ['jar_plain', 'jar_tap']]);
      const mine = new Map((await pool.query(`SELECT vendor_id, id FROM accounts WHERE customer_id = $1 AND status = 'active'`, [req.userId])).rows.map((a) => [a.vendor_id, a.id]));
      const near = rows.map((v) => ({ v, km: kmBetween(me as any, v as any) })).filter((x) => x.km <= x.v.radius_km).sort((a, b) => a.km - b.km).slice(0, 10);
      return {
        needLocation: false,
        vendors: await Promise.all(near.map(async ({ v, km }) => ({ ...(await vendorCard(pool, v, now())), km: Math.round(km * 10) / 10, accountId: mine.get(v.id) ?? null }))),
      };
    });

    r.put('/accounts/:id/plan', async (req) => {
      const { items } = parse(PlanIn, req.body);
      return tx(pool, async (q) => {
        const a = await myAccount(q, idParam(req), req.userId);
        const from = firstOpenDate(now(), (await vendorById(q, a.vendor_id)).cutoff);
        await setPlan(q, a, items, from);
        return { from };
      });
    });

    r.get('/accounts/:id/hisab', async (req) => {
      const a = await myAccount(pool, idParam(req), req.userId, false);
      const { date } = indiaTime(now());
      const { month } = parse(z.object({ month: Month.default(date.slice(0, 7)) }), req.query);
      const cutoff = (await vendorById(pool, a.vendor_id)).cutoff;
      return { ...(await hisab(pool, a, month, date)), skipFrom: firstOpenDate(now(), cutoff), jars: await jarsAtHome(pool, a.id), balance: (await balances(pool, [a.id])).get(a.id) };
    });

    r.post('/accounts/:id/skip', async (req) => {
      const { date, on } = parse(z.object({ date: DateIn, on: z.boolean() }), req.body);
      const a = await myAccount(pool, idParam(req), req.userId);
      if (date < firstOpenDate(now(), (await vendorById(pool, a.vendor_id)).cutoff)) throw new Refuse(409, 'too_late');
      if (on) await pool.query('INSERT INTO skips VALUES ($1, $2) ON CONFLICT DO NOTHING', [a.id, date]);
      else await pool.query('DELETE FROM skips WHERE account_id = $1 AND date = $2', [a.id, date]);
      return { ok: true };
    });

    r.post('/accounts/:id/orders', async (req) => {
      const b = parse(z.object({
        key: z.uuid(), immediate: z.boolean(), tomorrow: z.boolean().default(false),
        items: z.array(z.object({ kind: KindIn, qty: z.int().min(1).max(200) })).min(1).max(3),
      }), req.body);
      if (new Set(b.items.map((i) => i.kind)).size !== b.items.length) throw new Refuse(400, 'bad_input', 'a product appears twice');
      const a = await myAccount(pool, idParam(req), req.userId);
      const v = await vendorById(pool, a.vendor_id);
      const me = (await pool.query('SELECT name, address, lat, lng FROM customers WHERE id = $1', [req.userId])).rows[0]!;
      if (!me.address) throw new Refuse(409, 'address_needed');
      if (v.paused) throw new Refuse(409, 'vendor_paused');
      const t = indiaTime(now());
      if (b.immediate && !(v.immediate_on && immediateHours(t.time))) throw new Refuse(409, 'no_immediate');
      if (v.lat !== null && me.lat !== null && kmBetween(v as any, me as any) > v.radius_km) throw new Refuse(409, 'outside_area');
      const price = await prices(pool, v.id);
      const items = b.items.map((i) => {
        const p = price[i.kind as Kind];
        if (!p) throw new Refuse(400, 'not_sold');
        return { ...i, price: p };
      });
      let date = b.immediate ? t.date : b.tomorrow ? addDays(t.date, 1) : firstOpenDate(now(), v.cutoff);
      const closed = new Set((await pool.query('SELECT date FROM holidays WHERE vendor_id = $1 AND date >= $2', [v.id, t.date])).rows.map((x) => x.date));
      if ((b.immediate || b.tomorrow) && closed.has(date)) throw new Refuse(409, 'vendor_holiday');
      while (closed.has(date)) date = addDays(date, 1);
      const fee = b.immediate ? v.immediate_fee : 0;
      const dueBy = b.immediate ? new Date(now().getTime() + 3_600_000) : null;
      // In the vendor's area means accepted: there is no waiting for a reply. The key makes a repeated tap harmless.
      const ins = await pool.query(
        `INSERT INTO orders (account_id, key, date, immediate, due_by, fee, items) VALUES ($1, $2, $3, $4, $5, $6, $7) ON CONFLICT (account_id, key) DO NOTHING RETURNING id`,
        [a.id, b.key, date, b.immediate, dueBy, fee, JSON.stringify(items)]);
      const o = (await pool.query('SELECT id, date, due_by, fee, items FROM orders WHERE account_id = $1 AND key = $2', [a.id, b.key])).rows[0]!;
      if (ins.rowCount && v.phone) await messenger.notify(v.phone, `New order from ${me.name}, ${me.address}`).catch((e) => req.log.error(e));
      const total = (o.items as { kind: Kind; qty: number; price: number }[]).reduce((s, i) => s + amountOf(i.kind, i.qty, i.price), o.fee as number);
      return { id: o.id, date: o.date, dueBy: o.due_by, total };
    });

    // "Not needed" takes a normal order back, as long as the vendor has not started that day.
    r.delete('/orders/:id', async (req) => {
      const { rows } = await pool.query(
        `SELECT o.id, o.date, v.cutoff FROM orders o JOIN accounts a ON a.id = o.account_id JOIN vendors v ON v.id = a.vendor_id
         WHERE o.id = $1 AND a.customer_id = $2 AND o.status = 'open' AND NOT o.immediate`, [idParam(req), req.userId]);
      if (!rows[0]) throw new Refuse(409, 'order_closed');
      if (rows[0].date < firstOpenDate(now(), rows[0].cutoff)) throw new Refuse(409, 'too_late');
      const gone = await pool.query(`DELETE FROM orders WHERE id = $1 AND status = 'open'`, [rows[0].id]);
      if (!gone.rowCount) throw new Refuse(409, 'order_closed');
      return { ok: true };
    });

    // The customer says they paid. It lowers the balance only after the vendor confirms the money arrived.
    r.post('/accounts/:id/payments', async (req) => {
      const b = parse(z.object({ key: z.uuid(), amount: z.int().min(100).max(10_000_000), method: z.enum(['cash', 'upi']) }), req.body);
      const a = await myAccount(pool, idParam(req), req.userId, false);
      await pool.query(
        `INSERT INTO payments (account_id, key, amount, method, status, date) VALUES ($1, $2, $3, $4, 'claimed', $5) ON CONFLICT (account_id, key) DO NOTHING`,
        [a.id, b.key, b.amount, b.method, indiaTime(now()).date]);
      return { ok: true };
    });

    r.post('/accounts/:id/stop', async (req) => {
      await tx(pool, async (q) => {
        const a = await myAccount(q, idParam(req), req.userId);
        await setPlan(q, a, [], firstOpenDate(now(), (await vendorById(q, a.vendor_id)).cutoff));
        await q.query(`UPDATE orders SET status = 'cancelled' WHERE account_id = $1 AND status = 'open'`, [a.id]);
        await q.query(`UPDATE accounts SET status = 'stopped' WHERE id = $1`, [a.id]);
      });
      return { ok: true };
    });

    r.delete('/me', async (req) => {
      await tx(pool, async (q) => {
        await q.query(`UPDATE orders SET status = 'cancelled' WHERE status = 'open' AND account_id IN (SELECT id FROM accounts WHERE customer_id = $1)`, [req.userId]);
        await q.query(`UPDATE accounts SET status = 'stopped' WHERE customer_id = $1`, [req.userId]);
        await q.query(`DELETE FROM otps WHERE phone = (SELECT phone FROM customers WHERE id = $1)`, [req.userId]);
        // Vendors keep the amounts for their own books, without who it was.
        await q.query(`UPDATE customers SET phone = NULL, name = 'Deleted customer', address = NULL, pincode = NULL, lat = NULL, lng = NULL, deleted_at = $2 WHERE id = $1`, [req.userId, now()]);
        await q.query(`DELETE FROM sessions WHERE role = 'customer' AND user_id = $1`, [req.userId]);
      });
      return { ok: true };
    });
  }, { prefix: '/c' });
}
