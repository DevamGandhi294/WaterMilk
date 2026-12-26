import type { FastifyRequest } from 'fastify';
import { dayList } from './accounts.ts';
import { requireRole } from './auth.ts';
import { Refuse, parse, type Ctx } from './ctx.ts';
import { tx } from './db.ts';
import { MarkIn, isFor, markStop } from './mark.ts';
import { indiaTime } from './rules.ts';

/** Delivery people: today's houses, and nothing about money. */
export function deliveryRoutes(ctx: Ctx) {
  const { app, pool, now } = ctx;

  app.register(async (r) => {
    r.addHook('onRequest', requireRole(ctx, 'delivery'));

    const me = async (req: FastifyRequest) => {
      const { rows } = await pool.query(
        `SELECT p.id, p.name, p.vendor_id, v.name AS shop, v.phone AS "shopPhone" FROM delivery_people p JOIN vendors v ON v.id = p.vendor_id
         WHERE p.id = $1 AND p.removed_at IS NULL`, [req.userId]);
      if (!rows[0]) throw new Refuse(401, 'login_needed');
      return rows[0];
    };

    r.get('/me', async (req) => {
      const { name, shop, shopPhone } = await me(req);
      return { name, shop, shopPhone };
    });

    r.get('/day', async (req) => {
      const p = await me(req);
      const { date, holiday, stops } = await dayList(pool, p.vendor_id, indiaTime(now()).date);
      return {
        date, holiday,
        stops: stops.filter((s) => isFor(s, p.id)).map((s) => ({
          accountId: s.accountId, orderId: s.orderId, name: s.name, address: s.address, phone: s.phone, lat: s.lat, lng: s.lng,
          status: s.status, dueBy: s.dueBy ?? null, empties: s.empties, by: s.by ?? null,
          items: (s.items as { kind: string; qty: number }[]).map(({ kind, qty }) => ({ kind, qty })),
        })),
      };
    });

    r.post('/mark', async (req) => {
      const b = parse(MarkIn, req.body);
      const p = await me(req);
      if (b.date !== indiaTime(now()).date) throw new Refuse(409, 'date_closed');
      await tx(pool, (q) => markStop(q, p.vendor_id, b, now(), p.id));
      return { ok: true };
    });
  }, { prefix: '/d' });
}
