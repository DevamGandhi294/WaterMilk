import { z } from 'zod';
import { dayList, jarCount, oldJars } from './accounts.ts';
import { Refuse, type Queryable } from './ctx.ts';
import { DateIn } from './customer.ts';
import type { Row } from './db.ts';
import { amountOf, type Kind } from './rules.ts';

export const MarkIn = z.object({
  accountId: z.int(), orderId: z.int().nullable().default(null), date: DateIn,
  status: z.enum(['delivered', 'missed', 'open']), empties: z.int().min(0).max(500).optional(),
});

/** A delivery person sees their own customers and the ones nobody is chosen for. */
export const isFor = (stop: Row, personId: number) => stop.personId === null || stop.personId === personId;

/** Marks one house for one day. `personId` is the delivery person, or null for the vendor. */
export async function markStop(q: Queryable, vendorId: number, b: z.infer<typeof MarkIn>, at: Date, personId: number | null = null) {
  // Two taps at once must not mark twice.
  const locked = await q.query('SELECT 1 FROM accounts WHERE id = $1 AND vendor_id = $2 FOR UPDATE', [b.accountId, vendorId]);
  const stop = locked.rowCount ? (await dayList(q, vendorId, b.date)).stops.find((s) => s.accountId === b.accountId && s.orderId === b.orderId) : undefined;
  if (!stop || (personId !== null && !isFor(stop, personId))) throw new Refuse(404, 'not_found');
  await q.query('DELETE FROM deliveries WHERE account_id = $1 AND order_id IS NOT DISTINCT FROM $2 AND date = $3', [b.accountId, b.orderId, b.date]);
  await q.query('DELETE FROM empties WHERE account_id = $1 AND order_id IS NOT DISTINCT FROM $2 AND date = $3', [b.accountId, b.orderId, b.date]);
  if (b.orderId) await q.query('UPDATE orders SET status = $2 WHERE id = $1', [b.orderId, b.status]);
  if (b.status === 'open') return;
  const add = (kind: string, qty: number, price: number, amount: number) => q.query(
    'INSERT INTO deliveries (account_id, order_id, date, kind, qty, price, amount, status, marked_at, marked_by) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)',
    [b.accountId, b.orderId, b.date, kind, qty, price, b.status === 'delivered' ? amount : 0, b.status, at, personId]);
  const items = stop.items as { kind: Kind; qty: number; price: number }[];
  for (const i of items) await add(i.kind, i.qty, i.price, amountOf(i.kind, i.qty, i.price));
  if (stop.fee && b.status === 'delivered') await add('fee', 1, stop.fee, stop.fee);
  if (b.status !== 'delivered') return;
  const empties = b.empties ?? Math.min(jarCount(items), (await oldJars(q, [b.accountId], b.date)).get(b.accountId) ?? 0);
  if (empties > 0) await q.query('INSERT INTO empties (account_id, order_id, date, qty) VALUES ($1, $2, $3, $4)', [b.accountId, b.orderId, b.date, empties]);
}
