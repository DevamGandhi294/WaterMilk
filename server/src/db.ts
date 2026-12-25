import { readdir, readFile } from 'node:fs/promises';
import pg from 'pg';

// Dates stay as 'YYYY-MM-DD' text and bigints/sums as numbers.
pg.types.setTypeParser(1082, (v) => v);
pg.types.setTypeParser(1083, (v) => v.slice(0, 5));
pg.types.setTypeParser(20, Number);
pg.types.setTypeParser(1700, Number);

export type Row = Record<string, any>;
export interface Queryable {
  query(sql: string, args?: unknown[]): Promise<{ rows: Row[]; rowCount: number | null }>;
}

export function connect(url: string) {
  return new pg.Pool({ connectionString: url, max: 10 });
}
export type Pool = ReturnType<typeof connect>;

export async function tx<T>(pool: Pool, fn: (q: Queryable) => Promise<T>): Promise<T> {
  const c = await pool.connect();
  try {
    await c.query('BEGIN');
    // One connection runs one query at a time, so queries started together wait for each other here.
    let last: Promise<unknown> = Promise.resolve();
    const out = await fn({
      query(sql, args) {
        const run = last.then(() => c.query(sql, args));
        last = run.catch(() => {});
        return run;
      },
    });
    await c.query('COMMIT');
    return out;
  } catch (e) {
    await c.query('ROLLBACK');
    throw e;
  } finally {
    c.release();
  }
}

export async function migrate(pool: Pool) {
  const dir = new URL('../migrations/', import.meta.url);
  await tx(pool, async (q) => {
    await q.query('SELECT pg_advisory_xact_lock(7301)');
    await q.query('CREATE TABLE IF NOT EXISTS migrations (name text PRIMARY KEY, at timestamptz NOT NULL DEFAULT now())');
    const { rows } = await q.query('SELECT name FROM migrations');
    const done = new Set(rows.map((r) => r.name));
    for (const f of (await readdir(dir)).filter((n) => n.endsWith('.sql')).sort()) {
      if (done.has(f)) continue;
      await q.query(await readFile(new URL(f, dir), 'utf8'));
      await q.query('INSERT INTO migrations (name) VALUES ($1)', [f]);
    }
  });
}
