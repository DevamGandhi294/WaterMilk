import { randomInt } from 'node:crypto';
import { z } from 'zod';
import { Phone, requireRole } from './auth.ts';
import { balances, currentPlan, dayList, firstOpenDate, hisab, jarsAtHome, jarsAtHomes, plansOf, prices, setPlan } from './accounts.ts';
import { Refuse, idParam, parse, type Ctx, type Queryable } from './ctx.ts';
import { DateIn, Month, PlanIn } from './customer.ts';
import { MarkIn, markStop } from './mark.ts';
import { tx, type Row } from './db.ts';
import { addDays, indiaTime } from './rules.ts';

const Text = (max: number) => z.string().trim().min(1).max(max);
const Price = z.int().min(100).max(1_000_000).multipleOf(100);
const Prices = z.object({ jar_plain: Price.nullable(), jar_tap: Price.nullable(), milk: Price.nullable() }).partial();
const Time = z.string().regex(/^([01]\d|2[0-3]):[0-5]\d$/);

export function vendorRoutes(ctx: Ctx) {
  const { app, pool, now, messenger } = ctx;

  app.register(async (r) => {
    r.addHook('onRequest', requireRole(ctx, 'vendor'));

    const today = () => indiaTime(now()).date;
    const myAccount = async (q: Queryable, id: number, vendorId: number) => {
      const { rows } = await q.query(
        `SELECT a.*, c.name, nullif(concat_ws(', ', c.address, c.pincode), '') AS address, c.phone, c.lat, c.lng FROM accounts a JOIN customers c ON c.id = a.customer_id WHERE a.id = $1 AND a.vendor_id = $2`, [id, vendorId]);
      if (!rows[0]) throw new Refuse(404, 'not_found');
      return rows[0];
    };
    const savePrices = async (q: Queryable, vendorId: number, p: z.infer<typeof Prices>) => {
      for (const [kind, price] of Object.entries(p)) {
        if (price === null) await q.query('UPDATE products SET active = false WHERE vendor_id = $1 AND kind = $2', [vendorId, kind]);
        else if (price !== undefined) {
          await q.query(`INSERT INTO products (vendor_id, kind, price) VALUES ($1, $2, $3)
            ON CONFLICT (vendor_id, kind) DO UPDATE SET price = excluded.price, active = true`, [vendorId, kind, price]);
          await q.query(`INSERT INTO price_history (vendor_id, kind, from_date, price) VALUES ($1, $2, $3, $4)
            ON CONFLICT (vendor_id, kind, from_date) DO UPDATE SET price = excluded.price`, [vendorId, kind, today(), price]);
        }
      }
      if (!Object.keys(await prices(q, vendorId)).length) throw new Refuse(400, 'nothing_to_sell');
    };
    const tell = async (phone: string | null, text: string) => {
      if (phone) await messenger.notify(phone, text).catch((e) => app.log.error(e));
    };

    r.get('/me', async (req) => {
      const v = (await pool.query('SELECT * FROM vendors WHERE id = $1', [req.userId])).rows[0]!;
      const holidays = (await pool.query('SELECT date FROM holidays WHERE vendor_id = $1 AND date >= $2 ORDER BY date', [req.userId, today()])).rows.map((x) => x.date);
      return {
        name: v.name, phone: v.phone, code: v.code, address: v.address, lat: v.lat, lng: v.lng, radiusKm: v.radius_km, windowFrom: v.window_from, windowTo: v.window_to,
        cutoff: v.cutoff, immediateOn: v.immediate_on, immediateFee: v.immediate_fee, upiId: v.upi_id, paused: v.paused, prices: await prices(pool, req.userId), holidays, date: today(),
        totalJars: v.total_jars, jarsAtHomes: await jarsAtHomes(pool, req.userId),
      };
    });

    r.post('/register', async (req) => {
      const b = parse(z.object({ name: Text(60), prices: Prices }), req.body);
      return tx(pool, async (q) => {
        const v = (await q.query('SELECT code FROM vendors WHERE id = $1 FOR UPDATE', [req.userId])).rows[0]!;
        await q.query('UPDATE vendors SET name = $2 WHERE id = $1', [req.userId, b.name]);
        await savePrices(q, req.userId, b.prices);
        if (v.code) return { code: v.code };
        const letters = (b.name.toUpperCase().replace(/[^A-Z]/g, '') + 'DROP').slice(0, 4);
        for (let i = 0; i < 20; i++) {
          const code = letters + String(randomInt(0, i < 5 ? 100 : 10_000)).padStart(i < 5 ? 2 : 4, '0');
          const taken = await q.query('SELECT 1 FROM vendors WHERE code = $1', [code]);
          if (taken.rowCount) continue;
          await q.query('UPDATE vendors SET code = $2 WHERE id = $1', [req.userId, code]);
          return { code };
        }
        throw new Error('no free vendor code');
      });
    });

    r.patch('/settings', async (req) => {
      const b = parse(z.object({
        name: Text(60), address: Text(200), lat: z.number().min(-90).max(90), lng: z.number().min(-180).max(180), radiusKm: z.number().min(0.5).max(50),
        windowFrom: Time, windowTo: Time, cutoff: Time, immediateOn: z.boolean(), immediateFee: z.int().min(0).max(100_000),
        upiId: z.string().trim().regex(/^[\w.\-]{2,}@[a-zA-Z]{2,}$/).nullable(), paused: z.boolean(), prices: Prices,
        totalJars: z.int().min(0).max(1_000_000).nullable(),
      }).partial().strict(), req.body);
      const col: Record<string, string> = {
        name: 'name', address: 'address', lat: 'lat', lng: 'lng', radiusKm: 'radius_km', windowFrom: 'window_from', windowTo: 'window_to', cutoff: 'cutoff',
        immediateOn: 'immediate_on', immediateFee: 'immediate_fee', upiId: 'upi_id', paused: 'paused', totalJars: 'total_jars',
      };
      await tx(pool, async (q) => {
        const { prices: p, ...rest } = b;
        const keys = Object.keys(rest) as (keyof typeof rest)[];
        if (keys.length) {
          await q.query(`UPDATE vendors SET ${keys.map((k, i) => `${col[k]} = $${i + 2}`).join(', ')} WHERE id = $1`, [req.userId, ...keys.map((k) => rest[k])]);
        }
        if (p) await savePrices(q, req.userId, p);
      });
      return { ok: true };
    });

    r.get('/day', async (req) => {
      const { date } = parse(z.object({ date: DateIn.default(today()) }), req.query);
      return dayList(pool, req.userId, date);
    });

    r.post('/mark', async (req) => {
      const b = parse(MarkIn, req.body);
      if (b.date > today() || b.date < addDays(today(), -7)) throw new Refuse(409, 'date_closed');
      await tx(pool, (q) => markStop(q, req.userId, b, now()));
      return { ok: true };
    });

    r.get('/people', async (req) => {
      const { rows } = await pool.query(
        `SELECT p.id, p.name, p.phone, (SELECT count(*) FROM accounts a WHERE a.person_id = p.id AND a.status = 'active') AS customers
         FROM delivery_people p WHERE p.vendor_id = $1 AND p.removed_at IS NULL ORDER BY p.id`, [req.userId]);
      const { stops } = await dayList(pool, req.userId, today());
      return { people: rows.map((p): Row => ({ ...p, doneToday: stops.filter((s) => s.byId === p.id && s.status === 'delivered').length })) };
    });

    r.post('/people', async (req) => {
      const b = parse(z.object({ name: Text(60), phone: Phone }), req.body);
      const { rows } = await pool.query(
        'INSERT INTO delivery_people (vendor_id, name, phone) VALUES ($1, $2, $3) ON CONFLICT (phone) DO NOTHING RETURNING id', [req.userId, b.name, b.phone]);
      if (!rows[0]) throw new Refuse(409, 'person_taken');
      return { id: rows[0].id };
    });

    // The name stays on old deliveries. The person is logged out at once, and their customers go back to "anyone".
    r.delete('/people/:id', async (req) => {
      await tx(pool, async (q) => {
        const { rowCount } = await q.query(
          'UPDATE delivery_people SET phone = NULL, removed_at = $3 WHERE id = $1 AND vendor_id = $2 AND removed_at IS NULL', [idParam(req), req.userId, now()]);
        if (!rowCount) throw new Refuse(404, 'not_found');
        await q.query(`DELETE FROM sessions WHERE role = 'delivery' AND user_id = $1`, [idParam(req)]);
        await q.query('UPDATE accounts SET person_id = NULL WHERE person_id = $1', [idParam(req)]);
      });
      return { ok: true };
    });

    // Empty jars taken back today without a delivery. Sending again replaces today's count.
    r.put('/customers/:id/empties', async (req) => {
      const { qty } = parse(z.object({ qty: z.int().min(0).max(500) }), req.body);
      await tx(pool, async (q) => {
        const a = await myAccount(q, idParam(req), req.userId);
        await q.query('SELECT 1 FROM accounts WHERE id = $1 FOR UPDATE', [a.id]);
        await q.query('DELETE FROM jar_returns WHERE account_id = $1 AND date = $2', [a.id, today()]);
        if (qty > await jarsAtHome(q, a.id)) throw new Refuse(409, 'too_many_jars');
        if (qty) await q.query('INSERT INTO jar_returns (account_id, date, qty) VALUES ($1, $2, $3)', [a.id, today(), qty]);
      });
      return { ok: true };
    });

    r.put('/customers/:id/person', async (req) => {
      const { personId } = parse(z.object({ personId: z.int().nullable() }), req.body);
      const a = await myAccount(pool, idParam(req), req.userId);
      if (personId !== null && !(await pool.query('SELECT 1 FROM delivery_people WHERE id = $1 AND vendor_id = $2 AND removed_at IS NULL', [personId, req.userId])).rowCount) throw new Refuse(404, 'not_found');
      await pool.query('UPDATE accounts SET person_id = $2 WHERE id = $1', [a.id, personId]);
      return { ok: true };
    });

    r.get('/orders', async (req) => {
      const { rows } = await pool.query(
        `SELECT o.id, o.account_id AS "accountId", o.date, o.immediate, o.due_by AS "dueBy", o.fee, o.items, o.status, o.created_at AS "createdAt", c.name, nullif(concat_ws(', ', c.address, c.pincode), '') AS address, c.phone, c.lat, c.lng
         FROM orders o JOIN accounts a ON a.id = o.account_id JOIN customers c ON c.id = a.customer_id
         WHERE a.vendor_id = $1 AND (o.status = 'open' OR o.date >= $2) ORDER BY (o.status = 'open') DESC, o.id DESC`, [req.userId, today()]);
      return { orders: rows };
    });

    r.post('/orders/:id/cancel', async (req) => {
      const { rows } = await pool.query(
        `UPDATE orders o SET status = 'cancelled' FROM accounts a JOIN customers c ON c.id = a.customer_id
         WHERE a.id = o.account_id AND o.id = $1 AND a.vendor_id = $2 AND o.status = 'open' RETURNING c.phone`, [idParam(req), req.userId]);
      if (!rows[0]) throw new Refuse(409, 'order_closed');
      await tell(rows[0].phone, 'Your vendor cannot deliver this order. It is not added to your hisab.');
      return { ok: true };
    });

    r.get('/customers', async (req) => {
      const { rows } = await pool.query(
        `SELECT a.id, a.status, a.managed_by_vendor AS "noPhone", c.name, nullif(concat_ws(', ', c.address, c.pincode), '') AS address, c.phone, a.created_at AS "joinedAt",
           a.person_id AS "personId", p.name AS person
         FROM accounts a JOIN customers c ON c.id = a.customer_id LEFT JOIN delivery_people p ON p.id = a.person_id WHERE a.vendor_id = $1 ORDER BY a.status, a.id DESC`, [req.userId]);
      const ids = rows.map((a) => a.id);
      const [plans, owed] = [await plansOf(pool, ids), await balances(pool, ids)];
      return { customers: rows.map((a: Row) => ({ ...a, balance: owed.get(a.id) ?? 0, plan: a.status === 'active' ? currentPlan(plans.get(a.id) ?? [], today()) : [] })) };
    });

    // Only for people without a phone. Everyone else joins with the QR code or vendor code.
    r.post('/customers', async (req) => {
      const b = parse(z.object({ name: Text(80), address: Text(200) }).and(PlanIn), req.body);
      return tx(pool, async (q) => {
        const c = await q.query('INSERT INTO customers (name, address) VALUES ($1, $2) RETURNING id', [b.name, b.address]);
        const a = (await q.query('INSERT INTO accounts (vendor_id, customer_id, managed_by_vendor) VALUES ($1, $2, true) RETURNING *', [req.userId, c.rows[0]!.id])).rows[0]!;
        await setPlan(q, a, b.items, today());
        return { accountId: a.id };
      });
    });

    r.put('/customers/:id/plan', async (req) => {
      const { items } = parse(PlanIn, req.body);
      return tx(pool, async (q) => {
        const a = await myAccount(q, idParam(req), req.userId);
        if (!a.managed_by_vendor) throw new Refuse(403, 'customer_chooses');
        const cutoff = (await q.query('SELECT cutoff FROM vendors WHERE id = $1', [req.userId])).rows[0]!.cutoff;
        const from = firstOpenDate(now(), cutoff);
        await setPlan(q, a, items, from);
        return { from };
      });
    });

    r.get('/customers/:id', async (req) => {
      const a = await myAccount(pool, idParam(req), req.userId);
      const { month } = parse(z.object({ month: Month.default(today().slice(0, 7)) }), req.query);
      const plans = (await plansOf(pool, [a.id])).get(a.id) ?? [];
      return {
        id: a.id, status: a.status, noPhone: a.managed_by_vendor, name: a.name, address: a.address, phone: a.phone, lat: a.lat, lng: a.lng,
        plan: a.status === 'active' ? currentPlan(plans, today()) : [], jars: await jarsAtHome(pool, a.id), balance: (await balances(pool, [a.id])).get(a.id),
        hisab: await hisab(pool, a, month, today()),
        takenToday: (await pool.query('SELECT qty FROM jar_returns WHERE account_id = $1 AND date = $2', [a.id, today()])).rows[0]?.qty ?? 0,
      };
    });

    r.get('/money', async (req) => {
      const accounts = (await pool.query(
        'SELECT a.id, c.name, c.phone FROM accounts a JOIN customers c ON c.id = a.customer_id WHERE a.vendor_id = $1', [req.userId])).rows;
      const owed = await balances(pool, accounts.map((a) => a.id));
      const due = accounts.map((a) => ({ accountId: a.id, name: a.name, phone: a.phone, balance: owed.get(a.id) ?? 0 })).filter((a) => a.balance > 0).sort((a, b) => b.balance - a.balance);
      const claims = (await pool.query(
        `SELECT p.id, p.account_id AS "accountId", p.amount, p.method, p.date, c.name FROM payments p JOIN accounts a ON a.id = p.account_id JOIN customers c ON c.id = a.customer_id
         WHERE a.vendor_id = $1 AND p.status = 'claimed' ORDER BY p.id`, [req.userId])).rows;
      const got = (await pool.query(
        `SELECT coalesce(sum(p.amount), 0) AS n FROM payments p JOIN accounts a ON a.id = p.account_id WHERE a.vendor_id = $1 AND p.status = 'confirmed' AND p.date >= $2`,
        [req.userId, today().slice(0, 7) + '-01'])).rows[0]!.n;
      return { total: due.reduce((s, d) => s + d.balance, 0), received: got, due, claims };
    });

    r.post('/payments', async (req) => {
      const b = parse(z.object({ accountId: z.int(), key: z.uuid(), amount: z.int().min(100).max(10_000_000), method: z.enum(['cash', 'upi']) }), req.body);
      const a = await myAccount(pool, b.accountId, req.userId);
      await pool.query(`INSERT INTO payments (account_id, key, amount, method, status, date) VALUES ($1, $2, $3, $4, 'confirmed', $5) ON CONFLICT (account_id, key) DO NOTHING`,
        [a.id, b.key, b.amount, b.method, today()]);
      return { ok: true };
    });

    r.post('/payments/:id/answer', async (req) => {
      const { got } = parse(z.object({ got: z.boolean() }), req.body);
      const res = await pool.query(
        `UPDATE payments p SET status = $3 FROM accounts a WHERE a.id = p.account_id AND p.id = $1 AND a.vendor_id = $2 AND p.status = 'claimed'`,
        [idParam(req), req.userId, got ? 'confirmed' : 'rejected']);
      if (!res.rowCount) throw new Refuse(409, 'payment_closed');
      return { ok: true };
    });

    r.post('/holidays', async (req) => {
      const { date, on } = parse(z.object({ date: DateIn, on: z.boolean() }), req.body);
      if (date < today()) throw new Refuse(409, 'date_closed');
      if (on) {
        const res = await pool.query('INSERT INTO holidays VALUES ($1, $2) ON CONFLICT DO NOTHING', [req.userId, date]);
        if (res.rowCount) {
          const { rows } = await pool.query(`SELECT c.phone, v.name FROM accounts a JOIN customers c ON c.id = a.customer_id JOIN vendors v ON v.id = a.vendor_id WHERE a.vendor_id = $1 AND a.status = 'active'`, [req.userId]);
          for (const c of rows) await tell(c.phone, `${c.name} is closed on ${date}. Nothing will come and nothing is charged.`);
        }
      } else await pool.query('DELETE FROM holidays WHERE vendor_id = $1 AND date = $2', [req.userId, date]);
      return { ok: true };
    });

    r.delete('/me', async (req) => {
      await tx(pool, async (q) => {
        await q.query(`UPDATE orders SET status = 'cancelled' WHERE status = 'open' AND account_id IN (SELECT id FROM accounts WHERE vendor_id = $1)`, [req.userId]);
        await q.query(`UPDATE accounts SET status = 'stopped' WHERE vendor_id = $1`, [req.userId]);
        await q.query(`DELETE FROM sessions WHERE role = 'delivery' AND user_id IN (SELECT id FROM delivery_people WHERE vendor_id = $1)`, [req.userId]);
        await q.query('UPDATE delivery_people SET phone = NULL, removed_at = coalesce(removed_at, $2) WHERE vendor_id = $1', [req.userId, now()]);
        await q.query('DELETE FROM otps WHERE phone = (SELECT phone FROM vendors WHERE id = $1)', [req.userId]);
        // The shop name stays so customers can still read their old hisab.
        await q.query('UPDATE vendors SET phone = NULL, code = NULL, upi_id = NULL, address = NULL, lat = NULL, lng = NULL, paused = true, deleted_at = $2 WHERE id = $1', [req.userId, now()]);
        await q.query(`DELETE FROM sessions WHERE role = 'vendor' AND user_id = $1`, [req.userId]);
      });
      return { ok: true };
    });
  }, { prefix: '/v' });
}
