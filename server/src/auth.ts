import { createHash, randomBytes, randomInt } from 'node:crypto';
import type { FastifyRequest } from 'fastify';
import { z } from 'zod';
import { Refuse, parse, type Ctx } from './ctx.ts';

const hash = (s: string) => createHash('sha256').update(s).digest('hex');
const Role = z.enum(['vendor', 'customer', 'delivery']);
export const Phone = z.string().regex(/^[6-9]\d{9}$/, 'must be a 10-digit Indian mobile number');
export type RoleName = z.infer<typeof Role>;

export function authRoutes({ app, pool, now, messenger, testOtp }: Ctx) {
  app.post('/auth/otp', async (req) => {
    const { phone, role } = parse(z.object({ phone: Phone, role: Role }), req.body);
    // Only a vendor can add delivery people, so an unknown number gets a clear answer instead of a code.
    if (role === 'delivery' && !(await pool.query('SELECT 1 FROM delivery_people WHERE phone = $1', [phone])).rowCount) throw new Refuse(404, 'not_added');
    const hourAgo = new Date(now().getTime() - 3_600_000);
    const { rows } = await pool.query('SELECT count(*) AS n FROM otps WHERE phone = $1 AND created_at > $2', [phone, hourAgo]);
    if (rows[0]!.n >= 5) throw new Refuse(429, 'too_many_codes');
    const code = testOtp ?? String(randomInt(100_000, 1_000_000));
    await pool.query('INSERT INTO otps (phone, role, code_hash, expires_at, created_at) VALUES ($1, $2, $3, $4, $5)', [
      phone, role, hash(phone + code), new Date(now().getTime() + 10 * 60_000), now(),
    ]);
    await messenger.otp(phone, code);
    return { ok: true };
  });

  app.post('/auth/verify', async (req) => {
    const { phone, role, code } = parse(z.object({ phone: Phone, role: Role, code: z.string().regex(/^\d{6}$/) }), req.body);
    // Counting the try in the same statement stops parallel guesses from getting extra tries.
    const { rows } = await pool.query(
      `UPDATE otps SET tries = tries + 1
       WHERE id = (SELECT id FROM otps WHERE phone = $1 AND role = $2 ORDER BY id DESC LIMIT 1)
         AND expires_at > $3 AND tries < 5
       RETURNING code_hash`, [phone, role, now()]);
    if (!rows[0]) throw new Refuse(400, 'code_expired');
    if (rows[0].code_hash !== hash(phone + code)) throw new Refuse(400, 'code_wrong');
    await pool.query('UPDATE otps SET expires_at = $3 WHERE phone = $1 AND role = $2 AND expires_at > $3', [phone, role, now()]);

    const table = role === 'vendor' ? 'vendors' : 'customers';
    const user = role === 'delivery'
      ? await pool.query('SELECT id, name FROM delivery_people WHERE phone = $1', [phone])
      : await pool.query(`INSERT INTO ${table} (phone) VALUES ($1) ON CONFLICT (phone) DO UPDATE SET phone = excluded.phone RETURNING id, name`, [phone]);
    if (!user.rows[0]) throw new Refuse(404, 'not_added');
    const token = randomBytes(32).toString('base64url');
    await pool.query('INSERT INTO sessions (token_hash, role, user_id, expires_at) VALUES ($1, $2, $3, $4)', [
      hash(token), role, user.rows[0].id, new Date(now().getTime() + 365 * 86_400_000),
    ]);
    return { token, isNew: !user.rows[0].name };
  });

  app.post('/auth/logout', async (req) => {
    await pool.query('DELETE FROM sessions WHERE token_hash = $1', [hash(bearer(req))]);
    return { ok: true };
  });
}

const bearer = (req: FastifyRequest) => /^Bearer (\S+)$/.exec(req.headers.authorization ?? '')?.[1] ?? '';

export function requireRole({ pool, now }: Ctx, role: RoleName) {
  return async (req: FastifyRequest) => {
    const { rows } = await pool.query(
      'SELECT user_id FROM sessions WHERE token_hash = $1 AND role = $2 AND expires_at > $3', [hash(bearer(req)), role, now()]);
    if (!rows[0]) throw new Refuse(401, 'login_needed');
    req.userId = rows[0].user_id;
  };
}
