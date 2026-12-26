import cors from '@fastify/cors';
import rateLimit from '@fastify/rate-limit';
import Fastify from 'fastify';
import { authRoutes } from './auth.ts';
import { Refuse, type Pool } from './ctx.ts';
import { customerRoutes } from './customer.ts';
import { deliveryRoutes } from './delivery.ts';
import type { Messenger } from './messenger.ts';
import { vendorRoutes } from './vendor.ts';

export interface AppOptions {
  pool: Pool;
  messenger: Messenger;
  now?: () => Date;
  testOtp?: string;
  webOrigin?: string;
  logger?: boolean;
  perMinute?: number;
}

export async function buildApp({ pool, messenger, now = () => new Date(), testOtp, webOrigin, logger = false, perMinute = 120 }: AppOptions) {
  // The server's own Nginx and the website container pass requests on from private addresses.
  const app = Fastify({ logger, trustProxy: ['loopback', 'uniquelocal'], bodyLimit: 64 * 1024 });
  await app.register(cors, { origin: webOrigin ?? false, methods: ['GET', 'POST', 'PUT', 'PATCH', 'DELETE'] });
  await app.register(rateLimit, { max: perMinute, timeWindow: '1 minute' });
  app.decorateRequest('userId', 0);

  app.setErrorHandler((e: Error & { statusCode?: number }, req, reply) => {
    if (e instanceof Refuse) return reply.status(e.status).send({ code: e.code, message: e.message });
    if (e.statusCode && e.statusCode < 500) return reply.status(e.statusCode).send({ code: e.statusCode === 429 ? 'slow_down' : 'bad_input', message: e.message });
    req.log.error(e);
    return reply.status(500).send({ code: 'server_error', message: 'Something went wrong' });
  });
  app.setNotFoundHandler((_, reply) => reply.status(404).send({ code: 'not_found', message: 'Not found' }));

  app.get('/health', async () => {
    await pool.query('SELECT 1');
    return { ok: true };
  });
  const ctx = { app, pool, now, messenger, ...(testOtp ? { testOtp } : {}) };
  authRoutes(ctx);
  customerRoutes(ctx);
  vendorRoutes(ctx);
  deliveryRoutes(ctx);
  return app;
}
