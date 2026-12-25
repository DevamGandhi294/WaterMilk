import { buildApp } from './app.ts';
import { connect, migrate } from './db.ts';
import { logMessenger } from './messenger.ts';

const { DATABASE_URL, PORT = '3000', WEB_ORIGIN, TEST_OTP } = process.env;
if (!DATABASE_URL) throw new Error('DATABASE_URL is missing');
if (TEST_OTP && !/^\d{4}$/.test(TEST_OTP)) throw new Error('TEST_OTP must be 4 digits');
if (TEST_OTP) console.warn('TEST_OTP is set: anyone can log in as any number. Remove it before real customers use this server.');

const pool = connect(DATABASE_URL);
await migrate(pool);
const app = await buildApp({
  pool, messenger: logMessenger, logger: true,
  ...(WEB_ORIGIN ? { webOrigin: WEB_ORIGIN } : {}), ...(TEST_OTP ? { testOtp: TEST_OTP } : {}),
});
await app.listen({ host: '0.0.0.0', port: Number(PORT) });

for (const sig of ['SIGTERM', 'SIGINT'] as const) {
  process.on(sig, async () => {
    await app.close();
    await pool.end();
    process.exit(0);
  });
}
